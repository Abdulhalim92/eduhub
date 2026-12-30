package cashier

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Виды и статусы правил/назначений скидок (CTR-FIN-100, BR-037).
const (
	DiscountPercent = "percent"
	DiscountFixed   = "fixed"

	RuleActive   = "active"
	RuleArchived = "archived"

	AssignActive  = "active"
	AssignRevoked = "revoked"
)

// DiscountRule — правило скидки центра (вид, значение, срок действия, статус). Задаёт владелец.
type DiscountRule struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	Name        string       `gorm:"column:name"`
	Kind        string       `gorm:"column:kind"`
	Percent     int          `gorm:"column:percent"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	ValidUntil  *time.Time   `gorm:"column:valid_until"`
	Status      string       `gorm:"column:status"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
	UpdatedAt   time.Time    `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (DiscountRule) TableName() string { return "discount_rules" }

// DiscountAssignment — назначение правила скидки ученику с причиной (администратор вручную).
type DiscountAssignment struct {
	ID        int64      `gorm:"column:id;primaryKey"`
	CenterID  int64      `gorm:"column:center_id"`
	RuleID    int64      `gorm:"column:rule_id"`
	StudentID int64      `gorm:"column:student_id"`
	Reason    string     `gorm:"column:reason"`
	Status    string     `gorm:"column:status"`
	CreatedBy *int64     `gorm:"column:created_by"`
	CreatedAt time.Time  `gorm:"column:created_at"`
	RevokedAt *time.Time `gorm:"column:revoked_at"`
}

// TableName задаёт имя таблицы для GORM.
func (DiscountAssignment) TableName() string { return "discount_assignments" }

// --- DTO ---

// DiscountRuleDTO — правило скидки для ответа.
type DiscountRuleDTO struct {
	ID         int64        `json:"id"`
	Name       string       `json:"name"`
	Kind       string       `json:"kind"`
	Percent    int          `json:"percent,omitempty"`
	Amount     money.Somoni `json:"amount,omitempty"`
	ValidUntil *time.Time   `json:"validUntil,omitempty"`
	Status     string       `json:"status"`
}

func ruleToDTO(r *DiscountRule) DiscountRuleDTO {
	return DiscountRuleDTO{
		ID: r.ID, Name: r.Name, Kind: r.Kind, Percent: r.Percent,
		Amount: r.AmountDiram, ValidUntil: r.ValidUntil, Status: r.Status,
	}
}

// AssignmentDTO — назначение скидки ученику (с данными правила).
type AssignmentDTO struct {
	ID       int64           `json:"id"`
	RuleID   int64           `json:"ruleId"`
	Rule     DiscountRuleDTO `json:"rule"`
	Reason   string          `json:"reason"`
	Status   string          `json:"status"`
	Assigned time.Time       `json:"assigned"`
}

// --- запросы ---

// CreateRuleRequest — тело создания правила скидки.
type CreateRuleRequest struct {
	Name       string       `json:"name"`
	Kind       string       `json:"kind"`
	Percent    int          `json:"percent"`
	Amount     money.Somoni `json:"amount"`
	ValidUntil *time.Time   `json:"validUntil"`
}

// AssignRequest — тело назначения скидки ученику.
type AssignRequest struct {
	RuleID int64  `json:"ruleId"`
	Reason string `json:"reason"`
}

// --- сервис ---

// CreateRule заводит правило скидки центра (CTR-FIN-100). Процент 1..100 или фиксированная сумма ≥ 1
// сомони; срок действия необязателен. Пишет в аудит.
func (s *Service) CreateRule(ctx context.Context, actor audit.Actor, centerID int64, req CreateRuleRequest) (DiscountRuleDTO, error) {
	name := strings.TrimSpace(req.Name)
	fields := map[string]string{}
	if n := len([]rune(name)); n < 3 || n > 60 {
		fields["name"] = "Название — от 3 до 60 символов"
	}
	switch req.Kind {
	case DiscountPercent:
		if req.Percent < 1 || req.Percent > 100 {
			fields["percent"] = "Процент от 1 до 100"
		}
	case DiscountFixed:
		if req.Amount < money.FromSomoni(1) {
			fields["amount"] = "Сумма — минимум 1 сомони"
		}
	default:
		fields["kind"] = "Вид: percent или fixed"
	}
	if len(fields) > 0 {
		return DiscountRuleDTO{}, apierr.Validation("Проверьте данные правила скидки", fields)
	}

	var out DiscountRuleDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		now := time.Now().UTC()
		rule := &DiscountRule{
			CenterID: centerID, Name: name, Kind: req.Kind, Percent: req.Percent, AmountDiram: req.Amount,
			ValidUntil: req.ValidUntil, Status: RuleActive, CreatedAt: now, UpdatedAt: now,
		}
		if req.Kind == DiscountPercent {
			rule.AmountDiram = 0
		} else {
			rule.Percent = 0
		}
		if err := s.repo.CreateRule(ctx, tx, rule); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "discount.rule_created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"rule": rule.ID, "name": name, "kind": req.Kind},
			Reason: "Создано правило скидки",
		}); err != nil {
			return err
		}
		out = ruleToDTO(rule)
		return nil
	})
	return out, err
}

// ListRules возвращает правила скидок центра.
func (s *Service) ListRules(ctx context.Context, centerID int64) ([]DiscountRuleDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	rules, err := s.repo.Rules(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]DiscountRuleDTO, 0, len(rules))
	for i := range rules {
		out = append(out, ruleToDTO(&rules[i]))
	}
	return out, nil
}

// ArchiveRule архивирует правило: будущие начисления считаются без него, прошлые не пересчитываются
// (крит.3). Пишет в аудит.
func (s *Service) ArchiveRule(ctx context.Context, actor audit.Actor, centerID, ruleID int64) (DiscountRuleDTO, error) {
	var out DiscountRuleDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		rule, err := s.repo.FindRule(ctx, tx, centerID, ruleID)
		if err != nil {
			return err
		}
		if rule.Status == RuleArchived {
			return apierr.Conflict("Правило уже архивировано")
		}
		rule.Status = RuleArchived
		rule.UpdatedAt = time.Now().UTC()
		if err := s.repo.SaveRule(ctx, tx, rule); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "discount.rule_archived", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"rule": rule.ID, "name": rule.Name},
			Reason: "Архивировано правило скидки",
		}); err != nil {
			return err
		}
		out = ruleToDTO(rule)
		return nil
	})
	return out, err
}

// AssignDiscount назначает правило скидки ученику с причиной (крит.2 — без причины отказ). Повтор
// активного назначения отклоняется. Пишет в аудит.
func (s *Service) AssignDiscount(ctx context.Context, actor audit.Actor, centerID, studentID int64, req AssignRequest) (AssignmentDTO, error) {
	reason := strings.TrimSpace(req.Reason)
	if reason == "" {
		return AssignmentDTO{}, apierr.Field("Укажите причину назначения скидки", "reason", "Причина обязательна")
	}
	var out AssignmentDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, access.BranchFilter(ctx), studentID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		rule, err := s.repo.FindRule(ctx, tx, centerID, req.RuleID)
		if err != nil {
			return err
		}
		if rule.Status != RuleActive {
			return apierr.Conflict("Правило скидки архивировано")
		}
		a := &DiscountAssignment{
			CenterID: centerID, RuleID: rule.ID, StudentID: studentID, Reason: reason,
			Status: AssignActive, CreatedBy: actorUID(actor), CreatedAt: time.Now().UTC(),
		}
		if err := s.repo.CreateAssignment(ctx, tx, a); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "discount.assigned", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"assignment": a.ID, "rule": rule.ID, "student": studentID},
			Reason: reason,
		}); err != nil {
			return err
		}
		out = AssignmentDTO{ID: a.ID, RuleID: rule.ID, Rule: ruleToDTO(rule), Reason: reason, Status: a.Status, Assigned: a.CreatedAt}
		return nil
	})
	return out, err
}

// RevokeDiscount снимает назначение скидки: будущие начисления без него, прошлые не пересчитываются
// (крит.3). Пишет в аудит.
func (s *Service) RevokeDiscount(ctx context.Context, actor audit.Actor, centerID, assignmentID int64) error {
	return s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		a, err := s.repo.FindAssignment(ctx, tx, centerID, access.BranchFilter(ctx), assignmentID)
		if err != nil {
			return err
		}
		if a.Status != AssignActive {
			return apierr.Conflict("Скидка уже снята")
		}
		now := time.Now().UTC()
		a.Status = AssignRevoked
		a.RevokedAt = &now
		if err := s.repo.SaveAssignment(ctx, tx, a); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "discount.revoked", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"assignment": a.ID, "rule": a.RuleID, "student": a.StudentID},
			Reason: "Снята скидка ученика",
		})
	})
}

// FamilyAssignResult — итог назначения скидки семье (CTR-FIN-100, A9).
type FamilyAssignResult struct {
	RuleID   int64   `json:"ruleId"`
	Family   []int64 `json:"family"`   // все ученики семьи в центре (общий родитель)
	Assigned []int64 `json:"assigned"` // кому назначено в этот раз (уже имевшие скидку пропущены)
	Reason   string  `json:"reason"`
}

// AssignFamilyDiscount назначает правило скидки всей семье ученика (CTR-FIN-100, A9): семья —
// ученики с общим родителем в пределах центра (student_guardians), плюс сам ученик. Уже имеющие это
// правило пропускаются. Причина обязательна. Пишет в аудит.
func (s *Service) AssignFamilyDiscount(ctx context.Context, actor audit.Actor, centerID, studentID int64, req AssignRequest) (FamilyAssignResult, error) {
	reason := strings.TrimSpace(req.Reason)
	if reason == "" {
		return FamilyAssignResult{}, apierr.Field("Укажите причину назначения скидки", "reason", "Причина обязательна")
	}
	var out FamilyAssignResult
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, access.BranchFilter(ctx), studentID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		rule, err := s.repo.FindRule(ctx, tx, centerID, req.RuleID)
		if err != nil {
			return err
		}
		if rule.Status != RuleActive {
			return apierr.Conflict("Правило скидки архивировано")
		}
		family, err := s.repo.FamilyStudentIDs(ctx, tx, centerID, studentID)
		if err != nil {
			return err
		}
		assigned := make([]int64, 0, len(family))
		for _, sid := range family {
			a := &DiscountAssignment{
				CenterID: centerID, RuleID: rule.ID, StudentID: sid, Reason: reason,
				Status: AssignActive, CreatedBy: actorUID(actor), CreatedAt: time.Now().UTC(),
			}
			ins, err := s.repo.CreateAssignmentIgnoreDup(ctx, tx, a)
			if err != nil {
				return err
			}
			if ins {
				assigned = append(assigned, sid)
			}
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "discount.assigned_family", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"rule": rule.ID, "via": studentID, "family": family, "assigned": assigned},
			Reason: reason,
		}); err != nil {
			return err
		}
		out = FamilyAssignResult{RuleID: rule.ID, Family: family, Assigned: assigned, Reason: reason}
		return nil
	})
	return out, err
}

// ListStudentDiscounts возвращает активные назначения скидок ученика (с данными правил).
func (s *Service) ListStudentDiscounts(ctx context.Context, centerID, studentID int64) ([]AssignmentDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	if _, ok, err := s.repo.StudentInCenter(ctx, s.db, centerID, access.BranchFilter(ctx), studentID); err != nil {
		return nil, err
	} else if !ok {
		return nil, apierr.NotFound("Ученик не найден")
	}
	rows, err := s.repo.StudentAssignments(ctx, centerID, studentID)
	if err != nil {
		return nil, err
	}
	out := make([]AssignmentDTO, 0, len(rows))
	for i := range rows {
		r := rows[i]
		out = append(out, AssignmentDTO{
			ID: r.ID, RuleID: r.RuleID, Reason: r.Reason, Status: r.Status, Assigned: r.CreatedAt,
			Rule: DiscountRuleDTO{ID: r.RuleID, Name: r.RuleName, Kind: r.Kind, Percent: r.Percent, Amount: r.AmountDiram, Status: r.RuleStatus},
		})
	}
	return out, nil
}

// computeDiscount суммирует действующие скидки ученика для начисления месяца (CTR-FIN-100): активные
// назначения активных правил, не истёкших к периоду. Результат не превышает базовую сумму.
func (s *Service) computeDiscount(ctx context.Context, tx *gorm.DB, centerID, studentID int64, period time.Time, base money.Somoni) (money.Somoni, error) {
	rules, err := s.repo.ActiveStudentDiscounts(ctx, tx, centerID, studentID, period)
	if err != nil {
		return 0, err
	}
	var total money.Somoni
	for i := range rules {
		total += discountAmount(&rules[i], base)
	}
	if total > base {
		total = base
	}
	if total < 0 {
		total = 0
	}
	return total, nil
}

// discountAmount вычисляет размер скидки правила от базовой суммы (процент округляется вниз).
func discountAmount(r *DiscountRule, base money.Somoni) money.Somoni {
	switch r.Kind {
	case DiscountPercent:
		return base.Percent(int64(r.Percent))
	case DiscountFixed:
		return r.AmountDiram
	default:
		return 0
	}
}

// --- репозиторий ---

// CreateRule вставляет правило скидки.
func (r *Repository) CreateRule(ctx context.Context, tx *gorm.DB, rule *DiscountRule) error {
	if err := tx.WithContext(ctx).Create(rule).Error; err != nil {
		return fmt.Errorf("cashier: create rule: %w", err)
	}
	return nil
}

// Rules возвращает правила скидок центра (новые сверху).
func (r *Repository) Rules(ctx context.Context, centerID int64) ([]DiscountRule, error) {
	var out []DiscountRule
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: rules: %w", err)
	}
	return out, nil
}

// FindRule возвращает правило центра или NOT_FOUND.
func (r *Repository) FindRule(ctx context.Context, tx *gorm.DB, centerID, ruleID int64) (*DiscountRule, error) {
	var rule DiscountRule
	res := tx.WithContext(ctx).Where("id = ? AND center_id = ?", ruleID, centerID).Limit(1).Find(&rule)
	if res.Error != nil {
		return nil, fmt.Errorf("cashier: find rule: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Правило скидки не найдено")
	}
	return &rule, nil
}

// SaveRule сохраняет правило.
func (r *Repository) SaveRule(ctx context.Context, tx *gorm.DB, rule *DiscountRule) error {
	if err := tx.WithContext(ctx).Save(rule).Error; err != nil {
		return fmt.Errorf("cashier: save rule: %w", err)
	}
	return nil
}

// CreateAssignment вставляет назначение; повтор активного (уникальный индекс) → CONFLICT.
func (r *Repository) CreateAssignment(ctx context.Context, tx *gorm.DB, a *DiscountAssignment) error {
	err := tx.WithContext(ctx).Create(a).Error
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" {
			return apierr.Conflict("Эта скидка уже назначена ученику")
		}
		return fmt.Errorf("cashier: create assignment: %w", err)
	}
	return nil
}

// CreateAssignmentIgnoreDup вставляет назначение, пропуская дубликат активного (ON CONFLICT DO
// NOTHING по частичному уникальному индексу). Возвращает, была ли вставлена новая строка.
func (r *Repository) CreateAssignmentIgnoreDup(ctx context.Context, tx *gorm.DB, a *DiscountAssignment) (bool, error) {
	res := tx.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(a)
	if res.Error != nil {
		return false, fmt.Errorf("cashier: create assignment (ignore dup): %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// FamilyStudentIDs возвращает учеников семьи в центре (общий активный родитель с заданным учеником)
// плюс самого ученика. Порядок: сам ученик первым, затем остальные по возрастанию id.
func (r *Repository) FamilyStudentIDs(ctx context.Context, tx *gorm.DB, centerID, studentID int64) ([]int64, error) {
	var siblings []int64
	err := tx.WithContext(ctx).Raw(`
		SELECT DISTINCT g2.student_id
		FROM student_guardians g1
		JOIN student_guardians g2 ON g2.account_id = g1.account_id AND g2.tenant_id = g1.tenant_id AND g2.status = 'active'
		WHERE g1.student_id = ? AND g1.tenant_id = ? AND g1.status = 'active' AND g2.student_id <> ?
		ORDER BY g2.student_id`, studentID, centerID, studentID).Scan(&siblings).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: family students: %w", err)
	}
	return append([]int64{studentID}, siblings...), nil
}

// FindAssignment возвращает назначение центра или NOT_FOUND.
func (r *Repository) FindAssignment(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*DiscountAssignment, error) {
	var a DiscountAssignment
	res := visibleStudentRows(tx.WithContext(ctx), branchID, "student_id").Where("id = ? AND center_id = ?", id, centerID).Limit(1).Find(&a)
	if res.Error != nil {
		return nil, fmt.Errorf("cashier: find assignment: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Назначение скидки не найдено")
	}
	return &a, nil
}

// SaveAssignment сохраняет назначение.
func (r *Repository) SaveAssignment(ctx context.Context, tx *gorm.DB, a *DiscountAssignment) error {
	if err := tx.WithContext(ctx).Save(a).Error; err != nil {
		return fmt.Errorf("cashier: save assignment: %w", err)
	}
	return nil
}

// StudentAssignmentRow — назначение ученика с полями правила.
type StudentAssignmentRow struct {
	ID          int64        `gorm:"column:id"`
	RuleID      int64        `gorm:"column:rule_id"`
	Reason      string       `gorm:"column:reason"`
	Status      string       `gorm:"column:status"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
	RuleName    string       `gorm:"column:rule_name"`
	Kind        string       `gorm:"column:kind"`
	Percent     int          `gorm:"column:percent"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	RuleStatus  string       `gorm:"column:rule_status"`
}

// StudentAssignments возвращает активные назначения скидок ученика с данными правил.
func (r *Repository) StudentAssignments(ctx context.Context, centerID, studentID int64) ([]StudentAssignmentRow, error) {
	var out []StudentAssignmentRow
	err := r.db.WithContext(ctx).Table("discount_assignments AS a").
		Select("a.id, a.rule_id, a.reason, a.status, a.created_at, "+
			"r.name AS rule_name, r.kind, r.percent, r.amount_somoni, r.status AS rule_status").
		Joins("JOIN discount_rules r ON r.id = a.rule_id").
		Where("a.center_id = ? AND a.student_id = ? AND a.status = ?", centerID, studentID, AssignActive).
		Order("a.id DESC").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: student assignments: %w", err)
	}
	return out, nil
}

// ActiveStudentDiscounts возвращает действующие правила скидок ученика на период: активные назначения
// активных правил, не истёкших к периоду (valid_until IS NULL ИЛИ valid_until > period).
func (r *Repository) ActiveStudentDiscounts(ctx context.Context, tx *gorm.DB, centerID, studentID int64, period time.Time) ([]DiscountRule, error) {
	var out []DiscountRule
	err := tx.WithContext(ctx).Table("discount_rules AS r").
		Joins("JOIN discount_assignments a ON a.rule_id = r.id").
		Where("a.center_id = ? AND a.student_id = ? AND a.status = ? AND r.status = ? AND (r.valid_until IS NULL OR r.valid_until > ?)",
			centerID, studentID, AssignActive, RuleActive, period).
		Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: active student discounts: %w", err)
	}
	return out, nil
}
