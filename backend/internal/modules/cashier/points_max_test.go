package cashier

import (
	"testing"

	"github.com/line/eduhub-backend/pkg/money"
)

func TestMaxPointsFor(t *testing.T) {
	som := money.FromSomoni
	tests := []struct {
		name                         string
		balance, rate                int
		total, paid, alreadyByPoints money.Somoni
		want                         int
	}{
		{"лимит 50% месяца", 10000, 10, som(300), 0, 0, 1500},
		{"долг меньше половины", 10000, 10, som(300), som(280), 0, 200},
		{"нулевой долг", 10000, 10, som(300), som(300), 0, 0},
		{"переплата не уходит в минус", 10000, 10, som(300), som(400), 0, 0},
		{"остаток баллов меньше лимита", 77, 10, som(300), 0, 0, 70},
		{"нулевой остаток", 0, 10, som(300), 0, 0, 0},
		{"уже оплачено баллами", 10000, 10, som(300), som(100), som(100), 500},
		{"лимит исчерпан", 10000, 10, som(300), som(150), som(150), 0},
		{"сверх лимита не бывает отрицательным", 10000, 10, som(300), som(200), som(200), 0},
		{"нечётная сумма: половина вниз", 10000, 10, som(301), 0, 0, 1500},
		{"другой курс", 10000, 4, som(100), 0, 0, 200},
		{"нулевой курс", 100, 0, som(100), 0, 0, 0},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := maxPointsFor(tc.balance, tc.rate, tc.total, tc.paid, tc.alreadyByPoints)
			if got != tc.want {
				t.Fatalf("got %d, want %d", got, tc.want)
			}
			if tc.rate > 0 && got%tc.rate != 0 {
				t.Fatalf("не кратно курсу: %d", got)
			}
		})
	}
}
