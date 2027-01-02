package journal

import (
	"context"
	"strings"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// AttendanceEntry — отметка одного ученика (LRN-TCH-020).
type AttendanceEntry struct {
	StudentID int64  `json:"studentId"`
	Status    string `json:"status"`
	LateMin   int    `json:"lateMin"`
	Grade     *int   `json:"grade"`
	Tags      string `json:"tags"`
	// Comment — свой текст комментария, до 500 знаков (BR-063).
	Comment string `json:"comment"`
}

// setAttendance — общая реализация; teacherID != nil ограничивает занятие своими (проверка в той же транзакции).
func (s *Service) setAttendance(ctx context.Context, centerID, lessonID int64, teacherID *int64, entries []AttendanceEntry) (LessonDetail, error) {
	var (
		lesson *Lesson
		events []commentEvent
	)
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "отмечать посещаемость"); err != nil {
			return err
		}
		if teacherID != nil {
			lesson, err = s.AuthorizeTeacherLesson(ctx, tx, centerID, *teacherID, lessonID, true)
		} else {
			lesson, err = s.repo.FindLesson(ctx, tx, centerID, access.BranchFilter(ctx), lessonID)
		}
		if err != nil {
			return err
		}
		if open, _ := MarksWindow(*lesson, s.now()); !open {
			if lesson.StartedAt == nil {
				return apierr.Conflict("Сначала начните урок")
			}
			return apierr.Conflict("Журнал занятия закрыт")
		}
		for _, e := range entries {
			if !attStatuses[e.Status] {
				return apierr.Field("Неизвестный статус посещаемости", "status", "present | late | absent | excused")
			}
			if e.Status == AttLate && e.LateMin < 1 {
				return apierr.Field("Для статуса «Опоздал» укажите минуты", "lateMin", "От 1 минуты")
			}
			if err := checkGrade(e.Grade, center.GradeScale); err != nil {
				return err
			}
			comment := strings.TrimSpace(e.Comment)
			if err := validateComment(comment); err != nil {
				return err
			}
			ok, err := s.repo.StudentInGroup(ctx, tx, centerID, lesson.GroupID, e.StudentID)
			if err != nil {
				return err
			}
			if !ok {
				return apierr.Conflict("Ученик не из этой группы")
			}
			lateMin := 0
			if e.Status == AttLate {
				lateMin = e.LateMin
			}
			att := &Attendance{LessonID: lessonID, StudentID: e.StudentID, Status: e.Status, LateMin: lateMin, Grade: e.Grade, Tags: strings.TrimSpace(e.Tags), Comment: comment}
			if e.Grade != nil {
				scale := center.GradeScale
				att.GradeScale = &scale
			}
			prev, err := s.repo.FindAttendance(ctx, tx, lessonID, e.StudentID)
			if err != nil {
				return err
			}
			if err := s.repo.UpsertAttendance(ctx, tx, att); err != nil {
				return err
			}
			if ev, ok := newCommentEvent(prev, *att); ok {
				events = append(events, ev)
			}
		}
		return nil
	})
	if err != nil {
		return LessonDetail{}, err
	}
	s.sendCommentEvents(ctx, centerID, *lesson, events)
	return s.GetLesson(ctx, centerID, lessonID)
}
