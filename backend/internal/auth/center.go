package auth

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/pkg/apierr"
)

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
	if p.Role == RoleCenterAdmin && p.TenantID != nil && *p.TenantID == centerID {
		return nil
	}
	return apierr.New(apierr.CodeForbidden, "Нет доступа к этому центру")
}
