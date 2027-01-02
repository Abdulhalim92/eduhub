package journal

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"math/big"
	"time"

	"gorm.io/gorm"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// allowedAttempts — допустимое число попыток (BR-048); 0 — без ограничений.
var allowedAttempts = map[int]bool{0: true, 1: true, 2: true, 3: true, 5: true}

// TestSettings — настройки выдачи теста группе (BR-048).
type TestSettings struct {
	OpensAt     *string `json:"opensAt"`     // YYYY-MM-DD по Душанбе; nil или "" — сразу
	MaxAttempts *int    `json:"maxAttempts"` // 1, 2, 3, 5 или 0 — без ограничений; nil — 1
	PassPct     *int    `json:"passPct"`     // 1–100; nil — без проходного балла
}

// validate проверяет настройки и возвращает дату открытия и число попыток.
func (ts TestSettings) validate() (*time.Time, int, error) {
	var opens *time.Time
	if ts.OpensAt != nil && *ts.OpensAt != "" {
		d, err := time.Parse(dateLayout, *ts.OpensAt)
		if err != nil {
			return nil, 0, apierr.Field("Неверная дата открытия", "opensAt", "YYYY-MM-DD")
		}
		opens = &d
	}
	maxAttempts := 1
	if ts.MaxAttempts != nil {
		if !allowedAttempts[*ts.MaxAttempts] {
			return nil, 0, apierr.Field("Попыток: 1, 2, 3, 5 или без ограничений", "maxAttempts", "0 | 1 | 2 | 3 | 5")
		}
		maxAttempts = *ts.MaxAttempts
	}
	if ts.PassPct != nil && (*ts.PassPct < 1 || *ts.PassPct > 100) {
		return nil, 0, apierr.Field("Проходной балл — от 1 до 100%", "passPct", "1..100")
	}
	return opens, maxAttempts, nil
}

// validateDraw — случайные N: от 1 до числа вопросов теста (BR-066).
func validateDraw(draw *int, bank int) error {
	if draw != nil && (*draw < 1 || *draw > bank) {
		return apierr.Field(fmt.Sprintf("Случайных вопросов — от 1 до %d", bank), "drawCount", fmt.Sprintf("1..%d", bank))
	}
	return nil
}

// passedOf — отметка «Сдал / Не сдал» по лучшему результату; nil — без проходного балла или без сдачи.
func passedOf(passPct, best *int) *bool {
	if passPct == nil || best == nil {
		return nil
	}
	ok := *best >= *passPct
	return &ok
}

// attemptsLeft — сколько попыток осталось; nil — без ограничений.
func attemptsLeft(maxAttempts, used int) *int {
	if maxAttempts == 0 {
		return nil
	}
	left := max(maxAttempts-used, 0)
	return &left
}

// testOpen — ученикам виден тест без даты открытия или с наступившей датой (Душанбе).
func testOpen(t *Test, now time.Time) bool {
	if t.OpensAt == nil {
		return true
	}
	d := now.In(clock.Dushanbe())
	today := time.Date(d.Year(), d.Month(), d.Day(), 0, 0, 0, 0, time.UTC)
	o := *t.OpensAt
	return !time.Date(o.Year(), o.Month(), o.Day(), 0, 0, 0, 0, time.UTC).After(today)
}

// attemptGuard — общие проверки начала и сдачи попытки; сериализует попытки пары тест–ученик.
func (s *Service) attemptGuard(ctx context.Context, tx *gorm.DB, centerID, testID, studentID int64, action string) (*Test, error) {
	center, err := s.repo.Center(ctx, tx, centerID)
	if err != nil {
		return nil, err
	}
	if err := writable(center, action); err != nil {
		return nil, err
	}
	t, err := s.repo.FindTest(ctx, tx, centerID, testID)
	if err != nil {
		return nil, err
	}
	if exists, _, err := s.repo.StudentActive(ctx, tx, centerID, studentID); err != nil {
		return nil, err
	} else if !exists {
		return nil, apierr.NotFound("Ученик не найден")
	}
	if err := s.repo.LockAttempts(ctx, tx, testID, studentID); err != nil {
		return nil, err
	}
	if !testOpen(t, s.now()) {
		return nil, apierr.Conflict("Тест ещё не открыт")
	}
	if t.Deadline != nil && s.now().After(*t.Deadline) {
		return nil, apierr.Conflict("Срок сдачи теста истёк")
	}
	return t, nil
}

// startAttemptTx возвращает незавершённую попытку или начинает новую (попытка расходуется при начале).
func (s *Service) startAttemptTx(ctx context.Context, tx *gorm.DB, t *Test, studentID int64) (*TestAttempt, error) {
	if a, err := s.repo.OpenAttempt(ctx, tx, t.ID, studentID); err != nil || a != nil {
		return a, err
	}
	used, err := s.repo.AttemptsUsed(ctx, tx, t.ID, studentID)
	if err != nil {
		return nil, err
	}
	if t.MaxAttempts > 0 && used >= t.MaxAttempts {
		if t.MaxAttempts == 1 {
			return nil, apierr.Conflict("Тест уже сдан: у ученика одна попытка")
		}
		return nil, apierr.Conflict("Попытки закончились")
	}
	idx, err := drawQuestions(len(t.Questions), t.DrawCount)
	if err != nil {
		return nil, err
	}
	a := &TestAttempt{TestID: t.ID, StudentID: studentID, QuestionIdx: idx, StartedAt: s.now()}
	if err := s.repo.CreateAttempt(ctx, tx, a); err != nil {
		return nil, err
	}
	return a, nil
}

// AttemptView — попытка с её вопросами (эталоны вызывающий убирает сам).
type AttemptView struct {
	ID        int64      `json:"id"`
	Questions []Question `json:"questions"`
}

func attemptView(t *Test, a *TestAttempt) AttemptView {
	qs := make([]Question, 0, len(a.QuestionIdx))
	for _, i := range a.QuestionIdx {
		if i >= 0 && i < len(t.Questions) {
			qs = append(qs, t.Questions[i])
		}
	}
	return AttemptView{ID: a.ID, Questions: qs}
}

// StartAttempt начинает попытку ученика или возвращает незавершённую (BR-048, BR-066).
func (s *Service) StartAttempt(ctx context.Context, centerID, testID, studentID int64) (AttemptView, error) {
	var out AttemptView
	err := s.db.Transaction(func(tx *gorm.DB) error {
		t, err := s.attemptGuard(ctx, tx, centerID, testID, studentID, "сдавать тесты")
		if err != nil {
			return err
		}
		a, err := s.startAttemptTx(ctx, tx, t, studentID)
		if err != nil {
			return err
		}
		out = attemptView(t, a)
		return nil
	})
	return out, err
}

// StudentTestState — состояние теста для ученика: незавершённая попытка и число начатых.
type StudentTestState struct {
	Attempt      *AttemptView
	AttemptsUsed int
}

// StudentTestState возвращает незавершённую попытку ученика (nil — нет) и число начатых попыток.
func (s *Service) StudentTestState(ctx context.Context, centerID, testID, studentID int64) (StudentTestState, error) {
	t, err := s.repo.FindTest(ctx, s.db, centerID, testID)
	if err != nil {
		return StudentTestState{}, err
	}
	used, err := s.repo.AttemptsUsed(ctx, s.db, testID, studentID)
	if err != nil {
		return StudentTestState{}, err
	}
	out := StudentTestState{AttemptsUsed: used}
	a, err := s.repo.OpenAttempt(ctx, s.db, testID, studentID)
	if err != nil {
		return StudentTestState{}, err
	}
	if a != nil {
		v := attemptView(t, a)
		out.Attempt = &v
	}
	return out, nil
}

// TestSettingsPatch — правка настроек выдачи: даты и проходной балл заменяются, попытки — если переданы.
type TestSettingsPatch struct {
	TestSettings
	Deadline *time.Time `json:"deadline"`
}

// TeacherUpdateTestSettings меняет настройки выдачи теста своей группы; вопросы и набор не меняются.
func (s *Service) TeacherUpdateTestSettings(ctx context.Context, centerID, staffID, testID int64, p TestSettingsPatch) (TestDTO, error) {
	if _, err := s.TeacherGetTest(ctx, centerID, staffID, testID); err != nil {
		return TestDTO{}, err
	}
	opens, maxAttempts, err := p.validate()
	if err != nil {
		return TestDTO{}, err
	}
	updates := map[string]any{"opens_at": opens, "pass_pct": p.PassPct, "deadline": p.Deadline}
	if p.MaxAttempts != nil {
		updates["max_attempts"] = maxAttempts
	}
	if err := s.db.WithContext(ctx).Model(&Test{}).Where("id = ? AND center_id = ?", testID, centerID).Updates(updates).Error; err != nil {
		return TestDTO{}, fmt.Errorf("journal: test settings: %w", err)
	}
	return s.TeacherGetTest(ctx, centerID, staffID, testID)
}

// drawQuestions — индексы вопросов попытки: все по порядку или N случайных (crypto/rand, без повторов).
func drawQuestions(bank int, draw *int) ([]int, error) {
	idx := make([]int, bank)
	for i := range idx {
		idx[i] = i
	}
	if draw == nil || *draw >= bank {
		return idx, nil
	}
	for i := bank - 1; i > 0; i-- {
		j, err := rand.Int(rand.Reader, big.NewInt(int64(i+1)))
		if err != nil {
			return nil, fmt.Errorf("journal: draw questions: %w", err)
		}
		k := int(j.Int64())
		idx[i], idx[k] = idx[k], idx[i]
	}
	return idx[:*draw], nil
}

// --- репозиторий попыток ---

// LockAttempts сериализует начало и сдачу попыток пары тест–ученик до конца транзакции.
func (r *Repository) LockAttempts(ctx context.Context, tx *gorm.DB, testID, studentID int64) error {
	if err := tx.WithContext(ctx).Exec(`SELECT pg_advisory_xact_lock(hashtextextended(?, 0))`, fmt.Sprintf("test_attempt:%d:%d", testID, studentID)).Error; err != nil {
		return fmt.Errorf("journal: lock attempts: %w", err)
	}
	return nil
}

// OpenAttempt — незавершённая попытка; nil — нет.
func (r *Repository) OpenAttempt(ctx context.Context, tx *gorm.DB, testID, studentID int64) (*TestAttempt, error) {
	var a TestAttempt
	err := tx.WithContext(ctx).Where("test_id = ? AND student_id = ? AND submitted_at IS NULL", testID, studentID).First(&a).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("journal: open attempt: %w", err)
	}
	return &a, nil
}

// OpenAttemptByID — незавершённая попытка ученика по id; сданная — 409, чужая или нет — 404.
func (r *Repository) OpenAttemptByID(ctx context.Context, tx *gorm.DB, testID, studentID, id int64) (*TestAttempt, error) {
	var a TestAttempt
	err := tx.WithContext(ctx).Where("id = ? AND test_id = ? AND student_id = ?", id, testID, studentID).First(&a).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Попытка не найдена")
	}
	if err != nil {
		return nil, fmt.Errorf("journal: attempt: %w", err)
	}
	if a.SubmittedAt != nil {
		return nil, apierr.Conflict("Попытка уже сдана")
	}
	return &a, nil
}

// AttemptsUsedSQL — начатые попытки пары тест–ученик (параметры: test_id, student_id дважды). Сдача, записанная
// без попытки (прежние данные, сидер), считается одной использованной попыткой.
const AttemptsUsedSQL = `GREATEST((SELECT count(*) FROM test_attempts WHERE test_id = ? AND student_id = ?),
	(SELECT count(*) FROM test_submissions WHERE test_id = ? AND student_id = ?))`

// AttemptsUsed — число использованных попыток.
func (r *Repository) AttemptsUsed(ctx context.Context, tx *gorm.DB, testID, studentID int64) (int, error) {
	var n int
	if err := tx.WithContext(ctx).Raw(`SELECT `+AttemptsUsedSQL, testID, studentID, testID, studentID).Scan(&n).Error; err != nil {
		return 0, fmt.Errorf("journal: attempts used: %w", err)
	}
	return n, nil
}

// CreateAttempt записывает начатую попытку.
func (r *Repository) CreateAttempt(ctx context.Context, tx *gorm.DB, a *TestAttempt) error {
	if err := tx.WithContext(ctx).Create(a).Error; err != nil {
		return fmt.Errorf("journal: create attempt: %w", err)
	}
	return nil
}

// FinishAttempt сохраняет ответы и результат попытки.
func (r *Repository) FinishAttempt(ctx context.Context, tx *gorm.DB, id int64, answers []Answer, score int, at time.Time) error {
	raw, err := json.Marshal(answers)
	if err != nil {
		return fmt.Errorf("journal: encode answers: %w", err)
	}
	res := tx.WithContext(ctx).Exec(`UPDATE test_attempts SET answers = ?::jsonb, score_pct = ?, submitted_at = ? WHERE id = ? AND submitted_at IS NULL`,
		string(raw), score, at, id)
	if res.Error != nil {
		return fmt.Errorf("journal: finish attempt: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return apierr.Conflict("Попытка уже сдана")
	}
	return nil
}

// SaveBest записывает результат, если он лучше сохранённого (BR-048), и возвращает лучший результат.
func (r *Repository) SaveBest(ctx context.Context, tx *gorm.DB, sub *TestSubmission) (int, error) {
	raw, err := json.Marshal(sub.Answers)
	if err != nil {
		return 0, fmt.Errorf("journal: encode answers: %w", err)
	}
	if err := tx.WithContext(ctx).Exec(`INSERT INTO test_submissions (test_id, student_id, answers, score_pct, graded_at)
		VALUES (?, ?, ?::jsonb, ?, ?)
		ON CONFLICT (test_id, student_id) DO UPDATE SET answers = EXCLUDED.answers, score_pct = EXCLUDED.score_pct, graded_at = EXCLUDED.graded_at
		WHERE EXCLUDED.score_pct > test_submissions.score_pct`,
		sub.TestID, sub.StudentID, string(raw), sub.ScorePct, sub.GradedAt).Error; err != nil {
		return 0, fmt.Errorf("journal: save best: %w", err)
	}
	var best int
	if err := tx.WithContext(ctx).Raw(`SELECT score_pct FROM test_submissions WHERE test_id = ? AND student_id = ?`, sub.TestID, sub.StudentID).Scan(&best).Error; err != nil {
		return 0, fmt.Errorf("journal: best: %w", err)
	}
	return best, nil
}
