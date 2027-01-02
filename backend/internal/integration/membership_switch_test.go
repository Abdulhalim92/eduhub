package integration_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/server"
)

// TestMembershipSwitchWithSessionToken — смена центра в открытой сессии (SYS-ACC-030, BR-035): POST /auth/membership
// принимает и токен выбора после кода, и access-токен сессии аккаунта; выбор проверяется по членствам аккаунта.
// Токен без аккаунта (вход сотрудника по логину) и refresh-токен — 401, чужое членство — 404.
func TestMembershipSwitchWithSessionToken(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	a := makeCenter(t, db, "pro", 0, 0, 0)
	b := makeCenter(t, db, "pro", 0, 0, 0)
	var acc int64
	if err := db.Raw(`INSERT INTO accounts (phone, display_name, locale, status) VALUES ('+992901112233', 'Родитель', 'ru', 'active') RETURNING id`).Scan(&acc).Error; err != nil {
		t.Fatal(err)
	}
	for _, c := range []int64{a, b} {
		if err := db.Exec(`INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'parent', 'active')`, acc, c).Error; err != nil {
			t.Fatal(err)
		}
	}

	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	engine := server.New(cfg, db)
	tokens := auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)

	type session struct {
		TenantID     int64  `json:"tenantId"`
		Role         string `json:"role"`
		Token        string `json:"token"`
		RefreshToken string `json:"refreshToken"`
	}
	choose := func(token string, tenant int64, role string) (int, session) {
		t.Helper()
		body := `{"tenantId":` + strconv.FormatInt(tenant, 10) + `,"role":"` + role + `"}`
		r := httptest.NewRequest(http.MethodPost, "/auth/membership", strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
		r.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		engine.ServeHTTP(w, r)
		var s session
		if w.Code == http.StatusOK {
			if err := json.Unmarshal(w.Body.Bytes(), &s); err != nil {
				t.Fatalf("ответ: %v", err)
			}
		}
		return w.Code, s
	}

	sel, err := tokens.IssueAccountSelect(acc, "+992901112233", "Родитель")
	if err != nil {
		t.Fatal(err)
	}
	code, first := choose(sel, a, "parent")
	if code != http.StatusOK || first.TenantID != a {
		t.Fatalf("выбор после кода: %d, центр %d", code, first.TenantID)
	}

	code, second := choose(first.Token, b, "parent")
	if code != http.StatusOK || second.TenantID != b || second.Role != "parent" || second.Token == "" {
		t.Fatalf("смена центра токеном сессии: %d, центр %d, роль %q", code, second.TenantID, second.Role)
	}
	if code, _ := choose(second.Token, a, "parent"); code != http.StatusOK {
		t.Fatalf("обратная смена: %d", code)
	}
	if code, _ := choose(second.Token, b, "teacher"); code != http.StatusNotFound {
		t.Fatalf("роль без членства: %d, want 404", code)
	}
	if code, _ := choose(second.RefreshToken, b, "parent"); code != http.StatusUnauthorized {
		t.Fatalf("refresh-токен: %d, want 401", code)
	}
	staff, _, err := tokens.Issue(auth.User{ID: 1, Login: "teacher", Role: auth.RoleTeacher, Name: "Сотрудник", TenantID: &a, Active: true})
	if err != nil {
		t.Fatal(err)
	}
	if code, _ := choose(staff, b, "parent"); code != http.StatusUnauthorized {
		t.Fatalf("токен без аккаунта: %d, want 401", code)
	}
}
