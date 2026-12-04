package auth

import (
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/pkg/apierr"
)

func ctxWith(role string, tenant *int64) *gin.Context {
	gin.SetMode(gin.TestMode)
	c, _ := gin.CreateTestContext(httptest.NewRecorder())
	if role != "" {
		c.Set(principalKey, &Claims{Role: role, TenantID: tenant})
	}
	return c
}

func tid(v int64) *int64 { return &v }

func codeOf(t *testing.T, err error) string {
	t.Helper()
	ae, ok := err.(*apierr.Error)
	if !ok {
		t.Fatalf("ожидалась *apierr.Error, got %T: %v", err, err)
	}
	return ae.Code
}

func TestAuthorizeCenter(t *testing.T) {
	// SuperAdmin — любой центр, успех — литеральный nil.
	if err := AuthorizeCenter(ctxWith(RoleSuperAdmin, nil), 5); err != nil {
		t.Fatalf("SuperAdmin должен проходить к любому центру: %v", err)
	}
	// Админ своего центра — проходит.
	if err := AuthorizeCenter(ctxWith(RoleCenterAdmin, tid(5)), 5); err != nil {
		t.Fatalf("админ своего центра должен проходить: %v", err)
	}
	// Админ чужого центра — FORBIDDEN.
	if c := codeOf(t, AuthorizeCenter(ctxWith(RoleCenterAdmin, tid(9)), 5)); c != apierr.CodeForbidden {
		t.Fatalf("чужой центр — FORBIDDEN, got %s", c)
	}
	// Админ без привязки к центру — FORBIDDEN.
	if c := codeOf(t, AuthorizeCenter(ctxWith(RoleCenterAdmin, nil), 5)); c != apierr.CodeForbidden {
		t.Fatalf("админ без tenant — FORBIDDEN, got %s", c)
	}
	// Без токена — UNAUTHORIZED.
	if c := codeOf(t, AuthorizeCenter(ctxWith("", nil), 5)); c != apierr.CodeUnauthorized {
		t.Fatalf("без токена — UNAUTHORIZED, got %s", c)
	}
}
