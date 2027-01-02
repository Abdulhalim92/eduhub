package journal

import "testing"

// BR-062: посещаемость — доля «Присутствовал» и «Опоздал» среди отметок без «Уважительная причина», до целого процента.
func TestBR062_AttendancePct(t *testing.T) {
	cases := []struct {
		name             string
		attended, marked int
		want             *int
	}{
		{"нет отметок", 0, 0, nil},
		{"8 из 9", 8, 9, ptr(89)},
		{"половина", 1, 2, ptr(50)},
		{"2 из 3 вверх", 2, 3, ptr(67)},
		{"ровно 0,5 вверх", 1, 8, ptr(13)},
		{"все", 5, 5, ptr(100)},
		{"ни одного", 0, 4, ptr(0)},
	}
	for _, c := range cases {
		got := attendancePct(c.attended, c.marked)
		if (got == nil) != (c.want == nil) || (got != nil && *got != *c.want) {
			t.Errorf("%s: %v, ожидалось %v", c.name, deref(got), deref(c.want))
		}
	}
}

func ptr(v int) *int { return &v }

func deref(p *int) any {
	if p == nil {
		return nil
	}
	return *p
}
