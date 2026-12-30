package integration_test

import (
	"net/http"
	"strconv"
	"testing"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/auth"
)

// superToken — токен SuperAdmin (веб-вход платформы).
func (h *rolesHarness) superToken(uid int64) string {
	h.t.Helper()
	ensureSuperUser(h.t, h.db, uid)
	access, _, err := h.tokens.Issue(auth.User{ID: uid, Login: "root" + strconv.FormatInt(uid, 10), Role: auth.RoleSuperAdmin, Name: "Root", Active: true})
	if err != nil {
		h.t.Fatalf("token: %v", err)
	}
	return access
}

func (h *rolesHarness) enterSupport(token string, center int64) int {
	h.t.Helper()
	code, _ := h.do(token, http.MethodPost, "/support/sessions", `{"centerId":`+strconv.FormatInt(center, 10)+`,"reason":"диагностика расписания"}`)
	return code
}

// PLT-CTR-050: без активной сессии поддержки SuperAdmin в кабинет центра не входит; платформенные маршруты центра доступны.
func TestPLTCTR050_CabinetRequiresSupportSession(t *testing.T) {
	h := newRolesHarness(t)
	super := h.superToken(1)
	if code, _ := h.do(super, http.MethodGet, h.base()+"/groups", ""); code != http.StatusForbidden {
		t.Fatalf("кабинет без сессии поддержки: ждали 403, получили %d", code)
	}
	if code, _ := h.do(super, http.MethodGet, h.base(), ""); code != http.StatusOK {
		t.Fatalf("платформенная карточка центра: ждали 200, получили %d", code)
	}
	if code := h.enterSupport(super, h.center); code != http.StatusOK {
		t.Fatalf("вход в режим поддержки: %d", code)
	}
	if code, _ := h.do(super, http.MethodGet, h.base()+"/groups", ""); code != http.StatusOK {
		t.Fatalf("кабинет в режиме поддержки (чтение): ждали 200, получили %d", code)
	}
}

// PLT-CTR-050: режим поддержки — только чтение; изменения отклоняются.
func TestPLTCTR050_SupportIsReadOnly(t *testing.T) {
	h := newRolesHarness(t)
	super := h.superToken(1)
	if code := h.enterSupport(super, h.center); code != http.StatusOK {
		t.Fatalf("вход в режим поддержки: %d", code)
	}
	code, _ := h.do(super, http.MethodPost, h.base()+"/groups", `{"name":"Новая","branch":"Филиал А"}`)
	if code != http.StatusForbidden {
		t.Fatalf("создание группы в режиме поддержки: ждали 403, получили %d", code)
	}
}

// BR-022: финансы центра в режиме поддержки недоступны даже на чтение.
func TestBR022_SupportCannotReadFinance(t *testing.T) {
	h := newRolesHarness(t)
	super := h.superToken(1)
	if code := h.enterSupport(super, h.center); code != http.StatusOK {
		t.Fatalf("вход в режим поддержки: %d", code)
	}
	for _, p := range []string{"/payments", "/charges", "/expenses", "/salary/accruals", "/reports/debtors", "/cash/settings", "/discount-rules", "/transfer-requests"} {
		if code, _ := h.do(super, http.MethodGet, h.base()+p, ""); code != http.StatusForbidden {
			t.Fatalf("GET %s в режиме поддержки: ждали 403, получили %d", p, code)
		}
	}
}

// PLT-CTR-050: сессия действует 30 минут и только для своего центра.
func TestPLTCTR050_SessionExpiresAndIsPerCenter(t *testing.T) {
	h := newRolesHarness(t)
	super := h.superToken(1)
	other := makeCenter(t, h.db, "pro", 0, 0, 0)
	if code := h.enterSupport(super, h.center); code != http.StatusOK {
		t.Fatalf("вход в режим поддержки: %d", code)
	}
	if code, _ := h.do(super, http.MethodGet, "/centers/"+strconv.FormatInt(other, 10)+"/groups", ""); code != http.StatusForbidden {
		t.Fatalf("другой центр без своей сессии: ждали 403, получили %d", code)
	}
	if err := h.db.Exec(`UPDATE support_sessions SET created_at = now() - interval '31 minutes', expires_at = now() - interval '1 minute' WHERE center_id = ?`, h.center).Error; err != nil {
		t.Fatalf("истечение сессии: %v", err)
	}
	if code, _ := h.do(super, http.MethodGet, h.base()+"/groups", ""); code != http.StatusForbidden {
		t.Fatalf("истёкшая сессия: ждали 403, получили %d", code)
	}
}

// PLT-CTR-050: каждый маршрут из списка платформенных существует в роутере (список не устаревает молча).
func TestPLTCTR050_PlatformRoutesExist(t *testing.T) {
	h := newRolesHarness(t)
	have := map[string]bool{}
	for _, r := range h.engine.Routes() {
		have[r.Method+" "+r.Path] = true
	}
	for _, k := range access.PlatformCenterRoutes() {
		if !have[k] {
			t.Errorf("платформенный маршрут %q не зарегистрирован", k)
		}
	}
}
