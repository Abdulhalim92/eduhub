package journal

import (
	"context"
	"errors"
	"fmt"
	"time"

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

// TeacherTestItem — тест группы в списке преподавателя со сводкой сдач.
type TeacherTestItem struct {
	TestDTO
	Submitted int  `json:"submitted"` // сколько учеников сдали
	AvgPct    *int `json:"avgPct"`    // средний процент по сдавшим; null — сдач нет
}

// TestResultDTO — результат ученика по тесту; ScorePct и SubmittedAt — null, если не сдавал.
type TestResultDTO struct {
	StudentID   int64      `json:"studentId"`
	StudentName string     `json:"studentName"`
	ScorePct    *int       `json:"scorePct"` // лучший результат (BR-048)
	SubmittedAt *time.Time `json:"submittedAt"`
	Attempts    int        `json:"attempts"` // начатые попытки
	Passed      *bool      `json:"passed"`   // null — без проходного балла или без сдачи
}

// TeacherGroupTests — тесты своей группы, новые первыми, со сводкой сдач (LRN-TCH-030).
func (s *Service) TeacherGroupTests(ctx context.Context, centerID, staffID, groupID int64) ([]TeacherTestItem, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return nil, err
	}
	var tests []Test
	if err := s.db.WithContext(ctx).Where("center_id = ? AND group_id = ?", centerID, groupID).
		Order("created_at DESC, id DESC").Find(&tests).Error; err != nil {
		return nil, fmt.Errorf("journal: group tests: %w", err)
	}
	type agg struct {
		TestID int64    `gorm:"column:test_id"`
		N      int      `gorm:"column:n"`
		Avg    *float64 `gorm:"column:avg"`
	}
	var aggs []agg
	if len(tests) > 0 {
		ids := make([]int64, 0, len(tests))
		for _, t := range tests {
			ids = append(ids, t.ID)
		}
		if err := s.db.WithContext(ctx).Table("test_submissions").Select("test_id, count(*) AS n, avg(score_pct) AS avg").
			Where("test_id IN ?", ids).Group("test_id").Scan(&aggs).Error; err != nil {
			return nil, fmt.Errorf("journal: test aggregates: %w", err)
		}
	}
	byTest := map[int64]agg{}
	for _, a := range aggs {
		byTest[a.TestID] = a
	}
	out := make([]TeacherTestItem, 0, len(tests))
	for _, t := range tests {
		item := TeacherTestItem{TestDTO: testToDTO(t)}
		if a, ok := byTest[t.ID]; ok {
			item.Submitted = a.N
			if a.Avg != nil {
				v := int(*a.Avg + 0.5)
				item.AvgPct = &v
			}
		}
		out = append(out, item)
	}
	return out, nil
}

// TeacherTestResults — результаты учеников группы теста; несдавшие — с null.
func (s *Service) TeacherTestResults(ctx context.Context, centerID, staffID, testID int64) ([]TestResultDTO, error) {
	t, err := s.TeacherGetTest(ctx, centerID, staffID, testID)
	if err != nil {
		return nil, err
	}
	out := []TestResultDTO{}
	if t.GroupID == nil {
		return out, nil
	}
	err = s.db.WithContext(ctx).Table("students st").
		Select(`st.id AS student_id, st.name AS student_name, ts.score_pct, ts.graded_at AS submitted_at,
			GREATEST((SELECT count(*) FROM test_attempts ta WHERE ta.test_id = ? AND ta.student_id = st.id),
				CASE WHEN ts.test_id IS NULL THEN 0 ELSE 1 END) AS attempts`, testID).
		Joins("LEFT JOIN test_submissions ts ON ts.student_id = st.id AND ts.test_id = ?", testID).
		Where("st.center_id = ? AND st.group_id = ?", centerID, *t.GroupID).Order("st.name, st.id").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("journal: test results: %w", err)
	}
	for i := range out {
		out[i].Passed = passedOf(t.PassPct, out[i].ScorePct)
	}
	return out, nil
}
