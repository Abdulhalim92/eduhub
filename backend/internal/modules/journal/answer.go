package journal

import (
	"bytes"
	"encoding/json"
	"errors"
	"sort"
	"strings"
)

// Типы вопросов теста (BR-048): только с автоматической проверкой.
const (
	QuestionSingle = "single" // один верный вариант (Correct); пустой тип — single для старых тестов
	QuestionMulti  = "multi"  // несколько верных вариантов (CorrectMulti), засчитывается точный набор
	QuestionShort  = "short"  // короткий ответ: точное совпадение с одним из эталонов (Answers) без учёта регистра и пробелов
)

// Answer — ответ ученика на вопрос. В JSON: число — выбранный вариант, массив чисел — выбранные варианты,
// строка — короткий ответ, null — нет ответа.
type Answer struct {
	Choice  *int
	Choices []int
	Text    *string
}

// SingleAnswer, MultiAnswer, TextAnswer — конструкторы ответа.
func SingleAnswer(i int) Answer     { return Answer{Choice: &i} }
func MultiAnswer(idx ...int) Answer { return Answer{Choices: append([]int{}, idx...)} }
func TextAnswer(s string) Answer    { return Answer{Text: &s} }

// Empty — ответа нет.
func (a Answer) Empty() bool { return a.Choice == nil && a.Choices == nil && a.Text == nil }

// UnmarshalJSON разбирает число, массив чисел, строку или null.
func (a *Answer) UnmarshalJSON(b []byte) error {
	*a = Answer{}
	b = bytes.TrimSpace(b)
	switch {
	case bytes.Equal(b, []byte("null")):
		return nil
	case len(b) > 0 && b[0] == '"':
		var s string
		if err := json.Unmarshal(b, &s); err != nil {
			return err
		}
		a.Text = &s
	case len(b) > 0 && b[0] == '[':
		var xs []int
		if err := json.Unmarshal(b, &xs); err != nil {
			return err
		}
		a.Choices = xs
		if a.Choices == nil {
			a.Choices = []int{}
		}
	default:
		var i int
		if err := json.Unmarshal(b, &i); err != nil {
			return errors.New("ответ: число, массив чисел, строка или null")
		}
		a.Choice = &i
	}
	return nil
}

// MarshalJSON — обратная форма.
func (a Answer) MarshalJSON() ([]byte, error) {
	switch {
	case a.Choice != nil:
		return json.Marshal(*a.Choice)
	case a.Choices != nil:
		return json.Marshal(a.Choices)
	case a.Text != nil:
		return json.Marshal(*a.Text)
	default:
		return []byte("null"), nil
	}
}

func normalizeShort(s string) string { return strings.Join(strings.Fields(strings.ToLower(s)), " ") }

// correct — верен ли ответ на вопрос.
func (q Question) correct(a Answer) bool {
	switch q.kind() {
	case QuestionMulti:
		if a.Choices == nil || len(a.Choices) != len(q.CorrectMulti) {
			return false
		}
		got := append([]int{}, a.Choices...)
		want := append([]int{}, q.CorrectMulti...)
		sort.Ints(got)
		sort.Ints(want)
		for i := range got {
			if got[i] != want[i] {
				return false
			}
		}
		return true
	case QuestionShort:
		if a.Text == nil {
			return false
		}
		t := normalizeShort(*a.Text)
		for _, ref := range q.Answers {
			if t != "" && t == normalizeShort(ref) {
				return true
			}
		}
		return false
	default:
		return a.Choice != nil && *a.Choice == q.Correct
	}
}

// kind — тип вопроса; пустой — один вариант (тесты до BR-048).
func (q Question) kind() string {
	if q.Type == "" {
		return QuestionSingle
	}
	return q.Type
}

// SingleAnswers — ответы-варианты по порядку вопросов (удобно для тестов с одним верным вариантом).
func SingleAnswers(idx ...int) []Answer {
	out := make([]Answer, 0, len(idx))
	for _, i := range idx {
		out = append(out, SingleAnswer(i))
	}
	return out
}
