package student

import (
	"context"
	"encoding/json"
	"fmt"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// passed — «Сдал / Не сдал» по лучшему результату; nil — без проходного балла или без сдачи (BR-048).
func passed(passPct, best *int) *bool {
	if passPct == nil || best == nil {
		return nil
	}
	ok := *best >= *passPct
	return &ok
}

// Tests возвращает открытые тесты группы и центра ученика с лучшим результатом и попытками.
func (s *Service) Tests(ctx context.Context, studentID, tenantID int64) ([]TestListItem, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return nil, err
	}
	rows, err := s.repo.Tests(ctx, tenantID, studentID, st.GroupID)
	if err != nil {
		return nil, err
	}
	out := make([]TestListItem, 0, len(rows))
	for _, t := range rows {
		out = append(out, TestListItem{ID: t.ID, Title: t.Title, Questions: t.Questions, ScorePct: t.ScorePct, SubmittedAt: t.SubmittedAt,
			TestAttemptsInfo: TestAttemptsInfo{AttemptsUsed: t.AttemptsUsed, MaxAttempts: t.MaxAttempts, PassPct: t.PassPct,
				Passed: passed(t.PassPct, t.ScorePct), Deadline: t.Deadline}})
	}
	return out, nil
}

// questionViews убирает эталоны: ученику они не видны.
func questionViews(qs []journal.Question) []QuestionView {
	out := make([]QuestionView, 0, len(qs))
	for _, q := range qs {
		typ := q.Type
		if typ == "" {
			typ = journal.QuestionSingle
		}
		opts := q.Options
		if opts == nil {
			opts = []string{}
		}
		out = append(out, QuestionView{Type: typ, Text: q.Text, Options: opts})
	}
	return out
}

// TestDetail возвращает открытый тест ученика без эталонов: вопросы (без случайного набора), незавершённую
// попытку и сведения о попытках.
func (s *Service) TestDetail(ctx context.Context, studentID, tenantID, testID int64) (TestDetailResponse, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return TestDetailResponse{}, err
	}
	row, ok, err := s.repo.TestDetail(ctx, tenantID, studentID, testID, st.GroupID)
	if err != nil {
		return TestDetailResponse{}, err
	}
	if !ok {
		return TestDetailResponse{}, apierr.NotFound("Тест не найден")
	}
	var qs []journal.Question
	if err := json.Unmarshal(row.Questions, &qs); err != nil {
		return TestDetailResponse{}, fmt.Errorf("student: parse questions: %w", err)
	}
	out := TestDetailResponse{ID: row.ID, Title: row.Title, Questions: []QuestionView{}, ScorePct: row.ScorePct, SubmittedAt: row.SubmittedAt,
		DrawCount: row.DrawCount, TestAttemptsInfo: TestAttemptsInfo{MaxAttempts: row.MaxAttempts, PassPct: row.PassPct,
			Passed: passed(row.PassPct, row.ScorePct), Deadline: row.Deadline}}
	if row.DrawCount == nil {
		out.Questions = questionViews(qs)
	}
	state, err := s.grader.StudentTestState(ctx, tenantID, testID, studentID)
	if err != nil {
		return TestDetailResponse{}, err
	}
	out.AttemptsUsed = state.AttemptsUsed
	if state.Attempt != nil {
		out.Attempt = &AttemptDTO{ID: state.Attempt.ID, Questions: questionViews(state.Attempt.Questions)}
	}
	return out, nil
}

// available — тест открыт ученику (его группа или общий центра, дата открытия наступила).
func (s *Service) available(ctx context.Context, studentID, tenantID, testID int64) error {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return err
	}
	if _, ok, err := s.repo.TestDetail(ctx, tenantID, studentID, testID, st.GroupID); err != nil {
		return err
	} else if !ok {
		return apierr.NotFound("Тест не найден")
	}
	return nil
}

// StartAttempt начинает попытку или возвращает незавершённую (BR-048, BR-066).
func (s *Service) StartAttempt(ctx context.Context, studentID, tenantID, testID int64) (AttemptDTO, error) {
	if err := s.available(ctx, studentID, tenantID, testID); err != nil {
		return AttemptDTO{}, err
	}
	a, err := s.grader.StartAttempt(ctx, tenantID, testID, studentID)
	if err != nil {
		return AttemptDTO{}, err
	}
	return AttemptDTO{ID: a.ID, Questions: questionViews(a.Questions)}, nil
}

// SubmitTest сдаёт попытку ученика; attemptID nil — у теста без случайного набора попытка начинается и сдаётся сразу.
func (s *Service) SubmitTest(ctx context.Context, studentID, tenantID, testID int64, attemptID *int64, answers []journal.Answer) (journal.SubmitResult, error) {
	if err := s.available(ctx, studentID, tenantID, testID); err != nil {
		return journal.SubmitResult{}, err
	}
	return s.grader.SubmitTest(ctx, tenantID, testID, journal.SubmitRequest{StudentID: studentID, AttemptID: attemptID, Answers: answers})
}
