package journal

import "time"

const dateLayout = "2006-01-02"

// LessonDTO — занятие для ответа.
type LessonDTO struct {
	ID          int64      `json:"id"`
	GroupID     int64      `json:"groupId"`
	TeacherID   *int64     `json:"teacherId"`
	Date        string     `json:"date"`
	StartTime   string     `json:"startTime"`
	DurationMin int        `json:"durationMin"`
	Status      string     `json:"status"`
	AdHoc       bool       `json:"adHoc"`
	StartedAt   *time.Time `json:"startedAt"`
	ConductedAt *time.Time `json:"conductedAt"`
	// ActualDurationMin — фактическая длительность (conductedAt − startedAt), null пока не проведено.
	ActualDurationMin *int `json:"actualDurationMin"`
	// Editable — принимает ли журнал занятия отметки сейчас (BR-046); EditableUntil — до какого момента,
	// только для завершённого занятия (иначе null).
	Editable      bool       `json:"editable"`
	EditableUntil *time.Time `json:"editableUntil"`
	// Topic — тема занятия (LRN-TCH-010, BR-059); "" — не указана.
	Topic string `json:"topic"`
	// CourseItemID — урок программы курса группы, из которого взята тема; null — свободный текст.
	CourseItemID *int64 `json:"courseItemId"`
}

func lessonToDTO(l Lesson, now time.Time) LessonDTO {
	var actual *int
	if l.StartedAt != nil && l.ConductedAt != nil {
		m := int(l.ConductedAt.Sub(*l.StartedAt).Minutes())
		if m < 0 {
			m = 0
		}
		actual = &m
	}
	editable, until := MarksWindow(l, now)
	return LessonDTO{Editable: editable, EditableUntil: until, StartedAt: l.StartedAt, ActualDurationMin: actual,
		ID: l.ID, GroupID: l.GroupID, TeacherID: l.TeacherID, Date: l.Date.Format(dateLayout),
		StartTime: l.StartTime, DurationMin: l.DurationMin, Status: l.Status, AdHoc: l.AdHoc, ConductedAt: l.ConductedAt,
		Topic: l.Topic, CourseItemID: l.CourseItemID,
	}
}

// LessonSlot — строка расписания журнала: запланированный слот или сохранённое занятие.
type LessonSlot struct {
	Date      string `json:"date"`
	Weekday   int    `json:"weekday"`
	StartTime string `json:"startTime"`
	Status    string `json:"status"`   // planned | conducted
	LessonID  *int64 `json:"lessonId"` // null — слот ещё не открыт
	AdHoc     bool   `json:"adHoc"`
	Stored    bool   `json:"stored"`
	// MovedFrom — исходный день перенесённого занятия (CTR-SCH-010), null — по расписанию.
	MovedFrom *string `json:"movedFrom"`
}

// AttendanceDTO — отметка ученика на занятии.
type AttendanceDTO struct {
	StudentID int64  `json:"studentId"`
	Name      string `json:"name"`
	Status    string `json:"status"`
	LateMin   int    `json:"lateMin"`
	Grade     *int   `json:"grade"`
	// GradeScale — шкала, по которой поставлена оценка (BR-057); null — оценки нет.
	GradeScale *int   `json:"gradeScale"`
	Tags       string `json:"tags"`
	// Comment — свой текст комментария к отметке (BR-063).
	Comment string `json:"comment"`
}

// LessonDetail — занятие с ростером и отметками.
type LessonDetail struct {
	Lesson   LessonDTO       `json:"lesson"`
	Students []AttendanceDTO `json:"students"`
	// GradeScale — текущая шкала оценок центра (5 или 100, BR-057): по ней ставятся новые оценки.
	GradeScale int `json:"gradeScale"`
}

// LessonsRangeResponse — ответ списка занятий группы в диапазоне дат.
type LessonsRangeResponse struct {
	GroupID int64        `json:"groupId"`
	From    string       `json:"from"`
	To      string       `json:"to"`
	Slots   []LessonSlot `json:"slots"`
}
