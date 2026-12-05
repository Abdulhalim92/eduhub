package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// TestTempPasswordExpiry — временный пароль действует 24 часа (Q-023, SYS-ACC-010, BR-025): истёкший
// недействителен (ни вход, ни смена), действующий — пускает с требованием сменить; срок не задан
// (легаси) — вход не блокируется.
func TestTempPasswordExpiry(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	hash, err := svc.HashPassword("temp12345")
	if err != nil {
		t.Fatal(err)
	}
	past := time.Now().UTC().Add(-time.Hour)
	future := time.Now().UTC().Add(time.Hour)

	// Истёкший временный пароль — вход отклонён.
	mustExec(t, db, &auth.User{Login: "exp01", PasswordHash: hash, Role: auth.RoleCenterAdmin, Name: "Истёк", MustChangePassword: true, TempPasswordExpiresAt: &past, Active: true})
	if _, err := svc.Login(ctx, auth.LoginRequest{Login: "exp01", Password: "temp12345"}); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("истёкший временный пароль должен отклоняться, got %v", err)
	}
	// Истёкший временный пароль нельзя использовать и для смены пароля.
	if _, err := svc.ChangePassword(ctx, auth.ChangePasswordRequest{Login: "exp01", Password: "temp12345", NewPassword: "brandNew123"}); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("смена по истёкшему временному паролю должна отклоняться, got %v", err)
	}

	// Действующий временный пароль — вход проходит с требованием смены.
	mustExec(t, db, &auth.User{Login: "fresh01", PasswordHash: hash, Role: auth.RoleCenterAdmin, Name: "Свежий", MustChangePassword: true, TempPasswordExpiresAt: &future, Active: true})
	sess, err := svc.Login(ctx, auth.LoginRequest{Login: "fresh01", Password: "temp12345"})
	if err != nil || !sess.MustChange {
		t.Fatalf("действующий временный пароль должен пускать с MustChange: %+v / %v", sess, err)
	}

	// Легаси без срока — вход не блокируется.
	mustExec(t, db, &auth.User{Login: "legacy01", PasswordHash: hash, Role: auth.RoleCenterAdmin, Name: "Легаси", MustChangePassword: true, Active: true})
	if _, err := svc.Login(ctx, auth.LoginRequest{Login: "legacy01", Password: "temp12345"}); err != nil {
		t.Fatalf("учётка без срока (легаси) должна пускать: %v", err)
	}
}
