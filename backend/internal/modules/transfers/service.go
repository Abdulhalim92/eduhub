package transfers

import (
	"context"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// PaymentRecorder — создание p2p-платежа кассы в транзакции подтверждения (модуль cashier).
type PaymentRecorder interface {
	RecordTransferPayment(ctx context.Context, tx *gorm.DB, actor audit.Actor, centerID int64, req cashier.ChargeRequest) (cashier.PaymentDTO, error)
}

// Service — заявки о переводе.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
	payments  PaymentRecorder
	audit     *audit.Recorder
	idem      *idempotency.Store
	// clock — источник серверного времени; в тестах подменяется через SetClock.
	clock func() time.Time
}

// NewService создаёт сервис заявок о переводе.
func NewService(repo *Repository, guardians Guardians, payments PaymentRecorder, rec *audit.Recorder, idem *idempotency.Store) *Service {
	return &Service{repo: repo, guardians: guardians, payments: payments, audit: rec, idem: idem, clock: func() time.Time { return time.Now().UTC() }}
}

// SetClock подменяет источник времени (тесты сроков).
func (s *Service) SetClock(now func() time.Time) { s.clock = now }

func isFourDigits(s string) bool {
	if len(s) != 4 {
		return false
	}
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}

// guardianCenter — центр ребёнка по активной опеке; иначе 404.
func (s *Service) guardianCenter(ctx context.Context, accountID, studentID int64) (int64, error) {
	tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
	if err != nil {
		return 0, err
	}
	if !found {
		return 0, apierr.NotFound("Ребёнок не найден")
	}
	return tenant, nil
}

// Create — родитель сообщает о переводе (CTR-FIN-065). Начисление (ребёнок, группа, месяц) должно существовать;
// номер транзакции не должен быть уже внесён в центре ни платежом, ни действующей заявкой (BR-033).
// Идемпотентно по Idempotency-Key. Ученик со своим входом заявку не отправляет (BR-036): маршрут — только родителю.
func (s *Service) Create(ctx context.Context, accountID, studentID int64, req CreateRequest, idemKey string) (TransferRequestDTO, error) {
	fields := map[string]string{}
	period, perr := time.Parse("2006-01", req.Period)
	if perr != nil {
		fields["period"] = "Месяц в формате ГГГГ-ММ"
	}
	if req.Amount < money.FromSomoni(1) {
		fields["amount"] = "Сумма — минимум 1 сомони"
	}
	txNo := strings.TrimSpace(req.TxNo)
	if txNo == "" || len([]rune(txNo)) > 64 {
		fields["txNo"] = "Укажите номер транзакции перевода"
	}
	last4 := strings.TrimSpace(req.CardLast4)
	if !isFourDigits(last4) {
		fields["cardLast4"] = "Последние 4 цифры карты или кошелька"
	}
	on, derr := time.Parse("2006-01-02", req.TransferredOn)
	if derr != nil {
		fields["transferredOn"] = "Дата перевода в формате ГГГГ-ММ-ДД"
	} else if on.After(s.clock()) {
		fields["transferredOn"] = "Дата перевода не может быть в будущем"
	}
	if req.GroupID <= 0 {
		fields["groupId"] = "Выберите группу"
	}
	if len(fields) > 0 {
		return TransferRequestDTO{}, apierr.Validation("Проверьте данные перевода", fields)
	}
	tenant, err := s.guardianCenter(ctx, accountID, studentID)
	if err != nil {
		return TransferRequestDTO{}, err
	}
	scope := "transfers.create:" + strconv.FormatInt(tenant, 10) + ":" + strconv.FormatInt(accountID, 10)
	return idempotency.Do(ctx, s.repo.DB(), s.idem, scope, idemKey, func(tx *gorm.DB) (TransferRequestDTO, error) {
		if ok, err := s.repo.ChargeExists(ctx, tx, tenant, studentID, req.GroupID, period); err != nil {
			return TransferRequestDTO{}, err
		} else if !ok {
			return TransferRequestDTO{}, apierr.Field("Нет начисления за этот месяц", "period", "Выберите месяц с начислением")
		}
		if req.ScreenshotFileID != nil {
			if ok, err := s.repo.UploadedFileExists(ctx, tx, tenant, *req.ScreenshotFileID); err != nil {
				return TransferRequestDTO{}, err
			} else if !ok {
				return TransferRequestDTO{}, apierr.Field("Скриншот не найден", "screenshotFileId", "Загрузите файл заново")
			}
		}
		if dup, err := s.repo.PaymentTxExists(ctx, tx, tenant, txNo); err != nil {
			return TransferRequestDTO{}, err
		} else if dup {
			return TransferRequestDTO{}, apierr.New(apierr.CodeTxDuplicate, "Этот номер транзакции уже внесён в центре")
		}
		r := TransferRequest{CenterID: tenant, StudentID: studentID, GroupID: req.GroupID, Period: period, Amount: req.Amount, TxNo: txNo,
			CardLast4: last4, TransferredOn: on, ScreenshotFileID: req.ScreenshotFileID, Status: StatusPending,
			ParentAccountID: accountID, CreatedAt: s.clock()}
		inserted, err := s.repo.Insert(ctx, tx, &r)
		if err != nil {
			return TransferRequestDTO{}, err
		}
		if !inserted { // действующая заявка с тем же номером (частичный UNIQUE)
			return TransferRequestDTO{}, apierr.New(apierr.CodeTxDuplicate, "Заявка с этим номером транзакции уже подана")
		}
		return transferRequestToDTO(r, "", ""), nil
	})
}

// Withdraw — родитель отзывает свою заявку до решения; иначе 409.
func (s *Service) Withdraw(ctx context.Context, accountID, studentID, requestID int64) (TransferRequestDTO, error) {
	var out TransferRequestDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		r, err := s.repo.ParentRequestForUpdate(ctx, tx, accountID, studentID, requestID)
		if err != nil {
			return err
		}
		if r == nil {
			return apierr.NotFound("Заявка не найдена")
		}
		switch r.Status {
		case StatusWithdrawn:
		case StatusPending:
			r.Status = StatusWithdrawn
			if err := s.repo.Save(ctx, tx, r); err != nil {
				return err
			}
		default:
			return apierr.Conflict("По заявке уже принято решение")
		}
		out = transferRequestToDTO(*r, "", "")
		return nil
	})
	return out, err
}

// centerRequestForUpdate — заявка центра под блокировкой; администратор и кассир — по ученикам своего филиала (BR-038).
func (s *Service) centerRequestForUpdate(ctx context.Context, tx *gorm.DB, centerID, requestID int64) (*TransferRequest, error) {
	r, err := s.repo.CenterRequestForUpdate(ctx, tx, centerID, access.BranchFilter(ctx), requestID)
	if err != nil {
		return nil, err
	}
	if r == nil {
		return nil, apierr.NotFound("Заявка не найдена")
	}
	return r, nil
}

// Confirm — подтверждение заявки (BR-053): в той же транзакции создаётся p2p-платёж «Принят» на сумму заявки
// с распределением на начисление месяца. Повтор у подтверждённой — прежний результат; отклонённая или
// отозванная — 409. Параллельные подтверждения сериализуются блокировкой заявки.
func (s *Service) Confirm(ctx context.Context, actor audit.Actor, centerID, requestID int64) (TransferRequestDTO, error) {
	var out TransferRequestDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		r, err := s.centerRequestForUpdate(ctx, tx, centerID, requestID)
		if err != nil {
			return err
		}
		switch r.Status {
		case StatusConfirmed:
			out = transferRequestToDTO(*r, "", "")
			return nil
		case StatusRejected, StatusWithdrawn:
			return apierr.Conflict("Заявка уже закрыта — подтвердить нельзя")
		}
		gid := r.GroupID
		pay, err := s.payments.RecordTransferPayment(ctx, tx, actor, centerID, cashier.ChargeRequest{
			StudentID: r.StudentID, GroupID: &gid, Purpose: "Перевод по заявке родителя", Amount: r.Amount,
			TxNo: r.TxNo, CardLast4: r.CardLast4, P2PDate: r.TransferredOn.Format("2006-01-02"), Period: r.Period.Format("2006-01"),
		})
		if err != nil {
			return err
		}
		now := s.clock()
		uid := actor.UID
		r.Status, r.PaymentID, r.DecidedAt, r.DecidedBy = StatusConfirmed, &pay.ID, &now, &uid
		if err := s.repo.Save(ctx, tx, r); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "transfer.confirmed", EntityType: "center",
			EntityID: strconv.FormatInt(centerID, 10), After: map[string]any{"request": r.ID, "payment": pay.ID, "student": r.StudentID,
				"amount": r.Amount, "tx": r.TxNo}}); err != nil {
			return err
		}
		out = transferRequestToDTO(*r, "", "")
		return nil
	})
	return out, err
}

// Reject — отклонение с обязательной причиной, которую видит родитель (BR-053). Повтор — прежний результат.
func (s *Service) Reject(ctx context.Context, actor audit.Actor, centerID, requestID int64, reason string) (TransferRequestDTO, error) {
	reason = strings.TrimSpace(reason)
	if len([]rune(reason)) < 5 {
		return TransferRequestDTO{}, apierr.Field("Укажите причину отклонения (не короче 5 символов)", "reason", "мин. 5 символов")
	}
	var out TransferRequestDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		r, err := s.centerRequestForUpdate(ctx, tx, centerID, requestID)
		if err != nil {
			return err
		}
		switch r.Status {
		case StatusRejected:
			out = transferRequestToDTO(*r, "", "")
			return nil
		case StatusConfirmed, StatusWithdrawn:
			return apierr.Conflict("Заявка уже закрыта — отклонить нельзя")
		}
		now := s.clock()
		uid := actor.UID
		r.Status, r.Reason, r.DecidedAt, r.DecidedBy = StatusRejected, reason, &now, &uid
		if err := s.repo.Save(ctx, tx, r); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "transfer.rejected", EntityType: "center",
			EntityID: strconv.FormatInt(centerID, 10), Reason: reason,
			After: map[string]any{"request": r.ID, "student": r.StudentID, "amount": r.Amount, "tx": r.TxNo}}); err != nil {
			return err
		}
		out = transferRequestToDTO(*r, "", "")
		return nil
	})
	return out, err
}

func listResponse(total int64, rows []requestRow, p httpx.Page) TransferRequestsListResponse {
	out := TransferRequestsListResponse{Items: make([]TransferRequestDTO, 0, len(rows)), Total: total, Page: p.Page, PageSize: p.PageSize}
	for _, r := range rows {
		out.Items = append(out.Items, transferRequestToDTO(r.TransferRequest, r.StudentName, r.GroupName))
	}
	return out
}

// ChildRequests — заявки родителя по ребёнку (со статусом и причиной отклонения).
func (s *Service) ChildRequests(ctx context.Context, accountID, studentID int64, p httpx.Page) (TransferRequestsListResponse, error) {
	if _, err := s.guardianCenter(ctx, accountID, studentID); err != nil {
		return TransferRequestsListResponse{}, err
	}
	total, rows, err := s.repo.ParentRequests(ctx, accountID, studentID, p)
	if err != nil {
		return TransferRequestsListResponse{Items: []TransferRequestDTO{}, Page: p.Page, PageSize: p.PageSize}, err
	}
	return listResponse(total, rows, p), nil
}

// CenterRequests — очередь подтверждения центра (владелец — все, администратор и кассир — свой филиал).
func (s *Service) CenterRequests(ctx context.Context, centerID int64, status string, p httpx.Page) (TransferRequestsListResponse, error) {
	switch status {
	case "", StatusPending, StatusConfirmed, StatusRejected, StatusWithdrawn:
	default:
		return TransferRequestsListResponse{}, apierr.Field("Статус: pending, confirmed, rejected или withdrawn", "status", "pending | confirmed | rejected | withdrawn")
	}
	total, rows, err := s.repo.CenterRequests(ctx, centerID, access.BranchFilter(ctx), status, p)
	if err != nil {
		return TransferRequestsListResponse{Items: []TransferRequestDTO{}, Page: p.Page, PageSize: p.PageSize}, err
	}
	return listResponse(total, rows, p), nil
}
