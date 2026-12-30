package achievements

import (
	"testing"
	"time"
)

// BR-052: прошлый месяц считается по Asia/Dushanbe (UTC+5), а не по UTC.
func TestBR052_PreviousPeriodDushanbe(t *testing.T) {
	cases := []struct {
		now  time.Time
		want string
	}{
		{time.Date(2026, 1, 15, 12, 0, 0, 0, time.UTC), "2025-12"},
		{time.Date(2026, 3, 31, 20, 0, 0, 0, time.UTC), "2026-03"},  // 1 апреля 01:00 в Душанбе
		{time.Date(2026, 3, 31, 18, 59, 0, 0, time.UTC), "2026-02"}, // 31 марта 23:59 в Душанбе
	}
	for _, c := range cases {
		if got := PreviousPeriod(c.now); got != c.want {
			t.Errorf("PreviousPeriod(%v) = %s, нужно %s", c.now, got, c.want)
		}
	}
}

func TestBR052_WinnersTieAndPositive(t *testing.T) {
	rows := []scoreRow{{1, 90}, {2, 90}, {3, 70}}
	if w := winners(rows, true, false); len(w) != 2 {
		t.Fatalf("равенство лучших: %v", w)
	}
	if w := winners([]scoreRow{{1, 0}, {2, 0}}, true, true); w != nil {
		t.Fatalf("нулевой лучший результат с requirePositive не награждается: %v", w)
	}
	if w := winners(rows, false, false); len(w) != 3 {
		t.Fatalf("условие без «лучших» — все строки: %v", w)
	}
}
