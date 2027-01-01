package rewards

import (
	"context"
	"log/slog"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// PointsLedger — баллы ученика (модуль cashier): списание с учётом лотов и возврат с исходными сроками.
type PointsLedger interface {
	SpendPointsTracked(ctx context.Context, tx *gorm.DB, centerID, studentID int64, amount int) ([]cashier.LotSpend, error)
	RestorePointSpends(ctx context.Context, tx *gorm.DB, centerID, studentID int64, spends []cashier.LotSpend, note string) error
}

// Service — заказы наград.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
	points    PointsLedger
	audit     *audit.Recorder
	idem      *idempotency.Store
	// clock — источник серверного времени; в тестах подменяется через SetClock.
	clock func() time.Time
	// files выдаёт ссылку на картинку награды (ADR 0019); nil — imageUrl не заполняется.
	files FileLinker
}

// FileLinker выдаёт предподписанную ссылку на файл центра (модуль files).
type FileLinker interface {
	DownloadURL(ctx context.Context, centerID, fileID int64) (string, error)
}

// SetFileLinker подключает выдачу ссылок на картинки наград.
func (s *Service) SetFileLinker(f FileLinker) { s.files = f }

// imageURL — ссылка на картинку награды; nil — картинки нет или ссылку выдать не удалось (каталог при этом работает).
func (s *Service) imageURL(ctx context.Context, centerID int64, fileID *int64) *string {
	if fileID == nil || s.files == nil {
		return nil
	}
	url, err := s.files.DownloadURL(ctx, centerID, *fileID)
	if err != nil {
		slog.WarnContext(ctx, "reward image link failed", "file_id", *fileID, "error", err)
		return nil
	}
	return &url
}

// NewService создаёт сервис заказов наград.
func NewService(repo *Repository, guardians Guardians, points PointsLedger, rec *audit.Recorder, idem *idempotency.Store) *Service {
	return &Service{repo: repo, guardians: guardians, points: points, audit: rec, idem: idem, clock: func() time.Time { return time.Now().UTC() }}
}

// SetClock подменяет источник времени (тесты сроков).
func (s *Service) SetClock(now func() time.Time) { s.clock = now }

// studentCenter — центр ученика для заказчика: родителю (auth.RoleParent) — по активной опеке, ученику
// (auth.RoleStudent) — свой центр из токена tenantID; чужой ребёнок или ученик — 404.
func (s *Service) studentCenter(ctx context.Context, role string, accountID, tenantID, studentID int64) (int64, error) {
	switch role {
	case auth.RoleParent:
		tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
		if err != nil {
			return 0, err
		}
		if !found {
			return 0, apierr.NotFound("Ребёнок не найден")
		}
		return tenant, nil
	case auth.RoleStudent:
		ok, err := s.repo.StudentInCenter(ctx, tenantID, studentID)
		if err != nil {
			return 0, err
		}
		if !ok {
			return 0, apierr.NotFound("Ученик не найден")
		}
		return tenantID, nil
	default:
		return 0, apierr.New(apierr.CodeForbidden, "Обменивать баллы могут ученик и родитель")
	}
}

// Redeem — обмен баллов на награду (BR-055) в одной транзакции и в фиксированном порядке блокировок:
// награда FOR UPDATE → лоты ученика FOR UPDATE (списание) → остаток награды − 1 → заказ «Ожидает выдачи».
// Повтор с тем же Idempotency-Key возвращает прежний заказ.
func (s *Service) Redeem(ctx context.Context, actor audit.Actor, role string, accountID, tenantID, studentID, rewardID int64, idemKey string) (OrderDTO, error) {
	tenant, err := s.studentCenter(ctx, role, accountID, tenantID, studentID)
	if err != nil {
		return OrderDTO{}, err
	}
	scope := "rewards.redeem:" + strconv.FormatInt(tenant, 10) + ":" + strconv.FormatInt(studentID, 10)
	return idempotency.Do(ctx, s.repo.DB(), s.idem, scope, idemKey, func(tx *gorm.DB) (OrderDTO, error) {
		r, err := s.repo.RewardForUpdate(ctx, tx, tenant, rewardID)
		if err != nil {
			return OrderDTO{}, err
		}
		if r == nil {
			return OrderDTO{}, apierr.NotFound("Награда не найдена")
		}
		if r.Status != "active" {
			return OrderDTO{}, apierr.Conflict("Награда скрыта из каталога")
		}
		if r.Remaining != nil && *r.Remaining <= 0 {
			return OrderDTO{}, apierr.Conflict("Награда закончилась")
		}
		spends, err := s.points.SpendPointsTracked(ctx, tx, tenant, studentID, r.Price)
		if err != nil {
			return OrderDTO{}, err
		}
		if r.Remaining != nil {
			if err := s.repo.AdjustStock(ctx, tx, r.ID, -1); err != nil {
				return OrderDTO{}, err
			}
		}
		acc := accountID
		o := Order{CenterID: tenant, RewardID: r.ID, StudentID: studentID, Points: r.Price, Status: StatusPending, Spends: spends,
			OrderedByAccountID: &acc, OrderedByRole: role, CreatedAt: s.clock()}
		if err := s.repo.CreateOrder(ctx, tx, &o); err != nil {
			return OrderDTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "reward.redeemed", EntityType: "reward",
			EntityID: strconv.FormatInt(r.ID, 10), EntityName: r.Name,
			After: map[string]any{"order": o.ID, "student": studentID, "points": r.Price}}); err != nil {
			return OrderDTO{}, err
		}
		return orderToDTO(o, r.Name, ""), nil
	})
}

// centerOrderForUpdate — заказ центра под блокировкой; администратор — только по ученикам своего филиала (BR-038).
func (s *Service) centerOrderForUpdate(ctx context.Context, tx *gorm.DB, centerID, orderID int64) (*Order, string, error) {
	o, name, err := s.repo.CenterOrderForUpdate(ctx, tx, centerID, access.BranchFilter(ctx), orderID)
	if err != nil {
		return nil, "", err
	}
	if o == nil {
		return nil, "", apierr.NotFound("Заказ не найден")
	}
	return o, name, nil
}

// Issue — выдача награды вживую: «Ожидает выдачи» → «Выдан». Повтор у выданного — прежний результат;
// отменённый — 409.
func (s *Service) Issue(ctx context.Context, actor audit.Actor, centerID, orderID int64) (OrderDTO, error) {
	var out OrderDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		o, name, err := s.centerOrderForUpdate(ctx, tx, centerID, orderID)
		if err != nil {
			return err
		}
		switch o.Status {
		case StatusIssued:
			out = orderToDTO(*o, name, "")
			return nil
		case StatusCancelled:
			return apierr.Conflict("Заказ отменён — выдать нельзя")
		}
		now := s.clock()
		uid := actor.UID
		o.Status, o.IssuedAt, o.IssuedBy = StatusIssued, &now, &uid
		if err := s.repo.SaveOrder(ctx, tx, o); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "reward.order.issued", EntityType: "reward",
			EntityID: strconv.FormatInt(o.RewardID, 10), EntityName: name, After: map[string]any{"order": o.ID, "student": o.StudentID}}); err != nil {
			return err
		}
		out = orderToDTO(*o, name, "")
		return nil
	})
	return out, err
}

// Cancel — отмена заказа до выдачи с обязательной причиной (BR-055): баллы возвращаются лотами с исходным
// сроком, остаток награды восстанавливается. Повтор у отменённого — прежний результат; выданный — 409.
func (s *Service) Cancel(ctx context.Context, actor audit.Actor, centerID, orderID int64, reason string) (OrderDTO, error) {
	reason = strings.TrimSpace(reason)
	if len([]rune(reason)) < 5 {
		return OrderDTO{}, apierr.Field("Укажите причину отмены (не короче 5 символов)", "reason", "мин. 5 символов")
	}
	var out OrderDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		o, name, err := s.centerOrderForUpdate(ctx, tx, centerID, orderID)
		if err != nil {
			return err
		}
		switch o.Status {
		case StatusCancelled:
			out = orderToDTO(*o, name, "")
			return nil
		case StatusIssued:
			return apierr.Conflict("Выданный заказ не отменяется")
		}
		if err := s.repo.AdjustStock(ctx, tx, o.RewardID, 1); err != nil {
			return err
		}
		if err := s.points.RestorePointSpends(ctx, tx, o.CenterID, o.StudentID, o.Spends, "возврат баллов: отмена заказа награды"); err != nil {
			return err
		}
		now := s.clock()
		uid := actor.UID
		o.Status, o.CancelReason, o.CancelledAt, o.CancelledBy = StatusCancelled, reason, &now, &uid
		if err := s.repo.SaveOrder(ctx, tx, o); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "reward.order.cancelled", EntityType: "reward",
			EntityID: strconv.FormatInt(o.RewardID, 10), EntityName: name, Reason: reason,
			After: map[string]any{"order": o.ID, "student": o.StudentID, "points": o.Points}}); err != nil {
			return err
		}
		out = orderToDTO(*o, name, "")
		return nil
	})
	return out, err
}

// Catalog — каталог для ученика или родителя (за ребёнка): активные награды с ненулевым остатком и баланс баллов.
func (s *Service) Catalog(ctx context.Context, role string, accountID, tenantID, studentID int64) (CatalogDTO, error) {
	tenant, err := s.studentCenter(ctx, role, accountID, tenantID, studentID)
	if err != nil {
		return CatalogDTO{}, err
	}
	balance, err := s.repo.PointsBalance(ctx, tenant, studentID)
	if err != nil {
		return CatalogDTO{}, err
	}
	rows, err := s.repo.ActiveRewards(ctx, tenant)
	if err != nil {
		return CatalogDTO{}, err
	}
	out := CatalogDTO{Balance: balance, Items: make([]CatalogItemDTO, 0, len(rows))}
	for _, r := range rows {
		out.Items = append(out.Items, CatalogItemDTO{ID: r.ID, Name: r.Name, Category: r.Category, Description: r.Description,
			ImageFileID: r.ImageFileID, ImageURL: s.imageURL(ctx, tenant, r.ImageFileID), Price: r.Price, Remaining: r.Remaining, Affordable: balance >= r.Price})
	}
	return out, nil
}

// MyOrders — заказы ученика для ученика или родителя.
func (s *Service) MyOrders(ctx context.Context, role string, accountID, tenantID, studentID int64) ([]OrderDTO, error) {
	if _, err := s.studentCenter(ctx, role, accountID, tenantID, studentID); err != nil {
		return nil, err
	}
	rows, err := s.repo.StudentOrders(ctx, studentID)
	if err != nil {
		return nil, err
	}
	out := make([]OrderDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, orderToDTO(r.Order, r.RewardName, ""))
	}
	return out, nil
}

// CenterOrders — заказы центра по статусу (пустой — все); администратор — по ученикам своего филиала.
func (s *Service) CenterOrders(ctx context.Context, centerID int64, status string, p httpx.Page) (OrdersListResponse, error) {
	if status != "" && status != StatusPending && status != StatusIssued && status != StatusCancelled {
		return OrdersListResponse{}, apierr.Field("Статус: pending, issued или cancelled", "status", "pending | issued | cancelled")
	}
	total, rows, err := s.repo.CenterOrders(ctx, centerID, access.BranchFilter(ctx), status, p)
	if err != nil {
		return OrdersListResponse{Items: []OrderDTO{}, Page: p.Page, PageSize: p.PageSize}, err
	}
	out := OrdersListResponse{Items: make([]OrderDTO, 0, len(rows)), Total: total, Page: p.Page, PageSize: p.PageSize}
	for _, r := range rows {
		out.Items = append(out.Items, orderToDTO(r.Order, r.RewardName, r.StudentName))
	}
	return out, nil
}
