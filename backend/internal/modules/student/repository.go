// Package student — кабинет ученика (LRN-PRN-030, role=student): расписание, материалы, тесты (без
// правильных ответов), баллы и достижения, остаток оплаченных уроков и электронные чеки. Ученик видит
// только себя (studentId/tenantId из токена). Расписание и оценивание тестов переиспользуются из journal.
package student

import (
	"context"
	"encoding/json"
	"fmt"
	"github.com/line/eduhub-backend/internal/modules/branches"
	"time"

	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// Repository — чтение данных ученика из существующих таблиц (сырой SQL, без мутаций денег/баллов).
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий кабинета ученика.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// StudentContext — срез ученика для кабинета.
type StudentContext struct {
	Name    string `gorm:"column:name"`
	Status  string `gorm:"column:status"`
	GroupID *int64 `gorm:"column:group_id"`
	Coin    int    `gorm:"column:coin"`
}

// Student возвращает ученика центра (ok=false — нет).
func (r *Repository) Student(ctx context.Context, studentID, tenantID int64) (*StudentContext, bool, error) {
	var s StudentContext
	res := r.db.WithContext(ctx).Table("students").Select("name, status, group_id, coin").
		Where("id = ? AND center_id = ?", studentID, tenantID).Scan(&s)
	if res.Error != nil {
		return nil, false, fmt.Errorf("student: context: %w", res.Error)
	}
	return &s, res.RowsAffected > 0, nil
}

// GroupInfo — сводка группы ученика.
type GroupInfo struct {
	ID          int64  `gorm:"column:id"`
	Name        string `gorm:"column:name"`
	Course      string `gorm:"column:course"`
	CourseID    *int64 `gorm:"column:course_id"` // прикреплённый курс группы (BR-042)
	CourseTitle string `gorm:"column:course_title"`
	Branch      string `gorm:"column:branch"`
	Days        string `gorm:"column:days"`
	StartTime   string `gorm:"column:start_time"`
	DurationMin int    `gorm:"column:duration_min"`
	Teacher     string `gorm:"column:teacher"`
}

// Group возвращает сводку группы (ok=false — нет).
func (r *Repository) Group(ctx context.Context, groupID int64) (*GroupInfo, bool, error) {
	var g GroupInfo
	res := r.db.WithContext(ctx).Table("groups AS g").
		Select("g.id, g.name, g.course, g.course_id, COALESCE(c.title, '') AS course_title, "+branches.NameSQL("g")+" AS branch, g.days, g.start_time, g.duration_min, COALESCE(st.name, '') AS teacher").
		Joins("LEFT JOIN staff st ON st.id = g.teacher_id").
		Joins("LEFT JOIN courses c ON c.id = g.course_id").
		Where("g.id = ?", groupID).Scan(&g)
	if res.Error != nil {
		return nil, false, fmt.Errorf("student: group: %w", res.Error)
	}
	return &g, res.RowsAffected > 0, nil
}

// CourseIDByTitle — курс центра (или платформы) по названию курса группы, когда курс не прикреплён; 0 — нет.
func (r *Repository) CourseIDByTitle(ctx context.Context, tenantID int64, courseTitle string) (int64, error) {
	var ids []int64
	err := r.db.WithContext(ctx).Table("courses").Select("id").
		Where("lower(title) = lower(?) AND owner_staff_id IS NULL AND (owner_center_id = ? OR owner_center_id IS NULL)", courseTitle, tenantID).
		Order("owner_center_id NULLS LAST").Limit(1).Pluck("id", &ids).Error
	if err != nil {
		return 0, fmt.Errorf("student: course by title: %w", err)
	}
	if len(ids) == 0 {
		return 0, nil
	}
	return ids[0], nil
}

// CourseAccessible — прикреплённый курс группы доступен центру ученика: курс центра (свой, переданный
// или личный курс преподавателя центра) либо платформенный курс с активным доступом центра.
func (r *Repository) CourseAccessible(ctx context.Context, tenantID, courseID int64) (bool, error) {
	var n int64
	err := r.db.WithContext(ctx).Table("courses").
		Where("id = ? AND (owner_center_id = ? OR (owner_center_id IS NULL AND id IN (SELECT course_id FROM course_access WHERE center_id = ? AND status = 'active')))",
			courseID, tenantID, tenantID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("student: course accessible: %w", err)
	}
	return n > 0, nil
}

// TestRow — тест в списке ученика со счётчиком вопросов и результатом ученика (если сдавал).
type TestRow struct {
	ID           int64      `gorm:"column:id"`
	Title        string     `gorm:"column:title"`
	Questions    int        `gorm:"column:questions"`
	ScorePct     *int       `gorm:"column:score_pct"`
	SubmittedAt  *time.Time `gorm:"column:submitted_at"`
	AttemptsUsed int        `gorm:"column:attempts_used"`
	MaxAttempts  int        `gorm:"column:max_attempts"`
	PassPct      *int       `gorm:"column:pass_pct"`
	Deadline     *time.Time `gorm:"column:deadline"`
}

// Tests возвращает тесты группы и центра с результатом ученика.
func (r *Repository) Tests(ctx context.Context, tenantID, studentID int64, groupID *int64) ([]TestRow, error) {
	q := r.db.WithContext(ctx).Table("tests AS t").
		Select(`t.id, t.title, COALESCE(t.draw_count, jsonb_array_length(t.questions)) AS questions,
			sub.score_pct, sub.graded_at AS submitted_at, t.max_attempts, t.pass_pct, t.deadline,
			GREATEST((SELECT count(*) FROM test_attempts ta WHERE ta.test_id = t.id AND ta.student_id = ?),
				CASE WHEN sub.test_id IS NULL THEN 0 ELSE 1 END) AS attempts_used`, studentID).
		Joins("LEFT JOIN test_submissions sub ON sub.test_id = t.id AND sub.student_id = ?", studentID).
		// тест с датой открытия в будущем ученику не виден (BR-048)
		Where("t.center_id = ? AND (t.opens_at IS NULL OR t.opens_at <= (now() AT TIME ZONE 'Asia/Dushanbe')::date)", tenantID)
	if groupID != nil {
		q = q.Where("t.group_id = ? OR t.group_id IS NULL", *groupID)
	} else {
		q = q.Where("t.group_id IS NULL")
	}
	var out []TestRow
	if err := q.Order("t.id").Scan(&out).Error; err != nil {
		return nil, fmt.Errorf("student: tests: %w", err)
	}
	return out, nil
}

// TestDetailRow — тест с вопросами (сырой jsonb) и результатом ученика.
type TestDetailRow struct {
	ID          int64           `gorm:"column:id"`
	Title       string          `gorm:"column:title"`
	Questions   json.RawMessage `gorm:"column:questions"`
	ScorePct    *int            `gorm:"column:score_pct"`
	SubmittedAt *time.Time      `gorm:"column:submitted_at"`
	DrawCount   *int            `gorm:"column:draw_count"`
	MaxAttempts int             `gorm:"column:max_attempts"`
	PassPct     *int            `gorm:"column:pass_pct"`
	Deadline    *time.Time      `gorm:"column:deadline"`
}

// TestDetail возвращает тест ученика (ok=false — нет/не его группа).
func (r *Repository) TestDetail(ctx context.Context, tenantID, studentID, testID int64, groupID *int64) (*TestDetailRow, bool, error) {
	q := r.db.WithContext(ctx).Table("tests AS t").
		Select(`t.id, t.title, t.questions, sub.score_pct, sub.graded_at AS submitted_at, t.draw_count, t.max_attempts, t.pass_pct, t.deadline`).
		Joins("LEFT JOIN test_submissions sub ON sub.test_id = t.id AND sub.student_id = ?", studentID).
		Where("t.id = ? AND t.center_id = ? AND (t.opens_at IS NULL OR t.opens_at <= (now() AT TIME ZONE 'Asia/Dushanbe')::date)", testID, tenantID)
	if groupID != nil {
		q = q.Where("t.group_id = ? OR t.group_id IS NULL", *groupID)
	} else {
		q = q.Where("t.group_id IS NULL")
	}
	var row TestDetailRow
	res := q.Scan(&row)
	if res.Error != nil {
		return nil, false, fmt.Errorf("student: test detail: %w", res.Error)
	}
	return &row, res.RowsAffected > 0, nil
}

// Achievement — запись истории баллов: начисление (+), оплата баллами (−) или сгорание лота (−).
type Achievement struct {
	Kind   string    `gorm:"column:kind"`
	Amount int       `gorm:"column:amount"`
	Reason string    `gorm:"column:reason"`
	At     time.Time `gorm:"column:at"`
}

// Achievements возвращает единую историю баллов ученика: начисления (point_grants), оплаты баллами
// (payments.method='points', количество — discount_coin) и сгоревшие лоты (point_lots.burned).
// Порядок полный: время DESC, затем id DESC, затем вид.
func (r *Repository) Achievements(ctx context.Context, studentID int64) ([]Achievement, error) {
	var out []Achievement
	err := r.db.WithContext(ctx).Raw(`
		SELECT kind, amount, reason, at FROM (
			SELECT 'grant' AS kind, amount, reason, at, id FROM point_grants WHERE student_id = ?
			UNION ALL
			SELECT 'spend', -discount_coin, purpose, created_at, id FROM payments
				WHERE student_id = ? AND method = 'points' AND status = 'paid'
			UNION ALL
			SELECT 'burn', -burned, 'Сгорание баллов', COALESCE(expires_at, created_at), id FROM point_lots
				WHERE student_id = ? AND burned > 0
		) h ORDER BY at DESC, id DESC, kind`, studentID, studentID, studentID).Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("student: achievements: %w", err)
	}
	return out, nil
}

// LessonsPaid возвращает остаток оплаченных уроков по группе ученика.
func (r *Repository) LessonsPaid(ctx context.Context, studentID int64, groupID *int64) (int, error) {
	if groupID == nil {
		return 0, nil
	}
	var paid int
	err := r.db.WithContext(ctx).Table("lesson_balances").Select("COALESCE(paid,0)").
		Where("student_id = ? AND group_id = ?", studentID, *groupID).Scan(&paid).Error
	if err != nil {
		return 0, fmt.Errorf("student: lessons paid: %w", err)
	}
	return paid, nil
}

// ReceiptRow — электронный чек ученика.
type ReceiptRow struct {
	ID            int64        `gorm:"column:id"`
	ReceiptNo     string       `gorm:"column:receipt_no"`
	Purpose       string       `gorm:"column:purpose"`
	AmountDiram   money.Somoni `gorm:"column:amount_somoni"`
	DiscountDiram money.Somoni `gorm:"column:discount_somoni"`
	FinalDiram    money.Somoni `gorm:"column:final_somoni"`
	Method        string       `gorm:"column:method"`
	Lessons       int          `gorm:"column:lessons"`
	Status        string       `gorm:"column:status"`
	CreatedAt     time.Time    `gorm:"column:created_at"`
	RefundedAt    *time.Time   `gorm:"column:refunded_at"`
}

// Receipts возвращает чеки ученика (новые сверху).
func (r *Repository) Receipts(ctx context.Context, studentID int64) ([]ReceiptRow, error) {
	var out []ReceiptRow
	err := r.db.WithContext(ctx).Table("payments").
		Select("id, receipt_no, purpose, amount_somoni, discount_somoni, final_somoni, method, lessons, status, created_at, refunded_at").
		Where("student_id = ?", studentID).Order("id DESC").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("student: receipts: %w", err)
	}
	return out, nil
}

// AttendanceStatuses возвращает статусы отметок ученика по занятиям (lessonID → статус).
func (r *Repository) AttendanceStatuses(ctx context.Context, studentID int64, lessonIDs []int64) (map[int64]string, error) {
	out := map[int64]string{}
	if len(lessonIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		LessonID int64  `gorm:"column:lesson_id"`
		Status   string `gorm:"column:status"`
	}
	err := r.db.WithContext(ctx).Table("attendance").Select("lesson_id, status").
		Where("student_id = ? AND lesson_id IN ?", studentID, lessonIDs).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("student: attendance: %w", err)
	}
	for _, row := range rows {
		out[row.LessonID] = row.Status
	}
	return out, nil
}

// StartedLessonTopics — темы начатых занятий (started_at задан, тема не пустая), BR-059.
func (r *Repository) StartedLessonTopics(ctx context.Context, lessonIDs []int64) (map[int64]string, error) {
	out := map[int64]string{}
	if len(lessonIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		ID    int64  `gorm:"column:id"`
		Topic string `gorm:"column:topic"`
	}
	err := r.db.WithContext(ctx).Table("lessons").Select("id, topic").
		Where("id IN ? AND started_at IS NOT NULL AND topic <> ''", lessonIDs).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("student: lesson topics: %w", err)
	}
	for _, row := range rows {
		out[row.ID] = row.Topic
	}
	return out, nil
}
