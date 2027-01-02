package journal

import "time"

// Статусы занятия и посещаемости (LRN-TCH-020).
const (
	LessonPlanned   = "planned"
	LessonConducted = "conducted"

	AttPresent = "present"
	AttLate    = "late"
	AttAbsent  = "absent"
	AttExcused = "excused"
)

var attStatuses = map[string]bool{AttPresent: true, AttLate: true, AttAbsent: true, AttExcused: true}

// Lesson — конкретное занятие группы на дату.
type Lesson struct {
	ID          int64      `gorm:"column:id;primaryKey"`
	CenterID    int64      `gorm:"column:center_id"`
	GroupID     int64      `gorm:"column:group_id"`
	TeacherID   *int64     `gorm:"column:teacher_id"`
	Date        time.Time  `gorm:"column:date"`
	StartTime   string     `gorm:"column:start_time"`
	DurationMin int        `gorm:"column:duration_min"`
	Status      string     `gorm:"column:status"`
	AdHoc       bool       `gorm:"column:ad_hoc"`
	StartedAt   *time.Time `gorm:"column:started_at"`
	ConductedAt *time.Time `gorm:"column:conducted_at"`
	Topic       string     `gorm:"column:topic"` // тема занятия от преподавателя (LRN-TCH-010, BR-059), "" — не указана
	// CourseItemID — урок программы курса группы, из которого взята тема (id в courses.content); nil — свободный текст.
	CourseItemID *int64    `gorm:"column:course_item_id"`
	CreatedAt    time.Time `gorm:"column:created_at"`
	UpdatedAt    time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Lesson) TableName() string { return "lessons" }

// Attendance — отметка ученика на занятии.
type Attendance struct {
	ID        int64  `gorm:"column:id;primaryKey"`
	LessonID  int64  `gorm:"column:lesson_id"`
	StudentID int64  `gorm:"column:student_id"`
	Status    string `gorm:"column:status"`
	LateMin   int    `gorm:"column:late_min"`
	Grade     *int   `gorm:"column:grade"`
	// GradeScale — шкала, по которой поставлена оценка (5 или 100, BR-057); nil — оценки нет.
	GradeScale *int   `gorm:"column:grade_scale"`
	Tags       string `gorm:"column:tags"`
	// Comment — свой текст комментария к отметке, до 500 знаков (BR-063).
	Comment   string    `gorm:"column:comment"`
	CreatedAt time.Time `gorm:"column:created_at"`
	UpdatedAt time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Attendance) TableName() string { return "attendance" }

// GroupPointBudget — бюджет бонусных баллов на группу (LRN-TCH-040).
type GroupPointBudget struct {
	GroupID   int64     `gorm:"column:group_id;primaryKey"`
	Period    string    `gorm:"column:period"` // week | month
	Amount    int       `gorm:"column:amount"`
	CreatedAt time.Time `gorm:"column:created_at"`
	UpdatedAt time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (GroupPointBudget) TableName() string { return "group_point_budgets" }

// PointGrant — факт начисления бонусных баллов (для контроля бюджета).
type PointGrant struct {
	ID        int64     `gorm:"column:id;primaryKey"`
	CenterID  int64     `gorm:"column:center_id"`
	GroupID   int64     `gorm:"column:group_id"`
	StudentID int64     `gorm:"column:student_id"`
	LessonID  *int64    `gorm:"column:lesson_id"`
	Amount    int       `gorm:"column:amount"`
	Reason    string    `gorm:"column:reason"`
	At        time.Time `gorm:"column:at"`
}

// TableName задаёт имя таблицы для GORM.
func (PointGrant) TableName() string { return "point_grants" }

// Question — вопрос теста с автопроверкой (BR-048): single — один верный вариант (Correct), multi — несколько
// (CorrectMulti), short — короткий ответ с точным совпадением (Answers).
type Question struct {
	Type         string   `json:"type,omitempty"`
	Text         string   `json:"text"`
	Options      []string `json:"options,omitempty"`
	Correct      int      `json:"correct"`
	CorrectMulti []int    `json:"correctMulti,omitempty"`
	Answers      []string `json:"answers,omitempty"`
}

// Test — тест с автопроверкой (LRN-TCH-030).
type Test struct {
	ID        int64      `gorm:"column:id;primaryKey"`
	CenterID  int64      `gorm:"column:center_id"`
	GroupID   *int64     `gorm:"column:group_id"`
	LessonID  *int64     `gorm:"column:lesson_id"`
	Title     string     `gorm:"column:title"`
	Questions []Question `gorm:"column:questions;type:jsonb;serializer:json"`
	IsExam    bool       `gorm:"column:is_exam"`  // «Экзамен» — отдельно в достижениях (BR-052)
	Deadline  *time.Time `gorm:"column:deadline"` // срок сдачи; nil — без срока
	CreatedAt time.Time  `gorm:"column:created_at"`
	// Настройки выдачи (BR-048): дата открытия (Душанбе), попытки (0 — без ограничений), проходной балл.
	OpensAt     *time.Time `gorm:"column:opens_at"`
	MaxAttempts int        `gorm:"column:max_attempts"`
	PassPct     *int       `gorm:"column:pass_pct"`
	// DrawCount — случайные N вопросов на попытку (BR-066); nil — все вопросы.
	DrawCount *int `gorm:"column:draw_count"`
	// Источник — тест курса, из которого выдан тест (BR-066).
	SourceCourseID   *int64 `gorm:"column:source_course_id"`
	SourceMaterialID *int64 `gorm:"column:source_material_id"`
}

// TableName задаёт имя таблицы для GORM.
func (Test) TableName() string { return "tests" }

// TestAttempt — попытка ученика (BR-048): индексы вопросов теста в порядке показа; Submitted — nil, пока не сдана.
type TestAttempt struct {
	ID          int64      `gorm:"column:id;primaryKey"`
	TestID      int64      `gorm:"column:test_id"`
	StudentID   int64      `gorm:"column:student_id"`
	QuestionIdx []int      `gorm:"column:question_idx;type:jsonb;serializer:json"`
	Answers     []Answer   `gorm:"column:answers;type:jsonb;serializer:json"`
	ScorePct    *int       `gorm:"column:score_pct"`
	StartedAt   time.Time  `gorm:"column:started_at"`
	SubmittedAt *time.Time `gorm:"column:submitted_at"`
}

// TableName задаёт имя таблицы для GORM.
func (TestAttempt) TableName() string { return "test_attempts" }

// TestSubmission — лучший результат ученика по тесту (BR-048): одна строка на пару тест–ученик.
type TestSubmission struct {
	ID        int64     `gorm:"column:id;primaryKey"`
	TestID    int64     `gorm:"column:test_id"`
	StudentID int64     `gorm:"column:student_id"`
	Answers   []Answer  `gorm:"column:answers;type:jsonb;serializer:json"`
	ScorePct  int       `gorm:"column:score_pct"`
	GradedAt  time.Time `gorm:"column:graded_at"`
}

// TableName задаёт имя таблицы для GORM.
func (TestSubmission) TableName() string { return "test_submissions" }
