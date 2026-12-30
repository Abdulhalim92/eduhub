package nps

import (
	"context"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"gorm.io/gorm"
)

// Repository читает и пишет оценки качества. Собственные запросы к students/student_guardians,
// чтобы не импортировать модули ученика/родителя (без циклов зависимостей).
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий NPS.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// StudentRow — минимальный срез ученика для проверки доступа.
type StudentRow struct {
	ID        int64  `gorm:"column:id"`
	Status    string `gorm:"column:status"`
	AccountID *int64 `gorm:"column:account_id"`
}

// Student возвращает ученика центра (ok=false — нет такого в этом центре).
func (r *Repository) Student(ctx context.Context, studentID, tenantID int64) (*StudentRow, bool, error) {
	var s StudentRow
	res := r.db.WithContext(ctx).Table("students").Select("id, status, account_id").
		Where("id = ? AND center_id = ?", studentID, tenantID).Scan(&s)
	if res.Error != nil {
		return nil, false, fmt.Errorf("nps: student: %w", res.Error)
	}
	return &s, res.RowsAffected > 0, nil
}

// GuardianTenant возвращает центр активной связи опеки аккаунта с ребёнком (ok=false — связи нет).
func (r *Repository) GuardianTenant(ctx context.Context, accountID, studentID int64) (int64, bool, error) {
	var tenantID int64
	res := r.db.WithContext(ctx).Table("student_guardians").Select("tenant_id").
		Where("account_id = ? AND student_id = ? AND status = ?", accountID, studentID, "active").
		Limit(1).Scan(&tenantID)
	if res.Error != nil {
		return 0, false, fmt.Errorf("nps: guardian: %w", res.Error)
	}
	return tenantID, res.RowsAffected > 0, nil
}

// MonthlyExists сообщает, есть ли уже ежемесячная оценка ученика за период (пред-проверка дубля).
func (r *Repository) MonthlyExists(ctx context.Context, tenantID, studentID int64, period time.Time) (bool, error) {
	var n int64
	err := r.db.WithContext(ctx).Table("nps_responses").
		Where("tenant_id = ? AND student_id = ? AND kind = ? AND period = ?", tenantID, studentID, KindMonthly, period).
		Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("nps: monthly exists: %w", err)
	}
	return n > 0, nil
}

// Insert сохраняет оценку. Уникальный индекс monthly остаётся страховкой от гонок.
func (r *Repository) Insert(ctx context.Context, resp *Response) error {
	if err := r.db.WithContext(ctx).Create(resp).Error; err != nil {
		return fmt.Errorf("nps: insert: %w", err)
	}
	return nil
}

// ResponseRow — оценка со именем ученика (для списка директора).
type ResponseRow struct {
	ID        int64      `gorm:"column:id"`
	StudentID int64      `gorm:"column:student_id"`
	Student   string     `gorm:"column:student"`
	Kind      string     `gorm:"column:kind"`
	Period    *time.Time `gorm:"column:period"`
	Stars     int        `gorm:"column:stars"`
	Comment   string     `gorm:"column:comment"`
	Alert     bool       `gorm:"column:alert"`
	CreatedAt time.Time  `gorm:"column:created_at"`
}

func (r *Repository) listQuery(ctx context.Context, centerID int64, branchID *int64, kind string, period *time.Time, alertOnly bool) *gorm.DB {
	q := r.db.WithContext(ctx).Table("nps_responses AS n").Where("n.tenant_id = ?", centerID)
	if branchID != nil { // отзыв виден через ученика филиала (BR-038)
		q = q.Where("n.student_id IN (?)", access.StudentsIn(r.db.WithContext(ctx).Table("students").Select("id"), branchID, ""))
	}
	if kind != "" {
		q = q.Where("n.kind = ?", kind)
	}
	if period != nil {
		q = q.Where("n.period = ?", *period)
	}
	if alertOnly {
		q = q.Where("n.alert")
	}
	return q
}

// List возвращает страницу оценок центра (новые сверху) и общее число по фильтрам.
func (r *Repository) List(ctx context.Context, centerID int64, branchID *int64, kind string, period *time.Time, alertOnly bool, limit, offset int) ([]ResponseRow, int64, error) {
	var total int64
	if err := r.listQuery(ctx, centerID, branchID, kind, period, alertOnly).Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("nps: list count: %w", err)
	}
	var out []ResponseRow
	err := r.listQuery(ctx, centerID, branchID, kind, period, alertOnly).
		Select(`n.id, n.student_id, COALESCE(st.name, '') AS student,
			n.kind, n.period, n.stars, n.comment, n.alert, n.created_at`).
		Joins("LEFT JOIN students st ON st.id = n.student_id").
		Order("n.created_at DESC, n.id DESC").Limit(limit).Offset(offset).Scan(&out).Error
	if err != nil {
		return nil, 0, fmt.Errorf("nps: list: %w", err)
	}
	return out, total, nil
}

// StarCount — число оценок с данным количеством звёзд (для сводки).
type StarCount struct {
	Stars int   `gorm:"column:stars"`
	N     int64 `gorm:"column:n"`
}

// StarCounts группирует оценки центра по числу звёзд (фильтры kind/period, без alertOnly).
func (r *Repository) StarCounts(ctx context.Context, centerID int64, branchID *int64, kind string, period *time.Time) ([]StarCount, error) {
	var out []StarCount
	err := r.listQuery(ctx, centerID, branchID, kind, period, false).
		Select("n.stars AS stars, COUNT(*) AS n").Group("n.stars").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("nps: star counts: %w", err)
	}
	return out, nil
}
