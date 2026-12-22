package cashier

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
)

func TestSalaryMonthBounds(t *testing.T) {
	month, err := parsePeriod("2026-03")
	if err != nil {
		t.Fatal(err)
	}
	start, endIncl := salaryMonthBounds(month)
	utc := func(y int, m time.Month, d, h, mi int) time.Time { return time.Date(y, m, d, h, mi, 0, 0, time.UTC) }
	tests := []struct {
		name string
		at   time.Time
		want bool
	}{
		{"28 февраля 18:59 UTC — ещё февраль", utc(2026, 2, 28, 18, 59), false},
		{"28 февраля 19:00 UTC = 1 марта 00:00 Душанбе — март", utc(2026, 2, 28, 19, 0), true},
		{"1 марта 01:00 UTC (06:00 Душанбе) — март", utc(2026, 3, 1, 1, 0), true},
		{"31 марта 18:59 UTC — март", utc(2026, 3, 31, 18, 59), true},
		{"31 марта 19:00 UTC = 1 апреля 00:00 Душанбе — апрель", utc(2026, 3, 31, 19, 0), false},
		{"31 марта 20:00 UTC = 1 апреля 01:00 Душанбе — апрель", utc(2026, 3, 31, 20, 0), false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := !tc.at.Before(start) && !tc.at.After(endIncl)
			if got != tc.want {
				t.Fatalf("at=%s start=%s end=%s: got %v, want %v", tc.at, start, endIncl, got, tc.want)
			}
		})
	}
}

func TestOptionalPositiveID(t *testing.T) {
	gin.SetMode(gin.TestMode)
	tests := []struct {
		query  string
		want   int64
		wantOK bool
	}{
		{"", 0, true},
		{"?teacherId=", 0, true},
		{"?teacherId=7", 7, true},
		{"?teacherId=abc", 0, false},
		{"?teacherId=0", 0, false},
		{"?teacherId=-3", 0, false},
	}
	for _, tc := range tests {
		t.Run(tc.query, func(t *testing.T) {
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Request = httptest.NewRequest(http.MethodGet, "/x"+tc.query, nil)
			got, ok := optionalPositiveID(c, "teacherId")
			if ok != tc.wantOK || got != tc.want {
				t.Fatalf("got (%d,%v), want (%d,%v)", got, ok, tc.want, tc.wantOK)
			}
			if ok {
				return
			}
			if w.Code != http.StatusBadRequest {
				t.Fatalf("status %d, want 400", w.Code)
			}
			body := w.Body.String()
			if !strings.Contains(body, "VALIDATION") || !strings.Contains(body, `"teacherId"`) {
				t.Fatalf("тело без VALIDATION/teacherId: %s", body)
			}
		})
	}
}
