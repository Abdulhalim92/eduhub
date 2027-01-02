package cashier

import (
	"testing"

	"github.com/line/eduhub-backend/pkg/money"
)

func TestBR064_ExpectedHeads(t *testing.T) {
	for _, tc := range []struct{ active, want int64 }{
		{0, 0}, {1, 1}, {2, 2}, {3, 3}, {10, 9}, {7, 6}, {20, 17},
	} {
		if got := expectedHeads(tc.active); got != tc.want {
			t.Errorf("expectedHeads(%d) = %d, want %d", tc.active, got, tc.want)
		}
	}
}

func TestBR064_LessonAmountMatchesAccrual(t *testing.T) {
	for _, tc := range []struct {
		name  string
		sc    SalaryScheme
		heads int64
		want  money.Somoni
	}{
		{"фиксированная не зависит от явки", SalaryScheme{Type: SchemeFixed, RateDiram: money.FromSomoni(60)}, 0, money.FromSomoni(60)},
		{"подушевая", SalaryScheme{Type: SchemePerHead, RateDiram: money.FromSomoni(15)}, 9, money.FromSomoni(135)},
		{"процент от цены урока", SalaryScheme{Type: SchemeRevShare, Percent: 35, LessonPriceDiram: money.FromSomoni(45)}, 3, money.Somoni(4725)},
	} {
		if got, _, ok := lessonAmount(&tc.sc, tc.heads); !ok || got != tc.want {
			t.Errorf("%s: %v (ok=%v), want %v", tc.name, got, ok, tc.want)
		}
	}
	if _, _, ok := lessonAmount(&SalaryScheme{Type: "unknown"}, 1); ok {
		t.Error("неизвестный тип схемы не даёт суммы")
	}
}
