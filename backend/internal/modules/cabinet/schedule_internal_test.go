package cabinet

import (
	"testing"
	"time"
)

func TestWhenLabel(t *testing.T) {
	now := time.Date(2026, 3, 2, 14, 0, 0, 0, tjZone) // понедельник 14:00
	cases := []struct {
		at   time.Time
		want string
	}{
		{time.Date(2026, 3, 2, 14, 30, 0, 0, tjZone), "через 30 мин"},
		{time.Date(2026, 3, 2, 18, 0, 0, 0, tjZone), "сегодня, 18:00"},
		{time.Date(2026, 3, 3, 10, 0, 0, 0, tjZone), "завтра, 10:00"},
		{time.Date(2026, 3, 5, 9, 0, 0, 0, tjZone), "Чт, 09:00"},
	}
	for _, c := range cases {
		if got := whenLabel(now, c.at); got != c.want {
			t.Fatalf("whenLabel(%s) = %q, ожидалось %q", c.at.Format("Mon 15:04"), got, c.want)
		}
	}
}
