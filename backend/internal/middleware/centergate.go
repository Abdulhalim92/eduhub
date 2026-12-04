package middleware

import (
	"context"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// CenterWritable — общий гейт записи центра (BR-034, BR-012). Для мутирующих запросов проверяет, что
// центр доступен для изменений: истёкшая подписка (read_only, suspended) или платформенная блокировка
// закрывают запись. SuperAdmin не ограничен (платформа действует над арендатором: выставляет счёт,
// блокирует/разблокирует). Чтение (GET/HEAD/OPTIONS) не ограничивается. Центр определяется: для
// /centers/:id/... — из пути; для /me/... (кабинет ученика/родителя) — из рабочего членства токена
// (principal.TenantID). writable возвращает доступность центра по его id.
func CenterWritable(writable func(ctx context.Context, centerID int64) (bool, error)) gin.HandlerFunc {
	return func(c *gin.Context) {
		if isSafeMethod(c.Request.Method) {
			c.Next()
			return
		}
		p, ok := auth.Principal(c)
		if !ok {
			c.Next() // авторизацию обеспечивает отдельный middleware
			return
		}
		if p.Role == auth.RoleSuperAdmin {
			c.Next() // платформа не ограничена подпиской арендатора
			return
		}
		centerID, ok := gateCenterID(c, p)
		if !ok {
			c.Next() // маршрут не привязан к центру — гейт не вмешивается
			return
		}
		allowed, err := writable(c.Request.Context(), centerID)
		if err != nil {
			httpx.Fail(c, apierr.New(apierr.CodeInternal, "Не удалось проверить состояние центра"))
			c.Abort()
			return
		}
		if !allowed {
			httpx.Fail(c, apierr.Conflict("Центр недоступен для изменений: подписка истекла или центр заблокирован"))
			c.Abort()
			return
		}
		c.Next()
	}
}

// gateCenterID определяет центр для гейта: из пути /centers/:id или из членства токена для /me/....
// Прочие маршруты (например, /courses/:id, где :id — курс) не привязаны к центру гейта.
func gateCenterID(c *gin.Context, p *auth.Claims) (int64, bool) {
	switch {
	case strings.HasPrefix(c.FullPath(), "/centers/:id"):
		id, err := strconv.ParseInt(c.Param("id"), 10, 64)
		if err != nil {
			return 0, false
		}
		return id, true
	case strings.HasPrefix(c.FullPath(), "/me/"):
		if p.TenantID == nil {
			return 0, false
		}
		return *p.TenantID, true
	default:
		return 0, false
	}
}

func isSafeMethod(m string) bool {
	return m == http.MethodGet || m == http.MethodHead || m == http.MethodOptions
}
