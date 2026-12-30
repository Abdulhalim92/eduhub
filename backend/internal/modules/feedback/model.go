// Package feedback — оценки проведённого занятия, курса группы и центра (LRN-PRN-040, BR-051): один раз на
// объект от каждого родителя (за ребёнка) и ученика со своим входом; оценка 1–3 — тревога директору.
package feedback

import "time"

// Объекты оценки.
const (
	ObjectLesson = "lesson"
	ObjectCourse = "course"
	ObjectCenter = "center"

	lowThreshold = 3 // оценка 1–3 — тревожное уведомление директору (CTR-ANL-010)
)

// lessonRow — занятие для проверки и названия в уведомлении.
type lessonRow struct {
	Status string    `gorm:"column:status"`
	Date   time.Time `gorm:"column:date"`
	Group  string    `gorm:"column:group_name"`
}

// newRating — оценка для записи.
type newRating struct {
	CenterID   int64
	AccountID  int64
	AuthorRole string
	StudentID  int64
	ObjectKind string
	ObjectID   int64
	Stars      int
	Comment    string
}

// ratingRow — оценка автора.
type ratingRow struct {
	ID         int64     `gorm:"column:id"`
	StudentID  int64     `gorm:"column:student_id"`
	ObjectKind string    `gorm:"column:object_kind"`
	ObjectID   int64     `gorm:"column:object_id"`
	Stars      int       `gorm:"column:stars"`
	Comment    string    `gorm:"column:comment"`
	CreatedAt  time.Time `gorm:"column:created_at"`
}

// centerRatingRow — оценка центра с названием объекта и именем ученика.
type centerRatingRow struct {
	ID          int64     `gorm:"column:id"`
	ObjectKind  string    `gorm:"column:object_kind"`
	ObjectID    int64     `gorm:"column:object_id"`
	ObjectTitle string    `gorm:"column:object_title"`
	Stars       int       `gorm:"column:stars"`
	Comment     string    `gorm:"column:comment"`
	AuthorRole  string    `gorm:"column:author_role"`
	StudentID   int64     `gorm:"column:student_id"`
	StudentName string    `gorm:"column:student_name"`
	CreatedAt   time.Time `gorm:"column:created_at"`
}

// avgRow — среднее и число оценок; Avg — nil, если оценок нет.
type avgRow struct {
	Avg   *float64 `gorm:"column:avg"`
	Count int64    `gorm:"column:count"`
}

// courseAvgRow — средняя по курсу.
type courseAvgRow struct {
	CourseID int64    `gorm:"column:course_id"`
	Title    string   `gorm:"column:title"`
	Avg      *float64 `gorm:"column:avg"`
	Count    int64    `gorm:"column:count"`
}
