// Package schedule — аудитории филиалов и исключения расписания центра (CTR-SCH-010, BR-024): каникулы и
// праздники списком дат, перенос занятия группы, замена преподавателя группы на период. Слоты занятий с учётом
// исключений строит journal; здесь — справочник аудиторий, проверки и запись исключений.
package schedule

import (
	"regexp"
	"time"
)

// Виды исключений.
const (
	KindHoliday    = "holiday"
	KindMove       = "move"
	KindSubstitute = "substitute"
)

const (
	dateLayout = "2006-01-02"
	maxPeriod  = 366 // дней в одном исключении
)

var timeRe = regexp.MustCompile(`^([01]\d|2[0-3]):[0-5]\d$`)

// roomSelect — аудитория с филиалом и числом активных групп.
const roomSelect = `SELECT r.id, r.branch_id, b.name AS branch_name, r.name, r.capacity, r.status,
	(SELECT count(*) FROM groups g WHERE g.room_id = r.id AND g.status = 'active') AS groups
	FROM rooms r JOIN branches b ON b.id = r.branch_id`

// roomRow — аудитория с названием филиала и числом активных групп.
type roomRow struct {
	ID         int64  `gorm:"column:id"`
	BranchID   int64  `gorm:"column:branch_id"`
	BranchName string `gorm:"column:branch_name"`
	Name       string `gorm:"column:name"`
	Capacity   int    `gorm:"column:capacity"`
	Status     string `gorm:"column:status"`
	Groups     int    `gorm:"column:groups"`
}

// newException — исключение для записи.
type newException struct {
	CenterID     int64
	Kind         string
	BranchID     *int64
	GroupID      *int64
	Date         time.Time
	DateTo       time.Time
	NewDate      *string
	NewStartTime *string
	SubstituteID *int64
	Reason       string
	CreatedBy    string
}

// exceptionRow — исключение с названиями филиала, группы и преподавателя замены.
type exceptionRow struct {
	ID                  int64      `gorm:"column:id"`
	Kind                string     `gorm:"column:kind"`
	BranchID            *int64     `gorm:"column:branch_id"`
	BranchName          string     `gorm:"column:branch_name"`
	GroupID             *int64     `gorm:"column:group_id"`
	GroupName           string     `gorm:"column:group_name"`
	GroupBranchID       *int64     `gorm:"column:group_branch_id"`
	Date                time.Time  `gorm:"column:date"`
	DateTo              time.Time  `gorm:"column:date_to"`
	NewDate             *time.Time `gorm:"column:new_date"`
	NewStartTime        *string    `gorm:"column:new_start_time"`
	SubstituteTeacherID *int64     `gorm:"column:substitute_teacher_id"`
	SubstituteTeacher   string     `gorm:"column:substitute_teacher"`
	Reason              string     `gorm:"column:reason"`
	CreatedBy           string     `gorm:"column:created_by"`
	CreatedAt           time.Time  `gorm:"column:created_at"`
}

// exceptionSelect — исключение с названиями филиала, группы и преподавателя замены.
const exceptionSelect = `SELECT e.id, e.kind, e.branch_id, COALESCE(b.name, '') AS branch_name, e.group_id, COALESCE(g.name, '') AS group_name,
	g.branch_id AS group_branch_id, e.date, e.date_to, e.new_date, e.new_start_time, e.substitute_teacher_id,
	COALESCE(st.name, '') AS substitute_teacher, e.reason, e.created_by, e.created_at
	FROM schedule_exceptions e LEFT JOIN branches b ON b.id = e.branch_id LEFT JOIN groups g ON g.id = e.group_id
	LEFT JOIN staff st ON st.id = e.substitute_teacher_id`
