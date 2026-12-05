package integration_test

import (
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

// TestOwnerSettlementOnlyGateWired — владелец истёкшего/заблокированного центра видит только раздел
// «Баланс и счета» (Q-034, BR-034): прочие разделы кабинета закрыты (409), settlement доступен и на
// чтение, и на оплату.
func TestOwnerSettlementOnlyGateWired(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)

	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	engine := server.New(cfg, db)
	tokens := auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	tid := center
	access, _, err := tokens.Issue(auth.User{ID: 1, Login: "owner", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &tid, Active: true})
	if err != nil {
		t.Fatalf("выпуск токена: %v", err)
	}
	base := "/centers/" + strconv.FormatInt(center, 10)

	do := func(method, path, body string) int {
		w := httptest.NewRecorder()
		var r *http.Request
		if body == "" {
			r = httptest.NewRequest(method, path, nil)
		} else {
			r = httptest.NewRequest(method, path, strings.NewReader(body))
			r.Header.Set("Content-Type", "application/json")
		}
		r.Header.Set("Authorization", "Bearer "+access)
		engine.ServeHTTP(w, r)
		return w.Code
	}

	// Активный центр: прочие разделы кабинета доступны (не 409).
	if code := do(http.MethodGet, base+"/profile", ""); code == http.StatusConflict {
		t.Fatalf("активный центр: профиль не должен блокироваться, got %d", code)
	}

	setCenterState(t, db, center, "active", "suspended")

	// Истёкшая подписка: не-settlement раздел закрыт (409).
	if code := do(http.MethodGet, base+"/profile", ""); code != http.StatusConflict {
		t.Fatalf("истёкший центр: профиль должен быть закрыт (409), got %d", code)
	}
	// Раздел «Баланс и счета» доступен на чтение.
	if code := do(http.MethodGet, base+"/settlement", ""); code == http.StatusConflict {
		t.Fatalf("истёкший центр: «Баланс и счета» должен быть доступен, got %d", code)
	}
	// Оплата/запрос пополнения (settlement write) при истёкшей подписке не блокируется гейтом.
	if code := do(http.MethodPost, base+"/topup-request", `{"amount":100,"note":"нужно пополнить"}`); code == http.StatusConflict {
		t.Fatalf("запрос пополнения при истёкшей подписке не должен блокироваться гейтом, got %d", code)
	}
}
