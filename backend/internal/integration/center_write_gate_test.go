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

// TestCenterWriteGateWired — общий гейт записи вшит в роутер: мутирующий запрос владельца центра к
// /centers/:id/... проходит при активной подписке и отклоняется (409) при suspended; чтение проходит.
func TestCenterWriteGateWired(t *testing.T) {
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

	path := "/centers/" + strconv.FormatInt(center, 10) + "/rewards"
	post := func() *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(`{}`))
		req.Header.Set("Authorization", "Bearer "+access)
		req.Header.Set("Content-Type", "application/json")
		engine.ServeHTTP(w, req)
		return w
	}

	// Активный центр: гейт пропускает (обработчик вернёт не-409, например VALIDATION на пустое тело).
	if w := post(); w.Code == http.StatusConflict {
		t.Fatalf("активный центр не должен блокироваться гейтом: %d %s", w.Code, w.Body.String())
	}

	// Истёкшая подписка: гейт отклоняет запись с 409.
	setCenterState(t, db, center, "active", "suspended")
	if w := post(); w.Code != http.StatusConflict {
		t.Fatalf("истёкший центр должен блокироваться гейтом (409), got %d %s", w.Code, w.Body.String())
	}

	// B1 (Q-034): у истёкшего центра владелец ограничен разделом «Баланс и счета», поэтому чтение прочих
	// разделов теперь закрывается гейтом CenterOwnerSettlementOnly (см. TestOwnerSettlementOnlyGateWired).
	wr := httptest.NewRecorder()
	rr := httptest.NewRequest(http.MethodGet, path, nil)
	rr.Header.Set("Authorization", "Bearer "+access)
	engine.ServeHTTP(wr, rr)
	if wr.Code != http.StatusConflict {
		t.Fatalf("чтение прочего раздела истёкшего центра владельцем должно блокироваться (B1, Q-034): %d %s", wr.Code, wr.Body.String())
	}
}

// TestMeWriteGateWired — гейт записи распространяется на /me/... кабинета ученика: центр берётся из
// членства токена; в истёкшем центре запись (POST /me/nps) отклоняется 409, в активном — нет.
func TestMeWriteGateWired(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)

	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	engine := server.New(cfg, db)
	tokens := auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	sid := int64(1)
	access, _, err := tokens.IssueMembership(auth.Membership{
		AccountID: 1, TenantID: center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000000", StudentID: &sid,
	})
	if err != nil {
		t.Fatalf("выпуск токена: %v", err)
	}

	post := func() *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, "/me/nps", strings.NewReader(`{}`))
		req.Header.Set("Authorization", "Bearer "+access)
		req.Header.Set("Content-Type", "application/json")
		engine.ServeHTTP(w, req)
		return w
	}

	if w := post(); w.Code == http.StatusConflict {
		t.Fatalf("активный центр не должен блокировать /me-запись: %d %s", w.Code, w.Body.String())
	}
	setCenterState(t, db, center, "active", "suspended")
	if w := post(); w.Code != http.StatusConflict {
		t.Fatalf("истёкший центр должен блокировать /me-запись (409), got %d %s", w.Code, w.Body.String())
	}
}
