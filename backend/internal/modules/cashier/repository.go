package cashier

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к данным кассы и зарплат. Центры/группы/ученики/преподаватели читаются сырым SQL.
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий кассы.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// CenterInfo — срез центра (статус, состояние подписки, название).
type CenterInfo struct {
	ID                int64  `gorm:"column:id"`
	Name              string `gorm:"column:name"`
	Status            string `gorm:"column:status"`
	SubscriptionState string `gorm:"column:subscription_state"`
}

// Center читает срез центра или NOT_FOUND.
func (r *Repository) Center(ctx context.Context, tx *gorm.DB, id int64) (*CenterInfo, error) {
	var c CenterInfo
	res := tx.WithContext(ctx).Table("centers").Select("id, name, status, subscription_state").Where("id = ?", id).Scan(&c)
	if res.Error != nil {
		return nil, fmt.Errorf("cashier: center: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Центр не найден")
	}
	return &c, nil
}

// StudentInCenter сообщает статус ученика центра (ok=false — нет).
func (r *Repository) StudentInCenter(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, studentID int64) (status string, ok bool, err error) {
	var row struct {
		Status string `gorm:"column:status"`
	}
	res := access.StudentsIn(tx.WithContext(ctx).Table("students"), branchID, "").Select("status").Where("id = ? AND center_id = ?", studentID, centerID).Scan(&row)
	if res.Error != nil {
		return "", false, fmt.Errorf("cashier: student: %w", res.Error)
	}
	return row.Status, res.RowsAffected > 0, nil
}

// GroupInCenter сообщает, что группа принадлежит центру.
func (r *Repository) GroupInCenter(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, groupID int64) (bool, error) {
	var n int64
	err := access.GroupsIn(tx.WithContext(ctx).Table("groups"), branchID, "branch_id").Where("id = ? AND center_id = ?", groupID, centerID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("cashier: group: %w", err)
	}
	return n > 0, nil
}

// TeacherExists проверяет активного преподавателя центра.
func (r *Repository) TeacherExists(ctx context.Context, tx *gorm.DB, centerID, teacherID int64) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Table("staff").
		Where("id = ? AND center_id = ? AND role = 'teacher' AND status = 'active'", teacherID, centerID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("cashier: teacher: %w", err)
	}
	return n > 0, nil
}

// StudentCoin возвращает текущий баланс баллов ученика.
func (r *Repository) StudentCoin(ctx context.Context, tx *gorm.DB, studentID int64) (int, error) {
	var coin int
	err := tx.WithContext(ctx).Table("students").Select("coin").Where("id = ?", studentID).Scan(&coin).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: student coin: %w", err)
	}
	return coin, nil
}

// StudentCoinForUpdate блокирует строку ученика и возвращает баланс баллов (защита от гонки списаний).
func (r *Repository) StudentCoinForUpdate(ctx context.Context, tx *gorm.DB, studentID int64) (int, error) {
	var coin int
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).
		Table("students").Select("coin").Where("id = ?", studentID).Scan(&coin).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: lock student coin: %w", err)
	}
	return coin, nil
}

// AddCoinCache изменяет кэш баллов ученика (students.coin) на delta (может быть отрицательным).
func (r *Repository) AddCoinCache(ctx context.Context, tx *gorm.DB, studentID int64, delta int) error {
	err := tx.WithContext(ctx).Exec("UPDATE students SET coin = coin + ?, updated_at = now() WHERE id = ?", delta, studentID).Error
	if err != nil {
		return fmt.Errorf("cashier: coin cache: %w", err)
	}
	return nil
}

// CreateLot вставляет лот баллов.
func (r *Repository) CreateLot(ctx context.Context, tx *gorm.DB, l *PointLot) error {
	if err := tx.WithContext(ctx).Create(l).Error; err != nil {
		return fmt.Errorf("cashier: create lot: %w", err)
	}
	return nil
}

// ActiveLotsForUpdate блокирует неистёкшие на момент now лоты ученика с остатком > 0 в порядке FIFO по сроку (без срока — в конце, BR-030).
func (r *Repository) ActiveLotsForUpdate(ctx context.Context, tx *gorm.DB, centerID, studentID int64, now time.Time) ([]PointLot, error) {
	var out []PointLot
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).
		Where("center_id = ? AND student_id = ? AND remaining > 0 AND (expires_at IS NULL OR expires_at > ?)", centerID, studentID, now).
		Order("expires_at ASC NULLS LAST, id ASC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: active lots: %w", err)
	}
	return out, nil
}

// ActivePointsBalance — сумма остатков неистёкших лотов ученика на момент now (источник истины баллов, BR-030).
func (r *Repository) ActivePointsBalance(ctx context.Context, tx *gorm.DB, centerID, studentID int64, now time.Time) (int, error) {
	var sum int
	err := tx.WithContext(ctx).Model(&PointLot{}).
		Where("center_id = ? AND student_id = ? AND remaining > 0 AND (expires_at IS NULL OR expires_at > ?)", centerID, studentID, now).
		Select("COALESCE(SUM(remaining), 0)").Scan(&sum).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: active points balance: %w", err)
	}
	return sum, nil
}

// ExpiredLotsForUpdate блокирует лоты с истёкшим сроком и остатком > 0 (для сгорания).
func (r *Repository) ExpiredLotsForUpdate(ctx context.Context, tx *gorm.DB, centerID int64, now time.Time) ([]PointLot, error) {
	var out []PointLot
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).
		Where("center_id = ? AND remaining > 0 AND expires_at IS NOT NULL AND expires_at <= ?", centerID, now).
		Order("id").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: expired lots: %w", err)
	}
	return out, nil
}

// SaveLot сохраняет изменения лота.
func (r *Repository) SaveLot(ctx context.Context, tx *gorm.DB, l *PointLot) error {
	if err := tx.WithContext(ctx).Save(l).Error; err != nil {
		return fmt.Errorf("cashier: save lot: %w", err)
	}
	return nil
}

// PointsPaidForCharge возвращает сумму (деньгами) уже оплаченную баллами по начислению — для контроля
// доли оплаты баллами (CTR-FIN-030: не более 50% стоимости месяца).
func (r *Repository) PointsPaidForCharge(ctx context.Context, tx *gorm.DB, chargeID int64) (money.Somoni, error) {
	var sum money.Somoni
	err := tx.WithContext(ctx).Model(&Payment{}).
		Where("charge_id = ? AND method = ? AND status = ?", chargeID, MethodPoints, PayPaid).
		Select("COALESCE(SUM(final_somoni), 0)").Scan(&sum).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: points paid for charge: %w", err)
	}
	return sum, nil
}

// DeleteConsumedLotsBefore удаляет полностью потреблённые лоты (remaining = 0) с датой начисления раньше
// before — очистка истории баллов (BR-030: хранение 24 месяца). Активные лоты (remaining > 0)
// не трогаются, поэтому кэш баллов не рассинхронизируется. Возвращает число удалённых лотов.
func (r *Repository) DeleteConsumedLotsBefore(ctx context.Context, tx *gorm.DB, centerID int64, before time.Time) (int64, error) {
	res := tx.WithContext(ctx).
		Where("center_id = ? AND remaining = 0 AND granted_at < ?", centerID, before).
		Delete(&PointLot{})
	if res.Error != nil {
		return 0, fmt.Errorf("cashier: delete consumed lots: %w", res.Error)
	}
	return res.RowsAffected, nil
}

// --- настройки ---

// Settings возвращает настройки кассы центра (nil — не заданы).
func (r *Repository) Settings(ctx context.Context, tx *gorm.DB, centerID int64) (*CashSettings, error) {
	var s CashSettings
	err := tx.WithContext(ctx).First(&s, "center_id = ?", centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: settings: %w", err)
	}
	return &s, nil
}

// UpsertSettings задаёт настройки кассы центра.
func (r *Repository) UpsertSettings(ctx context.Context, tx *gorm.DB, s *CashSettings) error {
	err := tx.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "center_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"coin_rate", "max_discount_pct", "coin_ttl_days", "large_reversal_somoni", "updated_at"}),
	}).Create(s).Error
	if err != nil {
		return fmt.Errorf("cashier: upsert settings: %w", err)
	}
	return nil
}

// --- смены ---

// CreateShift открывает смену.
func (r *Repository) CreateShift(ctx context.Context, tx *gorm.DB, s *CashShift) error {
	if err := tx.WithContext(ctx).Create(s).Error; err != nil {
		return fmt.Errorf("cashier: create shift: %w", err)
	}
	return nil
}

// FindShift возвращает смену центра или NOT_FOUND.
func (r *Repository) FindShift(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*CashShift, error) {
	var s CashShift
	err := access.GroupsIn(tx.WithContext(ctx), branchID, "branch_id").First(&s, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Смена не найдена")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: find shift: %w", err)
	}
	return &s, nil
}

// SaveShift сохраняет изменения смены.
func (r *Repository) SaveShift(ctx context.Context, tx *gorm.DB, s *CashShift) error {
	if err := tx.WithContext(ctx).Save(s).Error; err != nil {
		return fmt.Errorf("cashier: save shift: %w", err)
	}
	return nil
}

// OpenShift возвращает открытую смену центра (nil — нет открытой).
func (r *Repository) OpenShift(ctx context.Context, tx *gorm.DB, centerID int64, owner ShiftOwner) (*CashShift, error) {
	var s CashShift
	q := tx.WithContext(ctx).Where("center_id = ? AND status = ?", centerID, ShiftOpen)
	if owner.Restricted {
		// одна открытая смена на кассира, привязанная к его филиалу (BR-038)
		q = access.GroupsIn(q, owner.BranchID, "branch_id").Where("opened_by = ?", owner.AccountID)
	} else {
		q = q.Where("branch_id IS NULL")
	}
	err := q.Order("id DESC").First(&s).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: open shift: %w", err)
	}
	return &s, nil
}

// --- оплаты ---

// NextReceiptNo выдаёт следующий номер чека.
func (r *Repository) NextReceiptNo(ctx context.Context, tx *gorm.DB) (string, error) {
	var n int64
	if err := tx.WithContext(ctx).Raw("SELECT nextval('receipt_no_seq')").Scan(&n).Error; err != nil {
		return "", fmt.Errorf("cashier: next receipt: %w", err)
	}
	return "R-" + strconv.FormatInt(n, 10), nil
}

// CreatePayment вставляет чек. Нарушение уникального индекса номера p2p-транзакции (BR-033) переводится
// в TX_DUPLICATE — защита от гонок, когда pre-check прошли два параллельных запроса.
func (r *Repository) CreatePayment(ctx context.Context, tx *gorm.DB, p *Payment) error {
	if err := tx.WithContext(ctx).Create(p).Error; err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "uq_payment_tx" {
			return apierr.New(apierr.CodeTxDuplicate, "Этот номер транзакции уже внесён в центре")
		}
		return fmt.Errorf("cashier: create payment: %w", err)
	}
	return nil
}

// P2PTxExists сообщает, есть ли в центре платёж с таким номером p2p-транзакции (BR-033).
func (r *Repository) P2PTxExists(ctx context.Context, tx *gorm.DB, centerID int64, txNo string) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Model(&Payment{}).Where("center_id = ? AND tx_no = ?", centerID, txNo).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("cashier: p2p tx exists: %w", err)
	}
	return n > 0, nil
}

// FindPayment возвращает чек центра или NOT_FOUND.
func (r *Repository) FindPayment(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*Payment, error) {
	var p Payment
	err := visibleStudentRows(tx.WithContext(ctx), branchID, "student_id").First(&p, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Чек не найден")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: find payment: %w", err)
	}
	return &p, nil
}

// SavePayment сохраняет изменения чека.
func (r *Repository) SavePayment(ctx context.Context, tx *gorm.DB, p *Payment) error {
	if err := tx.WithContext(ctx).Save(p).Error; err != nil {
		return fmt.Errorf("cashier: save payment: %w", err)
	}
	return nil
}

// Payments возвращает чеки центра (новые сверху).
func (r *Repository) Payments(ctx context.Context, centerID int64, branchID *int64) ([]Payment, error) {
	var out []Payment
	err := visibleStudentRows(r.db.WithContext(ctx), branchID, "student_id").Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: payments: %w", err)
	}
	return out, nil
}

// PaymentsInShift возвращает чеки смены (для Z-отчёта).
func (r *Repository) PaymentsInShift(ctx context.Context, shiftID int64) ([]Payment, error) {
	var out []Payment
	err := r.db.WithContext(ctx).Where("shift_id = ?", shiftID).Order("id").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: payments in shift: %w", err)
	}
	return out, nil
}

// --- оплаченные уроки ---

// AddLessons изменяет оплаченные уроки (ученик, группа); остаток не ниже 0. Возвращает новый остаток.
func (r *Repository) AddLessons(ctx context.Context, tx *gorm.DB, studentID, groupID int64, delta int) (int, error) {
	err := tx.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "student_id"}, {Name: "group_id"}},
		DoUpdates: clause.Assignments(map[string]any{"paid": gorm.Expr("GREATEST(lesson_balances.paid + ?, 0)", delta), "updated_at": time.Now().UTC()}),
	}).Create(&LessonBalance{StudentID: studentID, GroupID: groupID, Paid: maxInt(delta, 0)}).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: add lessons: %w", err)
	}
	var paid int
	if err := tx.WithContext(ctx).Table("lesson_balances").Select("paid").
		Where("student_id = ? AND group_id = ?", studentID, groupID).Scan(&paid).Error; err != nil {
		return 0, fmt.Errorf("cashier: lesson balance: %w", err)
	}
	return paid, nil
}

// LessonBalance возвращает оплаченные уроки (ученик, группа).
func (r *Repository) LessonBalance(ctx context.Context, studentID, groupID int64) (int, error) {
	var paid int
	err := r.db.WithContext(ctx).Table("lesson_balances").Select("COALESCE(paid,0)").
		Where("student_id = ? AND group_id = ?", studentID, groupID).Scan(&paid).Error
	if err != nil {
		return 0, fmt.Errorf("cashier: get lesson balance: %w", err)
	}
	return paid, nil
}

// --- зарплаты ---

// SchemeFor возвращает схему для (преподаватель, группа) или дефолтную (group_id NULL); nil — нет.
func (r *Repository) SchemeFor(ctx context.Context, tx *gorm.DB, teacherID int64, groupID *int64) (*SalaryScheme, error) {
	if groupID != nil {
		var s SalaryScheme
		err := tx.WithContext(ctx).First(&s, "teacher_id = ? AND group_id = ?", teacherID, *groupID).Error
		if err == nil {
			return &s, nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, fmt.Errorf("cashier: scheme for group: %w", err)
		}
	}
	var s SalaryScheme
	err := tx.WithContext(ctx).First(&s, "teacher_id = ? AND group_id IS NULL", teacherID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: default scheme: %w", err)
	}
	return &s, nil
}

// UpsertScheme задаёт схему (teacher, group). Уникальность — по функциональному индексу
// (teacher_id, COALESCE(group_id,0)), поэтому ищем существующую вручную и обновляем либо создаём.
func (r *Repository) UpsertScheme(ctx context.Context, tx *gorm.DB, s *SalaryScheme) error {
	var existing SalaryScheme
	err := tx.WithContext(ctx).Where("teacher_id = ? AND group_id IS NOT DISTINCT FROM ?", s.TeacherID, s.GroupID).First(&existing).Error
	if err == nil {
		s.ID = existing.ID
		s.CreatedAt = existing.CreatedAt
		if uerr := tx.WithContext(ctx).Model(&SalaryScheme{}).Where("id = ?", existing.ID).Updates(map[string]any{
			"type": s.Type, "rate_somoni": s.RateDiram, "percent": s.Percent,
			"lesson_price_somoni": s.LessonPriceDiram, "updated_at": time.Now().UTC(),
		}).Error; uerr != nil {
			return fmt.Errorf("cashier: update scheme: %w", uerr)
		}
		return nil
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return fmt.Errorf("cashier: find scheme: %w", err)
	}
	if cerr := tx.WithContext(ctx).Create(s).Error; cerr != nil {
		return fmt.Errorf("cashier: create scheme: %w", cerr)
	}
	return nil
}

// --- расходы (CTR-FIN-080) ---

// CreateExpense вставляет расход.
func (r *Repository) CreateExpense(ctx context.Context, tx *gorm.DB, e *Expense) error {
	if err := tx.WithContext(ctx).Create(e).Error; err != nil {
		return fmt.Errorf("cashier: create expense: %w", err)
	}
	return nil
}

// MaterializeExpense вставляет расход из шаблона идемпотентно: при конфликте по уникальному индексу
// (center_id, recurring_id, period) ничего не делает. Возвращает true, если строка создана.
func (r *Repository) MaterializeExpense(ctx context.Context, tx *gorm.DB, e *Expense) (bool, error) {
	res := tx.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(e)
	if res.Error != nil {
		return false, fmt.Errorf("cashier: materialize expense: %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// FindExpense возвращает расход центра или NOT_FOUND.
func (r *Repository) FindExpense(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*Expense, error) {
	var e Expense
	err := access.GroupsIn(tx.WithContext(ctx), branchID, "branch_id").First(&e, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Расход не найден")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: find expense: %w", err)
	}
	return &e, nil
}

// SaveExpense сохраняет изменения расхода.
func (r *Repository) SaveExpense(ctx context.Context, tx *gorm.DB, e *Expense) error {
	if err := tx.WithContext(ctx).Save(e).Error; err != nil {
		return fmt.Errorf("cashier: save expense: %w", err)
	}
	return nil
}

// Expenses возвращает расходы центра (новые сверху).
func (r *Repository) Expenses(ctx context.Context, centerID int64, branchID *int64) ([]Expense, error) {
	var out []Expense
	err := access.GroupsIn(r.db.WithContext(ctx), branchID, "branch_id").Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: expenses: %w", err)
	}
	return out, nil
}

// CreateRecurring вставляет шаблон повторяющегося расхода.
func (r *Repository) CreateRecurring(ctx context.Context, tx *gorm.DB, rec *RecurringExpense) error {
	if err := tx.WithContext(ctx).Create(rec).Error; err != nil {
		return fmt.Errorf("cashier: create recurring: %w", err)
	}
	return nil
}

// FindRecurring возвращает шаблон центра или NOT_FOUND.
func (r *Repository) FindRecurring(ctx context.Context, tx *gorm.DB, centerID, id int64) (*RecurringExpense, error) {
	var rec RecurringExpense
	err := tx.WithContext(ctx).First(&rec, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Шаблон расхода не найден")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: find recurring: %w", err)
	}
	return &rec, nil
}

// SaveRecurring сохраняет изменения шаблона.
func (r *Repository) SaveRecurring(ctx context.Context, tx *gorm.DB, rec *RecurringExpense) error {
	if err := tx.WithContext(ctx).Save(rec).Error; err != nil {
		return fmt.Errorf("cashier: save recurring: %w", err)
	}
	return nil
}

// ListRecurring возвращает шаблоны центра (новые сверху).
func (r *Repository) ListRecurring(ctx context.Context, centerID int64) ([]RecurringExpense, error) {
	var out []RecurringExpense
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: recurring list: %w", err)
	}
	return out, nil
}

// ActiveRecurring возвращает активные шаблоны центра для материализации.
func (r *Repository) ActiveRecurring(ctx context.Context, tx *gorm.DB, centerID int64) ([]RecurringExpense, error) {
	var out []RecurringExpense
	err := tx.WithContext(ctx).Where("center_id = ? AND active", centerID).Order("id").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: active recurring: %w", err)
	}
	return out, nil
}

// --- начисления (CTR-FIN-050) ---

// StudentGroupPrice — активный ученик с группой и ценой группы для месячной задачи.
type StudentGroupPrice struct {
	StudentID  int64        `gorm:"column:student_id"`
	GroupID    int64        `gorm:"column:group_id"`
	PriceDiram money.Somoni `gorm:"column:price_somoni"`
}

// ActiveStudentsWithGroup возвращает активных учеников центра с активной группой и заданной ценой (>0).
func (r *Repository) ActiveStudentsWithGroup(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64) ([]StudentGroupPrice, error) {
	var out []StudentGroupPrice
	err := tx.WithContext(ctx).Raw(`
		SELECT s.id AS student_id, s.group_id AS group_id, g.price_somoni AS price_somoni
		FROM students s JOIN groups g ON g.id = s.group_id
		WHERE s.center_id = ? AND s.status = 'active' AND g.status = 'active' AND g.price_somoni > 0
		AND (?::bigint IS NULL OR g.branch_id = ?::bigint)
		ORDER BY s.id`, centerID, branchID, branchID).Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: active students with group: %w", err)
	}
	return out, nil
}

// MaterializeCharge вставляет начисление идемпотентно: при конфликте (центр, ученик, группа, месяц)
// ничего не делает. Возвращает true, если строка создана.
func (r *Repository) MaterializeCharge(ctx context.Context, tx *gorm.DB, c *Charge) (bool, error) {
	res := tx.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(c)
	if res.Error != nil {
		return false, fmt.Errorf("cashier: materialize charge: %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// CreateCharge вставляет начисление; повтор (центр, ученик, группа, месяц) → CONFLICT (BR-028).
func (r *Repository) CreateCharge(ctx context.Context, tx *gorm.DB, c *Charge) error {
	if err := tx.WithContext(ctx).Create(c).Error; err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "uq_charge_period" {
			return apierr.Conflict("Начисление на этот месяц уже есть")
		}
		return fmt.Errorf("cashier: create charge: %w", err)
	}
	return nil
}

// FindCharge возвращает начисление центра или NOT_FOUND.
func (r *Repository) FindCharge(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*Charge, error) {
	var c Charge
	err := visibleStudentRows(tx.WithContext(ctx), branchID, "student_id").First(&c, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Начисление не найдено")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: find charge: %w", err)
	}
	return &c, nil
}

// SaveCharge сохраняет изменения начисления.
func (r *Repository) SaveCharge(ctx context.Context, tx *gorm.DB, c *Charge) error {
	if err := tx.WithContext(ctx).Save(c).Error; err != nil {
		return fmt.Errorf("cashier: save charge: %w", err)
	}
	return nil
}

// FindChargeForUpdate блокирует (FOR UPDATE) начисление за месяц для связки «ученик + группа».
// ok=false, если начисления нет. Используется при распределении платежа (CTR-FIN-020, конкурентность).
func (r *Repository) FindChargeForUpdate(ctx context.Context, tx *gorm.DB, centerID, studentID, groupID int64, period time.Time) (*Charge, bool, error) {
	var c Charge
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).
		First(&c, "center_id = ? AND student_id = ? AND group_id = ? AND period = ?", centerID, studentID, groupID, period).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, false, nil
	}
	if err != nil {
		return nil, false, fmt.Errorf("cashier: lock charge: %w", err)
	}
	return &c, true, nil
}

// LockChargeByID блокирует (FOR UPDATE) начисление центра по id (для сторно платежа).
func (r *Repository) LockChargeByID(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, id int64) (*Charge, error) {
	var c Charge
	err := visibleStudentRows(tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}), branchID, "student_id").
		First(&c, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Начисление не найдено")
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: lock charge by id: %w", err)
	}
	return &c, nil
}

// AddStudentOverpay изменяет лишний остаток ученика (не ниже 0).
func (r *Repository) AddStudentOverpay(ctx context.Context, tx *gorm.DB, studentID int64, delta money.Somoni) error {
	err := tx.WithContext(ctx).Table("students").Where("id = ?", studentID).
		Update("overpay_somoni", gorm.Expr("GREATEST(overpay_somoni + ?, 0)", delta)).Error
	if err != nil {
		return fmt.Errorf("cashier: add overpay: %w", err)
	}
	return nil
}

// ChargesForStudentGroup возвращает начисления связки «ученик + группа» (для переноса долга).
func (r *Repository) ChargesForStudentGroup(ctx context.Context, tx *gorm.DB, centerID, studentID, groupID int64) ([]Charge, error) {
	var out []Charge
	err := tx.WithContext(ctx).Where("center_id = ? AND student_id = ? AND group_id = ?", centerID, studentID, groupID).
		Order("period").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: charges for student group: %w", err)
	}
	return out, nil
}

// nameRow — пара id→имя для карт имён (ученики, группы).
type nameRow struct {
	ID   int64  `gorm:"column:id"`
	Name string `gorm:"column:name"`
}

func namesMap(ctx context.Context, db *gorm.DB, table string, centerID int64) (map[int64]string, error) {
	var rows []nameRow
	if err := db.WithContext(ctx).Table(table).Select("id, name").Where("center_id = ?", centerID).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("cashier: names %s: %w", table, err)
	}
	m := make(map[int64]string, len(rows))
	for _, r := range rows {
		m[r.ID] = r.Name
	}
	return m, nil
}

// StudentNames возвращает карту id→имя учеников центра (для обогащения списков начислений/оплат).
func (r *Repository) StudentNames(ctx context.Context, centerID int64) (map[int64]string, error) {
	return namesMap(ctx, r.db, "students", centerID)
}

// GroupNames возвращает карту id→название групп центра.
func (r *Repository) GroupNames(ctx context.Context, centerID int64) (map[int64]string, error) {
	return namesMap(ctx, r.db, "groups", centerID)
}

// Charges возвращает начисления центра с опциональными фильтрами по ученику и месяцу (новые сверху).
func (r *Repository) Charges(ctx context.Context, centerID int64, branchID *int64, studentID int64, period *time.Time) ([]Charge, error) {
	q := visibleStudentRows(r.db.WithContext(ctx), branchID, "student_id").Where("center_id = ?", centerID)
	if studentID != 0 {
		q = q.Where("student_id = ?", studentID)
	}
	if period != nil {
		q = q.Where("period = ?", *period)
	}
	var out []Charge
	if err := q.Order("period DESC, id DESC").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("cashier: charges: %w", err)
	}
	return out, nil
}

// Schemes возвращает схемы преподавателя (или все центра, если teacherID=0).
func (r *Repository) Schemes(ctx context.Context, centerID, teacherID int64) ([]SalaryScheme, error) {
	q := r.db.WithContext(ctx).Where("center_id = ?", centerID)
	if teacherID != 0 {
		q = q.Where("teacher_id = ?", teacherID)
	}
	var out []SalaryScheme
	if err := q.Order("id").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("cashier: schemes: %w", err)
	}
	return out, nil
}

// HasAccrual сообщает, начислена ли уже зарплата за занятие (идемпотентность «Проведён»).
func (r *Repository) HasAccrual(ctx context.Context, tx *gorm.DB, lessonID int64) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Model(&SalaryAccrual{}).Where("lesson_id = ?", lessonID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("cashier: has accrual: %w", err)
	}
	return n > 0, nil
}

// CreateAccrual вставляет начисление зарплаты.
func (r *Repository) CreateAccrual(ctx context.Context, tx *gorm.DB, a *SalaryAccrual) error {
	if err := tx.WithContext(ctx).Create(a).Error; err != nil {
		return fmt.Errorf("cashier: create accrual: %w", err)
	}
	return nil
}

// TeacherScope — явный выбор преподавателей для выборок зарплаты: все преподаватели центра или один.
// Нулевое значение не означает «все»: оно невалидно и отклоняется репозиторием.
type TeacherScope struct {
	set bool
	all bool
	id  int64
}

// AllTeachers выбирает всех преподавателей центра.
func AllTeachers() TeacherScope { return TeacherScope{set: true, all: true} }

// OnlyTeacher выбирает одного преподавателя; id <= 0 даёт ошибку при выборке, а не «всех».
func OnlyTeacher(id int64) TeacherScope { return TeacherScope{set: true, id: id} }

// salaryScope проверяет обязательность центра и корректность выбора преподавателя и накладывает фильтры.
func (r *Repository) salaryScope(ctx context.Context, centerID int64, scope TeacherScope) (*gorm.DB, error) {
	if centerID <= 0 {
		return nil, errors.New("cashier: не указан центр")
	}
	if !scope.set || (!scope.all && scope.id <= 0) {
		return nil, errors.New("cashier: не указан преподаватель")
	}
	q := r.db.WithContext(ctx).Where("center_id = ?", centerID)
	if !scope.all {
		q = q.Where("teacher_id = ?", scope.id)
	}
	return q, nil
}

// Accruals возвращает начисления выбранных преподавателей в диапазоне дат.
func (r *Repository) Accruals(ctx context.Context, centerID int64, scope TeacherScope, from, to *time.Time) ([]SalaryAccrual, error) {
	q, err := r.salaryScope(ctx, centerID, scope)
	if err != nil {
		return nil, err
	}
	if from != nil {
		q = q.Where("at >= ?", *from)
	}
	if to != nil {
		q = q.Where("at <= ?", *to)
	}
	var out []SalaryAccrual
	if err := q.Order("at DESC, id DESC").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("cashier: accruals: %w", err)
	}
	return out, nil
}

// CreateEntry вставляет ручную запись зарплаты (CTR-PAY-030).
func (r *Repository) CreateEntry(ctx context.Context, tx *gorm.DB, e *SalaryEntry) error {
	if err := tx.WithContext(ctx).Create(e).Error; err != nil {
		return fmt.Errorf("cashier: create salary entry: %w", err)
	}
	return nil
}

// Entries возвращает ручные записи зарплаты центра (опционально по преподавателю и месяцу), новые сверху.
func (r *Repository) Entries(ctx context.Context, centerID int64, scope TeacherScope, period *time.Time) ([]SalaryEntry, error) {
	q, err := r.salaryScope(ctx, centerID, scope)
	if err != nil {
		return nil, err
	}
	if period != nil {
		q = q.Where("period = ?", *period)
	}
	var out []SalaryEntry
	if err := q.Order("created_at DESC, id DESC").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("cashier: salary entries: %w", err)
	}
	return out, nil
}

// EntriesForMonth возвращает все ручные записи зарплаты центра за месяц (для отчёта о прибыли).
func (r *Repository) EntriesForMonth(ctx context.Context, centerID int64, month time.Time) ([]SalaryEntry, error) {
	var out []SalaryEntry
	err := r.db.WithContext(ctx).Where("center_id = ? AND period = ?", centerID, month).Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: salary entries for month: %w", err)
	}
	return out, nil
}

// CreatePayout вставляет отметку выплаты.
func (r *Repository) CreatePayout(ctx context.Context, tx *gorm.DB, p *SalaryPayout) error {
	if err := tx.WithContext(ctx).Create(p).Error; err != nil {
		return fmt.Errorf("cashier: create payout: %w", err)
	}
	return nil
}

// Payouts возвращает отметки выплат центра (опционально по преподавателю и месяцу), новые сверху.
func (r *Repository) Payouts(ctx context.Context, centerID int64, scope TeacherScope, period *time.Time) ([]SalaryPayout, error) {
	q, err := r.salaryScope(ctx, centerID, scope)
	if err != nil {
		return nil, err
	}
	if period != nil {
		q = q.Where("period = ?", *period)
	}
	var out []SalaryPayout
	if err := q.Order("paid_at DESC, id DESC").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("cashier: payouts: %w", err)
	}
	return out, nil
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

// visibleStudentRows ограничивает выборку строками учеников, видимых области доступа (BR-038):
// col — колонка student_id, branchID — область роли (nil — без ограничения).
func visibleStudentRows(q *gorm.DB, branchID *int64, col string) *gorm.DB {
	if branchID == nil {
		return q
	}
	ids := access.StudentsIn(q.Session(&gorm.Session{NewDB: true}).Table("students").Select("id"), branchID, "")
	return q.Where(col+" IN (?)", ids)
}

// PayoutMethod — способ получения зарплаты сотрудника в центре; nil — не указан.
func (r *Repository) PayoutMethod(ctx context.Context, tx *gorm.DB, centerID, staffID int64) (*PayoutMethod, error) {
	var m PayoutMethod
	err := tx.WithContext(ctx).Where("center_id = ? AND staff_id = ?", centerID, staffID).Take(&m).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("cashier: payout method: %w", err)
	}
	return &m, nil
}

// SavePayoutMethod сохраняет способ получения зарплаты (один на сотрудника в центре).
func (r *Repository) SavePayoutMethod(ctx context.Context, tx *gorm.DB, m *PayoutMethod) error {
	if err := tx.WithContext(ctx).Save(m).Error; err != nil {
		return fmt.Errorf("cashier: payout method: %w", err)
	}
	return nil
}

// PaidTotal — сумма выплат преподавателю за месяц.
func (r *Repository) PaidTotal(ctx context.Context, tx *gorm.DB, centerID, teacherID int64, month time.Time) (money.Somoni, error) {
	var total money.Somoni
	if err := tx.WithContext(ctx).Table("salary_payouts").Select("COALESCE(sum(amount_somoni), 0)").
		Where("center_id = ? AND teacher_id = ? AND period = ?", centerID, teacherID, month).Scan(&total).Error; err != nil {
		return 0, fmt.Errorf("cashier: paid total: %w", err)
	}
	return total, nil
}

// LockStaff блокирует строку сотрудника: выплаты одному преподавателю сериализуются.
func (r *Repository) LockStaff(ctx context.Context, tx *gorm.DB, staffID int64) error {
	if err := tx.WithContext(ctx).Exec("SELECT 1 FROM staff WHERE id = ? FOR UPDATE", staffID).Error; err != nil {
		return fmt.Errorf("cashier: lock staff: %w", err)
	}
	return nil
}

// UploadedFileExists — загруженный файл центра существует.
func (r *Repository) UploadedFileExists(ctx context.Context, tx *gorm.DB, centerID, fileID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("files").Where("id = ? AND center_id = ? AND status = 'uploaded'", fileID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("cashier: proof file: %w", err)
	}
	return n > 0, nil
}

// LastPayout — последняя выплата преподавателю за месяц (пустая — выплат нет).
func (r *Repository) LastPayout(ctx context.Context, centerID, teacherID int64, month time.Time) (lastPayout, error) {
	var last lastPayout
	if err := r.db.WithContext(ctx).Table("salary_payouts").Select("method, paid_at").
		Where("center_id = ? AND teacher_id = ? AND period = ?", centerID, teacherID, month).Order("paid_at DESC, id DESC").Limit(1).Scan(&last).Error; err != nil {
		return last, fmt.Errorf("cashier: last payout: %w", err)
	}
	return last, nil
}

// StaffName — имя сотрудника центра.
func (r *Repository) StaffName(ctx context.Context, centerID, staffID int64) (string, error) {
	var name string
	if err := r.db.WithContext(ctx).Table("staff").Select("name").Where("id = ? AND center_id = ?", staffID, centerID).Scan(&name).Error; err != nil {
		return "", fmt.Errorf("cashier: teacher name: %w", err)
	}
	return name, nil
}
