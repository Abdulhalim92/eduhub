package identity

import "testing"

// TestBR_034_CenterLoginBlocked — чистая проверка login-block: suspended и платформенный blocked
// закрывают вход всем ролям, кроме владельца (center_admin); active/grace/read_only вход не блокируют.
func TestBR_034_CenterLoginBlocked(t *testing.T) {
	cases := []struct {
		name            string
		status, sub, rl string
		want            bool
	}{
		{"active/student", "active", "active", "student", false},
		{"grace/student", "active", "grace", "student", false},
		{"read_only/student", "active", "read_only", "student", false},
		{"suspended/student", "active", "suspended", "student", true},
		{"suspended/parent", "active", "suspended", "parent", true},
		{"suspended/cashier", "active", "suspended", "cashier", true},
		{"suspended/admin", "active", "suspended", "admin", true},
		{"suspended/owner", "active", "suspended", "owner", false},
		{"blocked/student", "blocked", "active", "student", true},
		{"blocked/owner", "blocked", "active", "owner", false},
	}
	for _, c := range cases {
		if got := centerLoginBlocked(c.status, c.sub, c.rl); got != c.want {
			t.Errorf("%s: centerLoginBlocked(%q,%q,%q)=%v, ожидалось %v", c.name, c.status, c.sub, c.rl, got, c.want)
		}
	}
}
