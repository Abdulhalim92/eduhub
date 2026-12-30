package invites

import (
	"context"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Service — приглашения в штат.
type Service struct {
	repo  *Repository
	audit *audit.Recorder
	// clock — источник серверного времени; в тестах подменяется через SetClock.
	clock func() time.Time
}

// NewService создаёт сервис приглашений.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec, clock: func() time.Time { return time.Now().UTC() }}
}

// SetClock подменяет источник времени (тесты сроков).
func (s *Service) SetClock(now func() time.Time) { s.clock = now }

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

func normalizePhone(raw string) string {
	var b strings.Builder
	for _, r := range raw {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	if b.Len() == 0 {
		return ""
	}
	return "+" + b.String()
}

// lockCenter блокирует строку центра и проверяет, что центр активен.
func (s *Service) lockCenter(ctx context.Context, tx *gorm.DB, centerID int64) (string, error) {
	name, status, found, err := s.repo.LockCenter(ctx, tx, centerID)
	if err != nil {
		return "", err
	}
	if !found {
		return "", apierr.NotFound("Центр не найден")
	}
	if status != "active" {
		return "", apierr.Conflict("Центр заблокирован: приглашать сотрудников нельзя")
	}
	return name, nil
}

// Create приглашает существующий аккаунт в штат. Администратор приглашает только преподавателей (как при
// добавлении сотрудника); филиал обязателен для администратора и кассира (BR-038).
func (s *Service) Create(ctx context.Context, actor audit.Actor, centerID int64, req CreateRequest) (InviteDTO, error) {
	if sc, ok := access.From(ctx); ok && sc.Role == auth.RoleAdmin && req.Role != "teacher" {
		return InviteDTO{}, apierr.New(apierr.CodeForbidden, "Администратор может приглашать только преподавателей")
	}
	fields := map[string]string{}
	phone := normalizePhone(req.Phone)
	if len(phone) < 10 {
		fields["phone"] = "Укажите логин — номер телефона аккаунта"
	}
	if roleLabels[req.Role] == "" {
		fields["role"] = "Роль: преподаватель, администратор или кассир"
	} else if req.Role != "teacher" && req.BranchID == nil {
		fields["branchId"] = "Выберите филиал для администратора или кассира"
	}
	if len(fields) > 0 {
		return InviteDTO{}, apierr.Validation("Проверьте данные приглашения", fields)
	}
	branch := req.BranchID
	if req.Role == "teacher" {
		branch = nil
	}
	var id int64
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		centerName, err := s.lockCenter(ctx, tx, centerID)
		if err != nil {
			return err
		}
		accountID, found, err := s.repo.ActiveAccountByPhone(ctx, tx, phone)
		if err != nil {
			return err
		}
		if !found {
			return apierr.Field("Аккаунт с таким логином не найден: добавьте нового сотрудника с логином и временным паролем", "phone", "Аккаунт не найден")
		}
		if branch != nil {
			if ok, err := s.repo.BranchInCenter(ctx, tx, centerID, *branch); err != nil {
				return err
			} else if !ok {
				return apierr.Field("Филиал не найден в этом центре", "branchId", "Неизвестный филиал")
			}
		}
		if staff, err := s.repo.IsStaff(ctx, tx, centerID, accountID, phone); err != nil {
			return err
		} else if staff {
			return apierr.Field("Этот человек уже в штате центра", "phone", "Уже сотрудник")
		}
		if pending, err := s.repo.HasPending(ctx, tx, centerID, accountID); err != nil {
			return err
		} else if pending {
			return apierr.Conflict("Этому человеку уже отправлено приглашение")
		}
		// Просроченное, но ещё не обработанное задачей приглашение не должно мешать новому (уникальный индекс).
		expired, err := s.repo.ExpireOverdueOf(ctx, tx, centerID, accountID)
		if err != nil {
			return err
		}
		if err := s.auditExpired(ctx, tx, expired); err != nil {
			return err
		}
		used, limit, err := s.repo.SeatsTaken(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if used >= limit {
			return apierr.Conflict("Лимит сотрудников тарифа исчерпан (" + strconv.Itoa(limit) + "), приглашённые занимают место наравне с активными")
		}
		now := s.clock()
		if id, err = s.repo.Insert(ctx, tx, newInvite{CenterID: centerID, AccountID: accountID, Role: req.Role, BranchID: branch,
			InvitedBy: actor.Name, InvitedAt: now, ExpiresAt: now.Add(TTL)}); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "staff.invite.created", EntityType: "center", EntityID: itoa(centerID),
			EntityName: centerName, After: map[string]any{"invite": id, "account": accountID, "role": req.Role, "branch": req.BranchID},
			Reason: "Приглашение в штат: " + roleLabels[req.Role]})
	})
	if err != nil {
		return InviteDTO{}, err
	}
	return s.one(ctx, id)
}

func invitesToDTO(rows []inviteRow, err error) ([]InviteDTO, error) {
	if err != nil {
		return nil, err
	}
	out := make([]InviteDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, inviteToDTO(r))
	}
	return out, nil
}

func (s *Service) one(ctx context.Context, id int64) (InviteDTO, error) {
	row, err := s.repo.Invite(ctx, id)
	if err != nil {
		return InviteDTO{}, err
	}
	if row == nil {
		return InviteDTO{}, apierr.NotFound("Приглашение не найдено")
	}
	return inviteToDTO(*row), nil
}

// List — приглашения центра; status пусто — все.
func (s *Service) List(ctx context.Context, centerID int64, status string) ([]InviteDTO, error) {
	switch status {
	case "", StatusInvited, StatusAccepted, StatusDeclined, StatusRevoked, StatusExpired:
		return invitesToDTO(s.repo.CenterInvites(ctx, centerID, status))
	default:
		return nil, apierr.Field("Неизвестный статус", "status", "invited, accepted, declined, revoked или expired")
	}
}

// Mine — входящие ожидающие приглашения аккаунта (SYS-ACC-040).
func (s *Service) Mine(ctx context.Context, accountID int64) ([]InviteDTO, error) {
	return invitesToDTO(s.repo.PendingForAccount(ctx, accountID))
}

// pending проверяет приглашение, прочитанное под блокировкой, на момент s.clock(): нет — 404; ответ уже дан, отозвано или
// истекло — 409.
func (s *Service) pending(inv *Invite, err error) (*Invite, error) {
	if err != nil {
		return nil, err
	}
	if inv == nil {
		return nil, apierr.NotFound("Приглашение не найдено")
	}
	if inv.Status != StatusInvited {
		return nil, apierr.Conflict("Приглашение уже закрыто")
	}
	if !s.clock().Before(inv.ExpiresAt) {
		return nil, apierr.Conflict("Срок приглашения истёк")
	}
	return inv, nil
}

func (s *Service) close(ctx context.Context, tx *gorm.DB, actor audit.Actor, inv *Invite, status, action, reason string) error {
	if err := s.repo.SetStatus(ctx, tx, inv.ID, status); err != nil {
		return err
	}
	return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: action, EntityType: "center", EntityID: itoa(inv.CenterID),
		After: map[string]any{"invite": inv.ID, "account": inv.AccountID, "role": inv.Role}, Reason: reason})
}

// Revoke — центр отзывает приглашение до ответа; место освобождается.
func (s *Service) Revoke(ctx context.Context, actor audit.Actor, centerID, inviteID int64) (InviteDTO, error) {
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		inv, err := s.pending(s.repo.CenterInviteForUpdate(ctx, tx, centerID, inviteID))
		if err != nil {
			return err
		}
		return s.close(ctx, tx, actor, inv, StatusRevoked, "staff.invite.revoked", "Приглашение отозвано центром")
	})
	if err != nil {
		return InviteDTO{}, err
	}
	return s.one(ctx, inviteID)
}

// Decline — приглашённый отклоняет приглашение; членство не создаётся, место освобождается.
func (s *Service) Decline(ctx context.Context, actor audit.Actor, accountID, inviteID int64) error {
	return s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		inv, err := s.pending(s.repo.AccountInviteForUpdate(ctx, tx, accountID, inviteID))
		if err != nil {
			return err
		}
		return s.close(ctx, tx, actor, inv, StatusDeclined, "staff.invite.declined", "Приглашение отклонено")
	})
}

// Accept — приглашённый принимает приглашение: создаётся сотрудник и активное членство с ролью и филиалом;
// место уже зарезервировано приглашением, поэтому лимит не перепроверяется. Порядок блокировок — центр, затем
// приглашение (как при создании и применении лимитов тарифа).
func (s *Service) Accept(ctx context.Context, actor audit.Actor, accountID, inviteID int64) (InviteDTO, error) {
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		centerID, found, err := s.repo.InviteCenter(ctx, tx, inviteID, accountID)
		if err != nil {
			return err
		}
		if !found {
			return apierr.NotFound("Приглашение не найдено")
		}
		if _, err := s.lockCenter(ctx, tx, centerID); err != nil {
			return err
		}
		inv, err := s.pending(s.repo.AccountInviteForUpdate(ctx, tx, accountID, inviteID))
		if err != nil {
			return err
		}
		acc, err := s.repo.Account(ctx, tx, accountID)
		if err != nil {
			return err
		}
		if err := s.repo.AcceptInvite(ctx, tx, inv, acc); err != nil {
			return err
		}
		return s.close(ctx, tx, actor, inv, StatusAccepted, "staff.invite.accepted", "Приглашение принято: "+roleLabels[inv.Role])
	})
	if err != nil {
		return InviteDTO{}, err
	}
	return s.one(ctx, inviteID)
}

// auditExpired пишет аудит по каждому приглашению, переведённому в «Истекло».
func (s *Service) auditExpired(ctx context.Context, tx *gorm.DB, rows []Invite) error {
	for _, inv := range rows {
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: audit.Actor{Name: "Система", Role: "system"}, Action: "staff.invite.expired",
			EntityType: "center", EntityID: itoa(inv.CenterID), After: map[string]any{"invite": inv.ID, "account": inv.AccountID, "role": inv.Role},
			Reason: "Срок приглашения истёк"}); err != nil {
			return err
		}
	}
	return nil
}

// ExpireDue — задача воркера: все просроченные приглашения переходят в «Истекло». Идемпотентна.
func (s *Service) ExpireDue(ctx context.Context, now time.Time) (int64, error) {
	var n int64
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		if n, err = s.repo.CountDue(ctx, tx, now); err != nil {
			return err
		}
		expired, err := s.repo.ExpireDue(ctx, tx, now)
		if err != nil {
			return err
		}
		return s.auditExpired(ctx, tx, expired)
	})
	return n, err
}
