// Package planlimits приводит ресурсы центра к лимитам тарифа (BR-044, BR-023): приостанавливает
// сверх лимита и восстанавливает при его росте. Отдельный пакет — его вызывают centers и billing.
package planlimits

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
)

// Reason — причина приостановки.
type Reason string

// Допустимые причины (совпадают с CHECK в staff и branches).
const (
	ReasonDowngrade Reason = "plan_downgrade"
	ReasonChange    Reason = "plan_change"
)

// SubmissionReturnReason — причина возврата заявки приостановленного филиала.
const SubmissionReturnReason = "Филиал приостановлен по лимиту тарифа"

// Limits — лимиты целевого тарифа.
type Limits struct {
	Staff, Branches, StorageGB int
}

// Result — что изменил вызов.
type Result struct {
	SuspendedStaff, RestoredStaff       []int64
	SuspendedBranches, RestoredBranches []int64
	StorageOver                         bool
	// RevokedInvites — приглашения в штат, отозванные из-за нехватки мест в новом лимите (BR-041, BR-044).
	RevokedInvites []int64
}

// Changed сообщает, были ли изменения статусов.
func (r Result) Changed() bool {
	return len(r.SuspendedStaff)+len(r.RestoredStaff)+len(r.SuspendedBranches)+len(r.RestoredBranches)+len(r.RevokedInvites) > 0
}

// Service применяет лимиты тарифа.
type Service struct {
	audit *audit.Recorder
	clock func() time.Time
}

// NewService создаёт сервис.
func NewService(rec *audit.Recorder) *Service {
	return &Service{audit: rec, clock: func() time.Time { return time.Now().UTC() }}
}

type staffRow struct {
	ID     int64
	Name   string
	Role   string
	Status string
}

type branchRow struct {
	ID     int64
	Name   string
	IsMain bool
	Status string
}

// ApplyPlanLimits приводит сотрудников и филиалы центра к лимитам в транзакции tx.
// Вызывающий держит SELECT … FOR UPDATE по centers.id. Повторный вызов с теми же лимитами
// ничего не меняет и не пишет в аудит. Владелец центра в staff не входит и место не занимает.
func (s *Service) ApplyPlanLimits(ctx context.Context, tx *gorm.DB, actor audit.Actor,
	centerID int64, limits Limits, reason Reason) (Result, error) {
	var res Result
	if tx == nil {
		return res, errors.New("planlimits: tx is nil")
	}
	if reason != ReasonDowngrade && reason != ReasonChange {
		return res, fmt.Errorf("planlimits: неизвестная причина %q", reason)
	}
	db := tx.WithContext(ctx)
	now := s.clock()

	if err := s.applyStaff(ctx, db, actor, centerID, limits.Staff, reason, now, &res); err != nil {
		return Result{}, err
	}
	if err := s.revokeInvites(ctx, db, actor, centerID, limits.Staff, &res); err != nil {
		return Result{}, err
	}
	if err := s.applyBranches(ctx, db, actor, centerID, limits.Branches, reason, now, &res); err != nil {
		return Result{}, err
	}

	var over int64
	if err := db.Raw("SELECT count(*) FROM centers WHERE id = ? AND storage_used_gb > ?", centerID, limits.StorageGB).
		Scan(&over).Error; err != nil {
		return Result{}, fmt.Errorf("planlimits: storage: %w", err)
	}
	res.StorageOver = over > 0

	if !res.Changed() {
		return res, nil
	}
	if err := db.Exec(`UPDATE centers SET updated_at = now(),
		staff_used = (SELECT count(*) FROM staff WHERE center_id = ? AND status = 'active')
		WHERE id = ?`, centerID, centerID).Error; err != nil {
		return Result{}, fmt.Errorf("planlimits: staff_used: %w", err)
	}
	if err := s.audit.Log(ctx, db, audit.Event{
		Actor: actor, Action: "center.plan_limits_applied", EntityType: "center", EntityID: itoa(centerID),
		After: map[string]any{
			"reason":            string(reason),
			"suspendedStaff":    res.SuspendedStaff,
			"restoredStaff":     res.RestoredStaff,
			"suspendedBranches": res.SuspendedBranches,
			"restoredBranches":  res.RestoredBranches,
			"revokedInvites":    res.RevokedInvites,
			"limitStaff":        limits.Staff,
			"limitBranches":     limits.Branches,
		},
		Reason: "Применены лимиты тарифа",
	}); err != nil {
		return Result{}, err
	}
	return res, nil
}

func (s *Service) applyStaff(ctx context.Context, db *gorm.DB, actor audit.Actor, centerID int64,
	limit int, reason Reason, now time.Time, res *Result) error {
	var rows []staffRow
	if err := db.Raw(`SELECT id, name, role, status FROM staff
		WHERE center_id = ? AND (status = 'active' OR (status = 'suspended' AND suspended_reason IN ('plan_downgrade', 'plan_change')))
		ORDER BY (role = 'admin') DESC, hired_at, id FOR UPDATE`, centerID).Scan(&rows).Error; err != nil {
		return fmt.Errorf("planlimits: staff: %w", err)
	}
	for i, r := range rows {
		wantActive := i < limit
		switch {
		case wantActive && r.Status == "suspended":
			if err := db.Exec(`UPDATE staff SET status = 'active', suspended_reason = NULL, suspended_at = NULL, updated_at = now() WHERE id = ?`, r.ID).Error; err != nil {
				return fmt.Errorf("planlimits: restore staff: %w", err)
			}
			res.RestoredStaff = append(res.RestoredStaff, r.ID)
			if err := s.audit.Log(ctx, db, audit.Event{
				Actor: actor, Action: "staff.restored", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"staffId": r.ID, "name": r.Name}, Reason: "Сотрудник восстановлен: " + r.Name,
			}); err != nil {
				return err
			}
		case !wantActive && r.Status == "active":
			if err := db.Exec(`UPDATE staff SET status = 'suspended', suspended_reason = ?, suspended_at = ?, updated_at = now() WHERE id = ?`,
				string(reason), now, r.ID).Error; err != nil {
				return fmt.Errorf("planlimits: suspend staff: %w", err)
			}
			res.SuspendedStaff = append(res.SuspendedStaff, r.ID)
			if err := s.audit.Log(ctx, db, audit.Event{
				Actor: actor, Action: "staff.suspended", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"staffId": r.ID, "name": r.Name, "reason": string(reason)}, Reason: "Сотрудник приостановлен: " + r.Name,
			}); err != nil {
				return err
			}
		}
	}
	return nil
}

// revokeInvites отзывает ожидающие приглашения в штат, которым не хватает места в новом лимите: места
// получают сначала активные сотрудники, затем приглашения в порядке отправки (BR-041, BR-044).
func (s *Service) revokeInvites(ctx context.Context, db *gorm.DB, actor audit.Actor, centerID int64, limit int, res *Result) error {
	var active int
	if err := db.Raw(`SELECT count(*) FROM staff WHERE center_id = ? AND status = 'active'`, centerID).Scan(&active).Error; err != nil {
		return fmt.Errorf("planlimits: active staff: %w", err)
	}
	free := max(limit-active, 0)
	var ids []int64
	if err := db.Raw(`SELECT id FROM staff_invites WHERE center_id = ? AND status = 'invited' AND expires_at > now()
		ORDER BY invited_at, id OFFSET ? FOR UPDATE`, centerID, free).Scan(&ids).Error; err != nil {
		return fmt.Errorf("planlimits: invites: %w", err)
	}
	for _, id := range ids {
		if err := db.Exec(`UPDATE staff_invites SET status = 'revoked', responded_at = now() WHERE id = ?`, id).Error; err != nil {
			return fmt.Errorf("planlimits: revoke invite: %w", err)
		}
		res.RevokedInvites = append(res.RevokedInvites, id)
		if err := s.audit.Log(ctx, db, audit.Event{
			Actor: actor, Action: "staff.invite.revoked", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"invite": id}, Reason: "Приглашение отозвано: не хватает мест по лимиту тарифа",
		}); err != nil {
			return err
		}
	}
	return nil
}

func (s *Service) applyBranches(ctx context.Context, db *gorm.DB, actor audit.Actor, centerID int64,
	limit int, reason Reason, now time.Time, res *Result) error {
	var rows []branchRow
	if err := db.Raw(`SELECT id, name, is_main, status FROM branches WHERE center_id = ?
		ORDER BY created_at, id FOR UPDATE`, centerID).Scan(&rows).Error; err != nil {
		return fmt.Errorf("planlimits: branches: %w", err)
	}
	sort.SliceStable(rows, func(i, j int) bool { return rows[i].IsMain && !rows[j].IsMain })
	slots := limit
	for _, r := range rows {
		wantActive := r.IsMain || slots > 0
		if wantActive {
			slots--
		}
		switch {
		case wantActive && r.Status == "suspended":
			if err := db.Exec(`UPDATE branches SET status = 'active', suspended_reason = NULL, suspended_at = NULL, updated_at = now() WHERE id = ?`, r.ID).Error; err != nil {
				return fmt.Errorf("planlimits: restore branch: %w", err)
			}
			res.RestoredBranches = append(res.RestoredBranches, r.ID)
			if err := s.audit.Log(ctx, db, audit.Event{
				Actor: actor, Action: "branch.restored", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"branchId": r.ID, "name": r.Name}, Reason: "Филиал восстановлен: " + r.Name,
			}); err != nil {
				return err
			}
		case !wantActive && r.Status == "active":
			if err := db.Exec(`UPDATE branches SET status = 'suspended', suspended_reason = ?, suspended_at = ?, updated_at = now() WHERE id = ?`,
				string(reason), now, r.ID).Error; err != nil {
				return fmt.Errorf("planlimits: suspend branch: %w", err)
			}
			if err := db.Exec(`UPDATE branch_submissions SET status = 'returned', reason = ?, decided_at = ?, updated_at = now()
				WHERE branch_id = ? AND status = 'published'`, SubmissionReturnReason, now, r.ID).Error; err != nil {
				return fmt.Errorf("planlimits: unpublish branch: %w", err)
			}
			res.SuspendedBranches = append(res.SuspendedBranches, r.ID)
			if err := s.audit.Log(ctx, db, audit.Event{
				Actor: actor, Action: "branch.suspended", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"branchId": r.ID, "name": r.Name, "reason": string(reason)}, Reason: "Филиал приостановлен: " + r.Name,
			}); err != nil {
				return err
			}
		}
	}
	return nil
}

func itoa(v int64) string { return strconv.FormatInt(v, 10) }
