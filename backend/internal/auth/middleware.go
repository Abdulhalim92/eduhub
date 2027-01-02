package auth

import (
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// principalKey — ключ claims в gin-контексте.
const principalKey = "principal"

// Middleware проверяет Bearer-токен и кладёт claims в контекст; принимает только access-токены.
func Middleware(tokens *TokenService) gin.HandlerFunc {
	return bearer(tokens.VerifyAccess)
}

// MembershipMiddleware — для POST /auth/membership: токен выбора членства после входа по коду или access-токен открытой
// сессии (смена центра и роли без нового кода, SYS-ACC-030). Refresh-токен не принимается; права на выбранное членство
// проверяет сервис по членствам аккаунта, поэтому access-токен без аккаунта (вход по логину) дальше не пройдёт.
func MembershipMiddleware(tokens *TokenService) gin.HandlerFunc {
	return bearer(func(token string) (*Claims, error) {
		if claims, err := tokens.VerifySelect(token); err == nil {
			return claims, nil
		}
		return tokens.VerifyAccess(token)
	})
}

func bearer(verify func(string) (*Claims, error)) gin.HandlerFunc {
	return func(c *gin.Context) {
		header := c.GetHeader("Authorization")
		if !strings.HasPrefix(header, "Bearer ") {
			httpx.Fail(c, apierr.New(apierr.CodeUnauthorized, "Требуется авторизация"))
			c.Abort()
			return
		}
		claims, err := verify(strings.TrimPrefix(header, "Bearer "))
		if err != nil {
			httpx.Fail(c, err)
			c.Abort()
			return
		}
		c.Set(principalKey, claims)
		// Центр из токена (сотрудник, ученик, родитель с выбранным центром) — центр записей аудита запроса (BR-060).
		if claims.TenantID != nil {
			c.Request = c.Request.WithContext(audit.WithCenter(c.Request.Context(), *claims.TenantID))
		}
		c.Next()
	}
}

// RequireRole пропускает только перечисленные роли (RBAC, security.md).
func RequireRole(roles ...string) gin.HandlerFunc {
	allowed := make(map[string]bool, len(roles))
	for _, r := range roles {
		allowed[r] = true
	}
	return func(c *gin.Context) {
		p, ok := Principal(c)
		if !ok || !allowed[p.Role] {
			httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Недостаточно прав"))
			c.Abort()
			return
		}
		c.Next()
	}
}

// Principal возвращает claims текущего запроса.
func Principal(c *gin.Context) (*Claims, bool) {
	v, ok := c.Get(principalKey)
	if !ok {
		return nil, false
	}
	claims, ok := v.(*Claims)
	return claims, ok
}

// ActorFrom строит актора аудита из claims и метаданных запроса (IP, устройство).
func ActorFrom(c *gin.Context) audit.Actor {
	a := audit.Actor{
		IP:     c.ClientIP(),
		Device: c.Request.UserAgent(),
	}
	if p, ok := Principal(c); ok {
		a.Name = p.Name
		a.Role = RoleLabel(p.Role)
		a.UID = p.UID
	}
	return a
}
