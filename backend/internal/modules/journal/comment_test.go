package journal

import (
	"slices"
	"testing"
)

func TestBR063_NewRemarks(t *testing.T) {
	cases := []struct {
		name      string
		prev, cur string
		want      []string
	}{
		{"без замечаний", "", "Активен на уроке, Помог группе", nil},
		{"новое замечание", "Активен на уроке", "Активен на уроке, Мешал на уроке", []string{"Мешал на уроке"}},
		{"то же замечание", "Мешал на уроке", "Мешал на уроке", nil},
		{"добавлено второе", "Мешал на уроке", "Мешал на уроке,Без тетради", []string{"Без тетради"}},
		{"пробелы и порядок тегов", "", " Ушёл раньше ,  Не делал ДЗ", []string{"Ушёл раньше", "Не делал ДЗ"}},
		{"снятое замечание", "Мешал на уроке", "", nil},
		{"свой тег не замечание", "", "Опоздал на 5 минут", nil},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := newRemarks(c.prev, c.cur); !slices.Equal(got, c.want) {
				t.Fatalf("newRemarks(%q, %q) = %q, ожидалось %q", c.prev, c.cur, got, c.want)
			}
		})
	}
}

func TestBR063_CommentNotice(t *testing.T) {
	cases := []struct {
		name                           string
		prevTags, prevText, tags, text string
		want                           bool
	}{
		{"новый текст", "", "", "", "Молодец", true},
		{"новый тег", "", "", "Помог группе", "", true},
		{"без изменений", "Помог группе", "Молодец", "Помог группе", "Молодец", false},
		{"изменён только порядок пробелов", "Помог группе,Сдал ДЗ", "", "Помог группе, Сдал ДЗ", "", false},
		{"очищен", "Помог группе", "Молодец", "", "", false},
		{"изменён текст", "", "Молодец", "", "Отлично", true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := commentNotice(c.prevTags, c.prevText, c.tags, c.text); got != c.want {
				t.Fatalf("commentNotice = %v, ожидалось %v", got, c.want)
			}
		})
	}
}
