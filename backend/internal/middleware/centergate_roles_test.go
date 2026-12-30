package middleware_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/middleware"
)

// BR-034: при истёкшей подписке раздел «Баланс и счета» закрывает прочие маршруты для всех ролей центра.
func TestRoles_SettlementOnlyGateAllCenterRoles(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, role := range []string{auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin, auth.RoleCashier} {
		r := gin.New()
		tenant := int64(7)
		r.Use(func(c *gin.Context) {
			c.Set("principal", &auth.Claims{Role: role, TenantID: &tenant})
			c.Next()
		})
		r.Use(middleware.CenterOwnerSettlementOnly(func(context.Context, int64) (bool, error) { return false, nil }))
		h := func(c *gin.Context) { c.Status(http.StatusOK) }
		r.GET("/centers/:id/profile", h)
		r.GET("/centers/:id/settlement", h)

		w := httptest.NewRecorder()
		r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/centers/7/profile", nil))
		if w.Code != http.StatusConflict {
			t.Errorf("%s: профиль при истёкшей подписке — 409, got %d", role, w.Code)
		}
		w = httptest.NewRecorder()
		r.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/centers/7/settlement", nil))
		if w.Code != http.StatusOK {
			t.Errorf("%s: settlement доступен, got %d", role, w.Code)
		}
	}
}
