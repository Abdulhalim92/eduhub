package clock_test

import (
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
)

func TestDushanbeOffset(t *testing.T) {
	_, off := time.Now().In(clock.Dushanbe()).Zone()
	if off != 5*3600 {
		t.Fatalf("смещение Asia/Dushanbe должно быть UTC+5, got %d сек", off)
	}
}

// TestMonthPeriodBoundary — у края суток месяц считается по Asia/Dushanbe, а не по UTC.
func TestMonthPeriodBoundary(t *testing.T) {
	// 31 марта 20:00 UTC = 1 апреля 01:00 в Душанбе → апрель.
	if got := clock.MonthPeriod(time.Date(2026, 3, 31, 20, 0, 0, 0, time.UTC)); got != "2026-04" {
		t.Fatalf("ожидался 2026-04 (переход суток в Душанбе), got %s", got)
	}
	// 31 марта 18:00 UTC = 31 марта 23:00 в Душанбе → март.
	if got := clock.MonthPeriod(time.Date(2026, 3, 31, 18, 0, 0, 0, time.UTC)); got != "2026-03" {
		t.Fatalf("ожидался 2026-03, got %s", got)
	}
}
