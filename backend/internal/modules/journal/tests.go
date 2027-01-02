package journal

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// TestDTO — тест для ответа.
type TestDTO struct {
	ID        int64      `json:"id"`
	GroupID   *int64     `json:"groupId"`
	LessonID  *int64     `json:"lessonId"`
	Title     string     `json:"title"`
	IsExam    bool       `json:"isExam"`
	Deadline  *time.Time `json:"deadline"`
	Questions []Question `json:"questions"`
	// Настройки выдачи (BR-048) и источник из курса (BR-066).
	OpensAt          *string `json:"opensAt"`
	MaxAttempts      int     `json:"maxAttempts"`
	PassPct          *int    `json:"passPct"`
	DrawCount        *int    `json:"drawCount"`
	SourceCourseID   *int64  `json:"sourceCourseId"`
	SourceMaterialID *int64  `json:"sourceMaterialId"`
}

func testToDTO(t Test) TestDTO {
	var opens *string
	if t.OpensAt != nil {
		d := t.OpensAt.Format(dateLayout)
		opens = &d
	}
	return TestDTO{ID: t.ID, GroupID: t.GroupID, LessonID: t.LessonID, Title: t.Title, IsExam: t.IsExam, Deadline: t.Deadline, Questions: t.Questions,
		OpensAt: opens, MaxAttempts: t.MaxAttempts, PassPct: t.PassPct, DrawCount: t.DrawCount, SourceCourseID: t.SourceCourseID, SourceMaterialID: t.SourceMaterialID}
}

// CreateTestRequest — тело создания теста (LRN-TCH-030); настройки выдачи необязательны (BR-048).
type CreateTestRequest struct {
	GroupID   *int64     `json:"groupId"`
	LessonID  *int64     `json:"lessonId"`
	Title     string     `json:"title"`
	IsExam    bool       `json:"isExam"`
	Deadline  *time.Time `json:"deadline"`
	Questions []Question `json:"questions"`
	TestSettings
	DrawCount *int `json:"drawCount"`
	// источник — только при выдаче теста курса (BR-066), из запроса не читается
	sourceCourseID, sourceMaterialID *int64
}

// CreateTest создаёт тест с автопроверкой.
func (s *Service) CreateTest(ctx context.Context, centerID int64, req CreateTestRequest) (TestDTO, error) {
	var out TestDTO
	err := s.db.Transaction(func(tx *gorm.DB) (err error) {
		out, err = s.createTestTx(ctx, tx, centerID, req)
		return err
	})
	return out, err
}

func (s *Service) createTestTx(ctx context.Context, tx *gorm.DB, centerID int64, req CreateTestRequest) (TestDTO, error) {
	var out TestDTO
	err := func() error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "создавать тесты"); err != nil {
			return err
		}
		title := strings.TrimSpace(req.Title)
		if n := len([]rune(title)); n < 3 || n > 120 {
			return apierr.Field("Название — от 3 до 120 символов", "title", "3..120")
		}
		if len(req.Questions) < 1 {
			return apierr.Field("Добавьте хотя бы один вопрос", "questions", "Минимум один вопрос")
		}
		for i := range req.Questions {
			if err := validateQuestion(&req.Questions[i]); err != nil {
				return err
			}
		}
		if req.GroupID != nil {
			if _, err := s.repo.Group(ctx, tx, centerID, access.BranchFilter(ctx), *req.GroupID); err != nil {
				return err
			}
		}
		if req.LessonID != nil {
			l, err := s.repo.FindLesson(ctx, tx, centerID, access.BranchFilter(ctx), *req.LessonID)
			if err != nil {
				return err
			}
			if req.GroupID != nil && *req.GroupID != l.GroupID {
				return apierr.Field("Занятие не из этой группы", "lessonId", "Не совпадает с группой")
			}
		}
		opens, maxAttempts, err := req.validate()
		if err != nil {
			return err
		}
		if err := validateDraw(req.DrawCount, len(req.Questions)); err != nil {
			return err
		}
		t := &Test{CenterID: centerID, GroupID: req.GroupID, LessonID: req.LessonID, Title: title, IsExam: req.IsExam, Deadline: req.Deadline, Questions: req.Questions,
			OpensAt: opens, MaxAttempts: maxAttempts, PassPct: req.PassPct, DrawCount: req.DrawCount,
			SourceCourseID: req.sourceCourseID, SourceMaterialID: req.sourceMaterialID}
		if err := s.repo.CreateTest(ctx, tx, t); err != nil {
			return err
		}
		out = testToDTO(*t)
		return nil
	}()
	return out, err
}

// GetTest возвращает тест.
func (s *Service) GetTest(ctx context.Context, centerID, testID int64) (TestDTO, error) {
	t, err := s.repo.FindTest(ctx, s.db, centerID, testID)
	if err != nil {
		return TestDTO{}, err
	}
	return testToDTO(*t), nil
}

// SubmitRequest — тело сдачи теста: AttemptID — начатая попытка; без неё у теста без случайного набора
// попытка начинается и сдаётся одним действием (BR-048).
type SubmitRequest struct {
	StudentID int64    `json:"studentId"`
	AttemptID *int64   `json:"attemptId"`
	Answers   []Answer `json:"answers"` // по вопросу попытки: число, массив чисел, строка или null
}

// SubmitResult — результат автопроверки попытки и лучший результат ученика.
type SubmitResult struct {
	TestID       int64 `json:"testId"`
	StudentID    int64 `json:"studentId"`
	Correct      int   `json:"correct"`
	Total        int   `json:"total"`
	ScorePct     int   `json:"scorePct"`
	BestPct      int   `json:"bestPct"`
	Passed       *bool `json:"passed"`
	AttemptsLeft *int  `json:"attemptsLeft"` // nil — без ограничений
}

// SubmitTest принимает ответы на попытку и считает результат (BR-048): в журнал идёт лучший результат,
// сдача после срока, сверх попыток и повторная сдача той же попытки — 409.
func (s *Service) SubmitTest(ctx context.Context, centerID, testID int64, req SubmitRequest) (SubmitResult, error) {
	// Без поля answers (или answers: null) сдавать нечего: отказ до записи, попытка не расходуется.
	// Неотвеченный вопрос передаётся как null внутри массива.
	if req.Answers == nil {
		return SubmitResult{}, apierr.Field("Нет ответов на вопросы теста", "answers", "Передайте ответы по каждому вопросу")
	}
	var out SubmitResult
	err := s.db.Transaction(func(tx *gorm.DB) error {
		t, err := s.attemptGuard(ctx, tx, centerID, testID, req.StudentID, "сдавать тесты")
		if err != nil {
			return err
		}
		var a *TestAttempt
		if req.AttemptID != nil {
			if a, err = s.repo.OpenAttemptByID(ctx, tx, testID, req.StudentID, *req.AttemptID); err != nil {
				return err
			}
		} else {
			if t.DrawCount != nil {
				return apierr.Field("Начните попытку: у теста случайный набор вопросов", "attemptId", "Обязательно для теста со случайным набором")
			}
			if a, err = s.startAttemptTx(ctx, tx, t, req.StudentID); err != nil {
				return err
			}
		}
		total := len(a.QuestionIdx)
		correct := 0
		for i, qi := range a.QuestionIdx {
			if i < len(req.Answers) && qi >= 0 && qi < len(t.Questions) && t.Questions[qi].correct(req.Answers[i]) {
				correct++
			}
		}
		score := 0
		if total > 0 {
			score = int(float64(correct)/float64(total)*100 + 0.5)
		}
		now := s.now()
		if err := s.repo.FinishAttempt(ctx, tx, a.ID, req.Answers, score, now); err != nil {
			return err
		}
		best, err := s.repo.SaveBest(ctx, tx, &TestSubmission{TestID: testID, StudentID: req.StudentID, Answers: req.Answers, ScorePct: score, GradedAt: now})
		if err != nil {
			return err
		}
		used, err := s.repo.AttemptsUsed(ctx, tx, testID, req.StudentID)
		if err != nil {
			return err
		}
		out = SubmitResult{TestID: testID, StudentID: req.StudentID, Correct: correct, Total: total, ScorePct: score, BestPct: best,
			Passed: passedOf(t.PassPct, &best), AttemptsLeft: attemptsLeft(t.MaxAttempts, used)}
		return nil
	})
	return out, err
}

// validateQuestion — вопрос только с автоматической проверкой (BR-048); тип по умолчанию — один вариант.
func validateQuestion(q *Question) error {
	if strings.TrimSpace(q.Text) == "" {
		return apierr.Field("Текст вопроса обязателен", "questions", "Пустой вопрос")
	}
	if q.Type == "" {
		q.Type = QuestionSingle
	}
	switch q.Type {
	case QuestionSingle:
		if len(q.Options) < 2 {
			return apierr.Field("У вопроса минимум 2 варианта", "questions", "Мало вариантов")
		}
		if q.Correct < 0 || q.Correct >= len(q.Options) {
			return apierr.Field("Неверный индекс правильного ответа", "questions", "correct вне диапазона")
		}
	case QuestionMulti:
		if len(q.Options) < 2 {
			return apierr.Field("У вопроса минимум 2 варианта", "questions", "Мало вариантов")
		}
		if len(q.CorrectMulti) < 1 {
			return apierr.Field("Отметьте верные варианты", "questions", "correctMulti пуст")
		}
		seen := map[int]bool{}
		for _, c := range q.CorrectMulti {
			if c < 0 || c >= len(q.Options) || seen[c] {
				return apierr.Field("Неверный индекс правильного ответа", "questions", "correctMulti вне диапазона или повтор")
			}
			seen[c] = true
		}
	case QuestionShort:
		ok := false
		for _, a := range q.Answers {
			if normalizeShort(a) != "" {
				ok = true
			}
		}
		if !ok {
			return apierr.Field("Укажите верный ответ", "questions", "answers пуст")
		}
		q.Options = nil
	default:
		return apierr.Field("Тип вопроса: один вариант, несколько вариантов или короткий ответ", "questions", "single | multi | short")
	}
	return nil
}

// ValidateQuestions проверяет банк вопросов теста курса (BR-048, BR-066): от 1 до 100 вопросов с автопроверкой
// и набор N от 1 до числа вопросов; нормализует тип вопроса.
func ValidateQuestions(questions []Question, drawCount *int) error {
	if len(questions) < 1 || len(questions) > 100 {
		return apierr.Field("В банке от 1 до 100 вопросов", "questions", "1..100")
	}
	for i := range questions {
		if err := validateQuestion(&questions[i]); err != nil {
			return err
		}
	}
	return validateDraw(drawCount, len(questions))
}
