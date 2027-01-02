package auth

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
)

func legacyToken(t *testing.T, secret, jti string) string {
	t.Helper()
	now := time.Now()
	c := Claims{UID: 1, Login: "a", Role: RoleSuperAdmin, RegisteredClaims: jwt.RegisteredClaims{
		Subject: "a", ID: jti, IssuedAt: jwt.NewNumericDate(now), ExpiresAt: jwt.NewNumericDate(now.Add(time.Hour)),
	}}
	s, err := jwt.NewWithClaims(jwt.SigningMethodHS256, c).SignedString([]byte(secret))
	if err != nil {
		t.Fatal(err)
	}
	return s
}

func doBearer(h http.Handler, path, token string) int {
	req := httptest.NewRequest(http.MethodGet, path, nil)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rr := httptest.NewRecorder()
	h.ServeHTTP(rr, req)
	return rr.Code
}

func TestMiddlewareTokenTypes(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ts := NewTokenService("secret", time.Minute, time.Hour)
	access, refresh, _ := ts.Issue(User{ID: 1, Login: "a", Role: RoleSuperAdmin})
	sel, _ := ts.IssueAccountSelect(5, "+992", "n")

	r := gin.New()
	r.GET("/protected", Middleware(ts), func(c *gin.Context) { c.Status(http.StatusOK) })
	r.GET("/select", MembershipMiddleware(ts), func(c *gin.Context) { c.Status(http.StatusOK) })

	tests := []struct {
		name  string
		path  string
		token string
		want  int
	}{
		{"access", "/protected", access, http.StatusOK},
		{"legacy access без typ", "/protected", legacyToken(t, "secret", "access"), http.StatusOK},
		{"refresh", "/protected", refresh, http.StatusUnauthorized},
		{"legacy refresh без typ", "/protected", legacyToken(t, "secret", "refresh"), http.StatusUnauthorized},
		{"select на обычном маршруте", "/protected", sel, http.StatusUnauthorized},
		{"без токена", "/protected", "", http.StatusUnauthorized},
		{"select на маршруте выбора", "/select", sel, http.StatusOK},
		{"access на маршруте выбора (смена центра в сессии)", "/select", access, http.StatusOK},
		{"refresh на маршруте выбора", "/select", refresh, http.StatusUnauthorized},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := doBearer(r, tt.path, tt.token); got != tt.want {
				t.Fatalf("status = %d, want %d", got, tt.want)
			}
		})
	}
}
