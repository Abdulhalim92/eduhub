// Package homework — домашние задания группы (LRN-TCH-050, BR-047): создание и проверка преподавателем,
// сдача учеником, просмотр родителем своих детей.
package homework

import "time"

// Режимы и статусы (BR-047, 85-states «Сдача домашнего задания»).
const (
	ModeOnline      = "online"       // сдача в Web-приложении до срока, оценка по шкале
	ModeTeacherMark = "teacher_mark" // сдача вживую, отметка «Сдал/Не сдал»

	StatusNotSubmitted = "not_submitted" // строки сдачи нет
	StatusSubmitted    = "submitted"
	StatusLate         = "late"
	StatusReviewed     = "reviewed" // онлайн-сдача проверена, выставлена оценка
	StatusMarked       = "marked"   // отметка преподавателя «Сдал/Не сдал»
)

// gradeMin — нижняя граница оценки; верхняя — шкала оценок центра (5 или 100, BR-057).
const gradeMin = 0

// Файлы онлайн-сдачи (BR-047): не больше maxSubmissionFiles загруженных учеником файлов центра.
const maxSubmissionFiles = 3

// Homework — строка homeworks.
type Homework struct {
	ID               int64      `gorm:"column:id;primaryKey"`
	CenterID         int64      `gorm:"column:center_id"`
	GroupID          int64      `gorm:"column:group_id"`
	LessonID         *int64     `gorm:"column:lesson_id"`
	Title            string     `gorm:"column:title"`
	Body             string     `gorm:"column:body"`
	Mode             string     `gorm:"column:mode"`
	Deadline         *time.Time `gorm:"column:deadline"`
	AcceptLate       bool       `gorm:"column:accept_late"` // принимать сдачу после срока (с пометкой), BR-047
	SourceCourseID   *int64     `gorm:"column:source_course_id"`
	SourceMaterialID *int64     `gorm:"column:source_material_id"`
	CreatedByStaffID *int64     `gorm:"column:created_by_staff_id"`
	CreatedAt        time.Time  `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы.
func (Homework) TableName() string { return "homeworks" }

// Submission — строка homework_submissions.
type Submission struct {
	ID         int64  `gorm:"column:id;primaryKey"`
	HomeworkID int64  `gorm:"column:homework_id"`
	StudentID  int64  `gorm:"column:student_id"`
	Status     string `gorm:"column:status"`
	Text       string `gorm:"column:text"`
	// FileIDs — файлы сдачи по порядку (homework_submission_files), заполняет репозиторий.
	FileIDs []int64 `gorm:"-"`
	// Files — те же файлы с именем, типом и размером (для показа), заполняет репозиторий.
	Files             []SubmissionFile `gorm:"-"`
	SubmittedAt       *time.Time       `gorm:"column:submitted_at"`
	Grade             *int             `gorm:"column:grade"`
	GradeScale        *int             `gorm:"column:grade_scale"` // шкала, по которой поставлена оценка (BR-057)
	Passed            *bool            `gorm:"column:passed"`
	Comment           string           `gorm:"column:comment"`
	ReviewedByStaffID *int64           `gorm:"column:reviewed_by_staff_id"`
	ReviewedAt        *time.Time       `gorm:"column:reviewed_at"`
}

// SubmissionFile — файл сдачи для показа.
type SubmissionFile struct {
	ID          int64
	Name        string
	ContentType string
	SizeBytes   int64
}

// Группы списка ДЗ ученика (BR-047): «сделать» — сдачи нет, «на проверке» — сдано, «проверено» — есть оценка или отметка.
const (
	ShowAll    = "all"
	ShowTodo   = "todo"
	ShowReview = "review"
	ShowDone   = "done"
)

// TableName задаёт имя таблицы.
func (Submission) TableName() string { return "homework_submissions" }

// studentRow — ученик группы для очереди проверки.
type studentRow struct {
	ID   int64  `gorm:"column:id"`
	Name string `gorm:"column:name"`
}
