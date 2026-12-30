package journal

import (
	"context"
	"strings"
	"unicode/utf8"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// TopicMaxLen — предел длины темы занятия в символах (BR-059); совпадает с CHECK lessons.topic.
const TopicMaxLen = 200

// TopicRequest — тема занятия: свободный текст или урок программы курса группы (CourseItemID);
// при CourseItemID название берётся из программы, Topic игнорируется.
type TopicRequest struct {
	Topic        string `json:"topic"`
	CourseItemID *int64 `json:"courseItemId"`
}

// TeacherSetTopic задаёт тему своего занятия (LRN-TCH-010, BR-059). Тема — свободный текст или урок
// программы курса группы (название подставляется, связь хранится); пустой текст очищает тему. Ставится в том же окне, что и отметки (BR-046): с «Начать урок»
// и до часа после «Закончить урок». Чужое занятие — NOT_FOUND.
func (s *Service) TeacherSetTopic(ctx context.Context, centerID, staffID, lessonID int64, req TopicRequest) (LessonDTO, error) {
	topic := strings.TrimSpace(req.Topic)
	if utf8.RuneCountInString(topic) > TopicMaxLen {
		return LessonDTO{}, apierr.Field("Тема занятия слишком длинная", "topic", "Не больше 200 символов")
	}
	var out LessonDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "менять тему занятия"); err != nil {
			return err
		}
		lesson, err := s.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, lessonID, true)
		if err != nil {
			return err
		}
		now := s.now()
		if open, _ := MarksWindow(*lesson, now); !open {
			if lesson.StartedAt == nil {
				return apierr.Conflict("Сначала начните урок")
			}
			return apierr.Conflict("Журнал занятия закрыт")
		}
		lesson.Topic, lesson.CourseItemID = topic, nil
		if req.CourseItemID != nil {
			title, found, err := s.repo.CourseItemTitle(ctx, tx, lesson.GroupID, *req.CourseItemID)
			if err != nil {
				return err
			}
			if !found {
				return apierr.Field("Урок не найден в программе курса группы", "courseItemId", "Выберите урок из программы курса")
			}
			if utf8.RuneCountInString(title) > TopicMaxLen {
				title = string([]rune(title)[:TopicMaxLen])
			}
			lesson.Topic, lesson.CourseItemID = title, req.CourseItemID
		}
		if err := s.repo.SaveLesson(ctx, tx, lesson); err != nil {
			return err
		}
		out = lessonToDTO(*lesson, now)
		return nil
	})
	return out, err
}
