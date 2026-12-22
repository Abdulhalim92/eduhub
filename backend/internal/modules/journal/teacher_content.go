package journal

import (
	"context"
	"errors"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// TeacherPointBudget возвращает бюджет баллов своей группы (LRN-TCH-040).
func (s *Service) TeacherPointBudget(ctx context.Context, centerID, staffID, groupID int64) (BudgetDTO, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return BudgetDTO{}, err
	}
	return s.GetBudget(ctx, centerID, groupID)
}

// TeacherCreateTest создаёт тест с автопроверкой для своей группы и/или своего занятия (LRN-TCH-030).
// Принадлежность проверяется в той же транзакции, что и создание.
func (s *Service) TeacherCreateTest(ctx context.Context, centerID, staffID int64, req CreateTestRequest) (TestDTO, error) {
	if req.GroupID == nil && req.LessonID == nil {
		return TestDTO{}, apierr.Field("Укажите группу или занятие", "groupId", "Обязательно")
	}
	var out TestDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		if req.LessonID != nil {
			l, err := s.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, *req.LessonID, false)
			if err != nil {
				return err
			}
			if req.GroupID != nil && *req.GroupID != l.GroupID {
				return apierr.Field("Занятие не из этой группы", "lessonId", "Не совпадает с группой")
			}
			gid := l.GroupID
			req.GroupID = &gid
		} else if _, err := s.AuthorizeTeacherGroup(ctx, tx, centerID, staffID, *req.GroupID); err != nil {
			return err
		}
		t, err := s.createTestTx(ctx, tx, centerID, req)
		out = t
		return err
	})
	return out, err
}

// TeacherGetTest возвращает тест своей группы или своего занятия; иначе NOT_FOUND.
func (s *Service) TeacherGetTest(ctx context.Context, centerID, staffID, testID int64) (TestDTO, error) {
	t, err := s.repo.FindTest(ctx, s.db, centerID, testID)
	if err != nil {
		return TestDTO{}, err
	}
	if t.GroupID != nil {
		_, err = s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, *t.GroupID)
		if err == nil {
			return testToDTO(*t), nil
		}
		if !isNotFound(err) {
			return TestDTO{}, err
		}
	}
	if t.LessonID != nil {
		_, err = s.AuthorizeTeacherLesson(ctx, s.db, centerID, staffID, *t.LessonID, false)
		if err == nil {
			return testToDTO(*t), nil
		}
		if !isNotFound(err) {
			return TestDTO{}, err
		}
	}
	return TestDTO{}, apierr.NotFound("Тест не найден")
}

func isNotFound(err error) bool {
	var ae *apierr.Error
	return errors.As(err, &ae) && ae.Code == apierr.CodeNotFound
}
