package auth

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// CenterParam — центр из параметра пути :id с проверкой доступа (AuthorizeCenter); при ошибке отвечает
// клиенту (400 — некорректный id, 401/403 — нет доступа) и возвращает false. Для хендлеров маршрутов центра.
func CenterParam(c *gin.Context) (int64, bool) {
	id, ok := httpx.IDParam(c, "id")
	if !ok {
		return 0, false
	}
	if err := AuthorizeCenter(c, id); err != nil {
		httpx.Fail(c, err)
		return 0, false
	}
	return id, true
}

// AuthorizeCenter — единственный источник правила доступа к центру (BR-022, NFR-SEC-010):
// SuperAdmin видит любой центр (режим поддержки), администратор центра — только свой.
// Возвращает nil, если доступ разрешён (литеральный nil — без ловушки типизированного
// nil-интерфейса у вызывающих в error-стиле). Актор без учётной записи не проходит.
func AuthorizeCenter(c *gin.Context, centerID int64) error {
	p, ok := Principal(c)
	if !ok {
		return apierr.New(apierr.CodeUnauthorized, "Требуется авторизация")
	}
	if p.Role == RoleSuperAdmin {
		return nil
	}
	if IsCenterStaffRole(p.Role) && p.TenantID != nil && *p.TenantID == centerID {
		return nil
	}
	return apierr.New(apierr.CodeForbidden, "Нет доступа к этому центру")
}
