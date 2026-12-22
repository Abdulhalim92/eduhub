package integration_test

import (
	"context"
	"errors"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Несуществующий логин проходит через bcrypt-сравнение (иначе по времени ответа видно, что логина нет).
func TestUnknownLoginRunsPasswordCompare(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()

	cases := []struct {
		name  string
		login func(*auth.Service, auth.LoginRequest) error
	}{
		{"web", func(s *auth.Service, r auth.LoginRequest) error { _, err := s.Login(ctx, r); return err }},
		{"staff", func(s *auth.Service, r auth.LoginRequest) error { _, err := s.StaffLogin(ctx, r); return err }},
	}
	for _, tc := range cases {
		svc := newAuth(db)
		calls := 0
		svc.SetPasswordCompare(func(hash, password []byte) error {
			calls++
			return errors.New("compare failed")
		})
		req := auth.LoginRequest{Login: "nobody." + tc.name, Password: "bad"}
		for i := 0; i < 5; i++ {
			if ae := asAPIError(t, tc.login(svc, req)); ae.Code != apierr.CodeUnauthorized {
				t.Fatalf("%s попытка %d: %v", tc.name, i+1, ae)
			}
		}
		if calls != 5 {
			t.Fatalf("%s: сравнений %d, ожидалось 5", tc.name, calls)
		}
		if ae := asAPIError(t, tc.login(svc, req)); ae.Code != apierr.CodeLocked {
			t.Fatalf("%s: ожидался LOCKED: %v", tc.name, ae)
		}
		if calls != 5 {
			t.Fatalf("%s: при блокировке сравнение не нужно, сравнений %d", tc.name, calls)
		}
	}
}
