package integration_test

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/scheduler"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func loginSession(t *testing.T, db *gorm.DB, svc *auth.Service, login string) auth.Session {
	t.Helper()
	createSuperAdmin(t, db, svc, login, "admin12345")
	sess, err := svc.Login(context.Background(), auth.LoginRequest{Login: login, Password: "admin12345"})
	if err != nil {
		t.Fatal(err)
	}
	return sess
}

func revokedCount(t *testing.T, db *gorm.DB) int64 {
	t.Helper()
	var n int64
	if err := db.Raw("SELECT count(*) FROM revoked_tokens").Scan(&n).Error; err != nil {
		t.Fatal(err)
	}
	return n
}

func TestLogoutRevokesRefresh(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	refresh := loginSession(t, db, svc, "admin").RefreshToken

	if err := svc.Logout(ctx, audit.Actor{}, refresh); err != nil {
		t.Fatalf("logout: %v", err)
	}
	if _, err := svc.Refresh(ctx, refresh); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("refresh после logout должен быть UNAUTHORIZED, got %v", err)
	}
	if err := svc.Logout(ctx, audit.Actor{}, refresh); err != nil {
		t.Fatalf("повторный logout: %v", err)
	}
	if n := revokedCount(t, db); n != 1 {
		t.Fatalf("ожидалась 1 запись, got %d", n)
	}
	var audits int64
	db.Raw("SELECT count(*) FROM audit_log WHERE action = 'auth.logout'").Scan(&audits)
	if audits != 1 {
		t.Fatalf("ожидалось одно событие auth.logout, got %d", audits)
	}
}

func TestLogoutGarbageAndAccessIgnored(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	sess := loginSession(t, db, svc, "admin")
	for _, tok := range []string{"мусор", "", sess.Token} {
		if err := svc.Logout(ctx, audit.Actor{}, tok); err != nil {
			t.Fatalf("logout %q: %v", tok, err)
		}
	}
	if n := revokedCount(t, db); n != 0 {
		t.Fatalf("записей быть не должно, got %d", n)
	}
}

func TestLogoutRefreshRace(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	refresh := loginSession(t, db, svc, "admin").RefreshToken
	var wg sync.WaitGroup
	wg.Add(2)
	go func() { defer wg.Done(); _, _ = svc.Refresh(ctx, refresh) }()
	go func() { defer wg.Done(); _ = svc.Logout(ctx, audit.Actor{}, refresh) }()
	wg.Wait()
	if _, err := svc.Refresh(ctx, refresh); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("после logout refresh не должен проходить, got %v", err)
	}
}

func TestPurgeRevokedTokensJob(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	now := time.Now().UTC()
	if err := db.Exec("INSERT INTO revoked_tokens (jti, expires_at) VALUES ('old', ?), ('live', ?)", now.Add(-time.Hour), now.Add(time.Hour)).Error; err != nil {
		t.Fatal(err)
	}
	job := scheduler.RevokedTokensCleanupJob(svc, func() time.Time { return now })
	for i := 0; i < 2; i++ {
		if err := job.Run(ctx); err != nil {
			t.Fatal(err)
		}
	}
	var jtis []string
	db.Raw("SELECT jti FROM revoked_tokens").Scan(&jtis)
	if len(jtis) != 1 || jtis[0] != "live" {
		t.Fatalf("должна остаться только live: %v", jtis)
	}
}
