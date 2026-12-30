package integration_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/server"
	"gorm.io/gorm"
)

// rolesHarness — центр с двумя филиалами, администратором и кассиром каждого филиала, владельцем.
type rolesHarness struct {
	t        *testing.T
	db       *gorm.DB
	engine   *gin.Engine
	tokens   *auth.TokenService
	center   int64
	branchA  int64
	branchB  int64
	adminA   string
	adminB   string
	cashierA string
	cashierB string
	owner    string // роль owner (SMS)
	webOwner string // роль center_admin (веб-вход)
	acc      map[string]int64
}

func newRolesHarness(t *testing.T) *rolesHarness {
	t.Helper()
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	h := &rolesHarness{t: t, db: db, engine: server.New(cfg, db), center: center, acc: map[string]int64{}}
	h.tokens = auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	h.branchA = h.newBranch("Филиал А", true)
	h.branchB = h.newBranch("Филиал Б", false)
	h.adminA = h.staffToken("adminA", auth.RoleAdmin, &h.branchA)
	h.adminB = h.staffToken("adminB", auth.RoleAdmin, &h.branchB)
	h.cashierA = h.staffToken("cashierA", auth.RoleCashier, &h.branchA)
	h.cashierB = h.staffToken("cashierB", auth.RoleCashier, &h.branchB)
	h.owner = h.ownerToken(auth.RoleOwner)
	h.webOwner = h.ownerToken(auth.RoleCenterAdmin)
	return h
}

func (h *rolesHarness) newBranch(name string, main bool) int64 {
	h.t.Helper()
	var id int64
	if err := h.db.Raw(`INSERT INTO branches (center_id, name, is_main) VALUES (?, ?, ?) RETURNING id`, h.center, name, main).Row().Scan(&id); err != nil {
		h.t.Fatalf("branch: %v", err)
	}
	return id
}

func (h *rolesHarness) staffToken(key, role string, branch *int64) string {
	h.t.Helper()
	var acc int64
	phone := "+99290" + strconv.FormatInt(time.Now().UnixNano()%1000000, 10) + key
	if err := h.db.Raw(`INSERT INTO accounts (phone, display_name) VALUES (?, ?) RETURNING id`, phone, key).Row().Scan(&acc); err != nil {
		h.t.Fatalf("account: %v", err)
	}
	if err := h.db.Exec(`INSERT INTO memberships (account_id, tenant_id, role, status, branch_id) VALUES (?, ?, ?, 'active', ?)`,
		acc, h.center, role, branch).Error; err != nil {
		h.t.Fatalf("membership: %v", err)
	}
	h.acc[key] = acc
	return h.issue(acc, role, key)
}

func (h *rolesHarness) issue(acc int64, role, name string) string {
	h.t.Helper()
	access, _, err := h.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: h.center, Role: role, Name: name, Phone: name})
	if err != nil {
		h.t.Fatalf("token: %v", err)
	}
	return access
}

func (h *rolesHarness) ownerToken(role string) string {
	h.t.Helper()
	tid := h.center
	access, _, err := h.tokens.Issue(auth.User{ID: 1, Login: "own-" + role, Role: role, Name: "Владелец", TenantID: &tid, Active: true})
	if err != nil {
		h.t.Fatalf("token: %v", err)
	}
	return access
}

func (h *rolesHarness) base() string { return "/centers/" + strconv.FormatInt(h.center, 10) }

// do выполняет запрос и возвращает код ответа и тело.
func (h *rolesHarness) do(token, method, path, body string) (int, []byte) {
	h.t.Helper()
	return h.doHdr(token, method, path, body, nil)
}

func (h *rolesHarness) doHdr(token, method, path, body string, hdr map[string]string) (int, []byte) {
	h.t.Helper()
	var r *http.Request
	if body == "" {
		r = httptest.NewRequest(method, path, nil)
	} else {
		r = httptest.NewRequest(method, path, strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
	}
	r.Header.Set("Authorization", "Bearer "+token)
	for k, v := range hdr {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	h.engine.ServeHTTP(w, r)
	return w.Code, w.Body.Bytes()
}

// decode разбирает тело ответа (поле data либо корень) в v.
func decodeBody(t *testing.T, raw []byte, v any) {
	t.Helper()
	if err := json.Unmarshal(raw, v); err != nil {
		t.Fatalf("json: %v (%s)", err, string(raw))
	}
}
