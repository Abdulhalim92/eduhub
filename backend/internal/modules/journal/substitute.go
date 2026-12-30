package journal

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Substitute назначает на занятие другого преподавателя (CTR-SCH-020). Занятие должно быть запланировано;
// заменяющий — активный преподаватель центра, свободный в это время; ставка за занятие при «Проведён»
// начислится ему (хук зарплаты по lesson.TeacherID), основной исключается. Пишется session.substituted.
func (s *Service) Substitute(ctx context.Context, actor audit.Actor, centerID, lessonID, teacherID int64) (LessonDTO, error) {
	var out LessonDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "менять преподавателя занятия"); err != nil {
			return err
		}
		l, err := s.repo.FindLesson(ctx, tx, centerID, access.BranchFilter(ctx), lessonID)
		if err != nil {
			return err
		}
		if l.Status != LessonPlanned {
			return apierr.Conflict("Замена возможна только для запланированного занятия")
		}
		if l.TeacherID != nil && *l.TeacherID == teacherID {
			return apierr.Field("Этот преподаватель уже ведёт занятие", "teacherId", "Выберите другого")
		}
		if ok, err := s.repo.TeacherExists(ctx, tx, centerID, teacherID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Выберите преподавателя центра", "teacherId", "Неизвестный преподаватель")
		}
		// Занятость: у заменяющего нет пересекающегося по времени занятия в этот день.
		busy, err := s.repo.TeacherLessonsOnDate(ctx, tx, centerID, teacherID, l.Date)
		if err != nil {
			return err
		}
		aStart := toMinutes(l.StartTime)
		aEnd := aStart + l.DurationMin
		for i := range busy {
			if busy[i].ID == l.ID {
				continue
			}
			bStart := toMinutes(busy[i].StartTime)
			bEnd := bStart + busy[i].DurationMin
			if aStart < bEnd && bStart < aEnd {
				return apierr.Conflict("Преподаватель занят в это время")
			}
		}
		was := l.TeacherID
		l.TeacherID = &teacherID
		if err := s.repo.SaveLesson(ctx, tx, l); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "session.substituted", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			Before: map[string]any{"teacher": was}, After: map[string]any{"lesson": l.ID, "teacher": teacherID, "date": l.Date.Format(dateLayout)},
			Reason: "Замена преподавателя на занятии",
		}); err != nil {
			return err
		}
		out = lessonToDTO(*l, s.now())
		return nil
	})
	return out, err
}

// toMinutes разбирает время ЧЧ:ММ в минуты от полуночи (0 при ошибке).
func toMinutes(hhmm string) int {
	var h, m int
	if _, err := fmt.Sscanf(hhmm, "%d:%d", &h, &m); err != nil {
		return 0
	}
	return h*60 + m
}
