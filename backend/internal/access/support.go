package access

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// platformCenterRoutes — маршруты /centers/:id, которые принадлежат платформе (реестр центров, тариф,
// баланс на платформе, интеграции), а не кабинету центра. На них SuperAdmin работает без режима поддержки.
// Новый платформенный маршрут под /centers/:id нужно добавить сюда; иначе SuperAdmin получит его только
// в режиме поддержки и только на чтение.
var platformCenterRoutes = map[string]bool{
	"GET /centers/:id":                    true,
	"POST /centers/:id/admin-access":      true,
	"POST /centers/:id/contact":           true,
	"PUT /centers/:id/manager":            true,
	"POST /centers/:id/status":            true,
	"POST /centers/:id/invoice":           true,
	"GET /centers/:id/plan-change":        true,
	"POST /centers/:id/plan-change":       true,
	"POST /centers/:id/balance/reverse":   true,
	"POST /centers/:id/balance/top-up":    true,
	"GET /centers/:id/finance":            true,
	"PUT /centers/:id/overdraft":          true,
	"GET /centers/:id/integrations":       true,
	"PUT /centers/:id/integrations/:kind": true,
}

// financePrefixes — финансы центра (BR-022): прайс начислений, платежи, касса, расходы, зарплата, скидки,
// отчёты, баллы как оплата, эквайринг, взаиморасчёты кабинета с платформой. В режиме поддержки закрыты
// даже на чтение.
var financePrefixes = []string{
	"/centers/:id/cash/", "/centers/:id/payments", "/centers/:id/charges", "/centers/:id/expenses",
	"/centers/:id/salary/", "/centers/:id/reports/", "/centers/:id/discount-rules", "/centers/:id/discount-assignments",
	"/centers/:id/students/:sid/discounts", "/centers/:id/students/:sid/family-discounts",
	"/centers/:id/students/:sid/transfer-debt", "/centers/:id/points/", "/centers/:id/acquiring/",
	"/centers/:id/settlement", "/centers/:id/invoices/", "/centers/:id/topup-request", "/centers/:id/transfer-requests",
}

// PlatformCenterRoutes — копия списка платформенных маршрутов (для теста полноты).
func PlatformCenterRoutes() []string {
	out := make([]string, 0, len(platformCenterRoutes))
	for k := range platformCenterRoutes {
		out = append(out, k)
	}
	return out
}

// IsPlatformCenterRoute — маршрут /centers/:id относится к платформе, а не к кабинету центра.
func IsPlatformCenterRoute(method, fullPath string) bool {
	return platformCenterRoutes[method+" "+fullPath]
}

// IsFinanceRoute — маршрут кабинета относится к финансам центра (BR-022).
func IsFinanceRoute(fullPath string) bool {
	for _, p := range financePrefixes {
		if strings.HasPrefix(fullPath, p) {
			return true
		}
	}
	return false
}

// SupportGate — режим поддержки (PLT-CTR-050, BR-022) для SuperAdmin в кабинете центра:
//   - без активной сессии поддержки этого центра — 403;
//   - только чтение: любой метод, кроме GET и HEAD, — 403;
//   - финансы центра закрыты даже на чтение — 403.
//
// Платформенные маршруты /centers/:id и все остальные роли не затрагиваются. now — серверное время.
func SupportGate(db *gorm.DB, now func() time.Time) gin.HandlerFunc {
	return func(c *gin.Context) {
		full := c.FullPath()
		if !strings.HasPrefix(full, "/centers/:id") || IsPlatformCenterRoute(c.Request.Method, full) {
			c.Next()
			return
		}
		p, ok := auth.Principal(c)
		if !ok || p.Role != auth.RoleSuperAdmin {
			c.Next()
			return
		}
		centerID, err := strconv.ParseInt(c.Param("id"), 10, 64)
		if err != nil {
			c.Next() // разбор :id и ответ 400 — у обработчика маршрута
			return
		}
		var active int64
		if err := db.WithContext(c.Request.Context()).Raw(
			`SELECT count(*) FROM support_sessions WHERE user_id = ? AND center_id = ? AND expires_at > ?`,
			p.UID, centerID, now()).Scan(&active).Error; err != nil {
			httpx.Fail(c, err)
			c.Abort()
			return
		}
		switch {
		case active == 0:
			httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Войдите в режим поддержки этого центра"))
		case c.Request.Method != http.MethodGet && c.Request.Method != http.MethodHead:
			httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Режим поддержки: только просмотр, изменения недоступны"))
		case IsFinanceRoute(full):
			httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Финансы центра недоступны в режиме поддержки"))
		default:
			c.Next()
			return
		}
		c.Abort()
	}
}
