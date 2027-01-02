package marketplace

import "testing"

// Размер теста в программе курса — число вопросов с правильным склонением (как при сохранении банка, BR-066).
func TestMaterialSizeTestQuestions(t *testing.T) {
	c := &Course{}
	for n, want := range map[int]string{1: "1 вопрос", 3: "3 вопроса", 5: "5 вопросов", 11: "11 вопросов", 12: "12 вопросов", 21: "21 вопрос", 22: "22 вопроса", 100: "100 вопросов"} {
		if got := materialSize(c, "test", n); got != want {
			t.Errorf("materialSize(test, %d) = %q, ждали %q", n, got, want)
		}
	}
}
