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

// buildGateEngine собирает движок с внедрённым принципалом и гейтом записи; обработчик отвечает 200.
func buildGateEngine(role string, writable bool) *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	tenant := int64(7)
	// Имитируем auth.Middleware: кладём принципала напрямую (ключ контекста auth — "principal").
	r.Use(func(c *gin.Context) {
		if role != "" {
			c.Set("principal", &auth.Claims{Role: role, TenantID: &tenant})
		}
		c.Next()
	})
	r.Use(middleware.CenterWritable(func(context.Context, int64) (bool, error) { return writable, nil }))
	h := func(c *gin.Context) { c.JSON(http.StatusOK, gin.H{"ok": true}) }
	r.POST("/centers/:id/staff", h)
	r.GET("/centers/:id/staff", h)
	r.POST("/courses/:id", h)   // не center-scoped (курс) — гейт не вмешивается
	r.POST("/me/nps", h)        // кабинет ученика: центр — из членства токена
	r.POST("/me/tests/:tid", h) // кабинет ученика
	return r
}

func do(r *gin.Engine, method, path string) int {
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(method, path, nil))
	return w.Code
}

func TestCenterWritableGate(t *testing.T) {
	cases := []struct {
		name            string
		role            string
		writable        bool
		method, path    string
		wantStatusCode  int
	}{
		{"запись в доступный центр проходит", auth.RoleCenterAdmin, true, http.MethodPost, "/centers/5/staff", http.StatusOK},
		{"запись в недоступный центр — 409", auth.RoleCenterAdmin, false, http.MethodPost, "/centers/5/staff", http.StatusConflict},
		{"чтение недоступного центра проходит", auth.RoleCenterAdmin, false, http.MethodGet, "/centers/5/staff", http.StatusOK},
		{"SuperAdmin не ограничен подпиской", auth.RoleSuperAdmin, false, http.MethodPost, "/centers/5/staff", http.StatusOK},
		{"не center-scoped маршрут не затронут", auth.RoleCenterAdmin, false, http.MethodPost, "/courses/5", http.StatusOK},
		{"/me-запись в недоступный центр — 409", auth.RoleStudent, false, http.MethodPost, "/me/nps", http.StatusConflict},
		{"/me-запись в доступный центр проходит", auth.RoleStudent, true, http.MethodPost, "/me/nps", http.StatusOK},
	}
	for _, c := range cases {
		r := buildGateEngine(c.role, c.writable)
		if got := do(r, c.method, c.path); got != c.wantStatusCode {
			t.Errorf("%s: статус %d, ожидался %d", c.name, got, c.wantStatusCode)
		}
	}
}
