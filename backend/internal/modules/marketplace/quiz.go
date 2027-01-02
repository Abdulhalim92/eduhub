package marketplace

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// UpdateQuiz задаёт банк вопросов и режим набора теста курса (BR-066); права — как на правку программы.
// Выданные группам тесты не меняются: при выдаче банк копируется.
func (s *Service) UpdateQuiz(ctx context.Context, actor audit.Actor, id, materialID int64, caller Caller, q Quiz) (CoursePage, error) {
	return s.editContent(ctx, actor, id, caller, func(c *Course) error {
		m := c.FindMaterial(materialID)
		if m == nil {
			return apierr.NotFound("Материал не найден")
		}
		if m.Type != "test" {
			return apierr.Field("Банк вопросов есть только у теста", "type", "test")
		}
		if err := journal.ValidateQuestions(q.Questions, q.DrawCount); err != nil {
			return err
		}
		m.Quiz = &Quiz{Questions: q.Questions, DrawCount: q.DrawCount}
		m.Size = questionsLabel(len(q.Questions))
		return nil
	}, "Изменён банк вопросов теста")
}

// questionsLabel — «1 вопрос», «4 вопроса», «10 вопросов».
func questionsLabel(n int) string {
	word := "вопросов"
	switch {
	case n%100 >= 11 && n%100 <= 14:
	case n%10 == 1:
		word = "вопрос"
	case n%10 >= 2 && n%10 <= 4:
		word = "вопроса"
	}
	return fmt.Sprintf("%d %s", n, word)
}
