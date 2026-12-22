package auth

import (
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/line/eduhub-backend/pkg/apierr"
)

func TestTokensHaveUniqueJTIAndTyp(t *testing.T) {
	ts := NewTokenService("secret", time.Minute, time.Hour)
	_, r1, _ := ts.Issue(User{ID: 1, Login: "a", Role: RoleSuperAdmin})
	a2, r2, _ := ts.Issue(User{ID: 1, Login: "a", Role: RoleSuperAdmin})
	c1, err := ts.Verify(r1)
	if err != nil {
		t.Fatal(err)
	}
	c2, _ := ts.Verify(r2)
	ca, _ := ts.Verify(a2)
	if c1.ID == "" || c1.ID == c2.ID || c1.ID == ca.ID {
		t.Fatalf("jti должен быть уникальным: %q %q %q", c1.ID, c2.ID, ca.ID)
	}
	if c1.Typ != "refresh" || ca.Typ != "access" {
		t.Fatalf("typ не проставлен: %q %q", c1.Typ, ca.Typ)
	}
	sel, _ := ts.IssueAccountSelect(5, "+992", "n")
	cs, _ := ts.Verify(sel)
	if cs.Typ != "select" {
		t.Fatalf("typ select: %q", cs.Typ)
	}
}

func TestReissueLegacyRefreshWithoutTyp(t *testing.T) {
	ts := NewTokenService("secret", time.Minute, time.Hour)
	now := time.Now()
	legacy := Claims{UID: 1, Login: "a", Role: RoleSuperAdmin, RegisteredClaims: jwt.RegisteredClaims{
		Subject: "a", ID: "refresh", IssuedAt: jwt.NewNumericDate(now), ExpiresAt: jwt.NewNumericDate(now.Add(time.Hour)),
	}}
	s, err := jwt.NewWithClaims(jwt.SigningMethodHS256, legacy).SignedString([]byte("secret"))
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := ts.ReissueFromRefresh(s); err != nil {
		t.Fatalf("старый refresh без typ должен обмениваться: %v", err)
	}
}

func TestValidateNewPassword(t *testing.T) {
	if err := validateNewPassword("short1", "old"); err == nil {
		t.Fatal("пароль короче 8 символов должен отклоняться")
	}
	if err := validateNewPassword("letters-only", "old"); err == nil {
		t.Fatal("пароль без цифры должен отклоняться")
	}
	if err := validateNewPassword("12345678", "old"); err == nil {
		t.Fatal("пароль без буквы должен отклоняться")
	}
	if err := validateNewPassword("paS1sword", "paS1sword"); err == nil {
		t.Fatal("новый пароль не должен совпадать с текущим")
	}
	if err := validateNewPassword("newPass123", "oldPass123"); err != nil {
		t.Fatalf("корректный пароль не должен отклоняться: %v", err)
	}
	// Кириллица тоже считается буквой (контракт допускает А-Яа-я).
	if err := validateNewPassword("пароль12", "старый"); err != nil {
		t.Fatalf("кириллический пароль с цифрой допустим: %v", err)
	}
}

func TestNormalizeLogin(t *testing.T) {
	if normalizeLogin("  ADMIN ") != "admin" {
		t.Fatal("логин должен обрезаться и приводиться к нижнему регистру")
	}
}

func TestTokenRoundTrip(t *testing.T) {
	ts := NewTokenService("secret", time.Minute, time.Hour)
	tid := int64(42)
	access, refresh, err := ts.Issue(User{ID: 1, Login: "admin", Role: RoleSuperAdmin, Name: "Алексей К.", TenantID: &tid})
	if err != nil {
		t.Fatal(err)
	}
	claims, err := ts.Verify(access)
	if err != nil {
		t.Fatalf("валидный токен должен проходить проверку: %v", err)
	}
	if claims.Login != "admin" || claims.Role != RoleSuperAdmin || claims.UID != 1 {
		t.Fatalf("claims не совпадают: %+v", claims)
	}
	if claims.TenantID == nil || *claims.TenantID != 42 {
		t.Fatal("tenant_id должен сохраняться в токене")
	}
	if _, err := ts.Verify(refresh); err != nil {
		t.Fatalf("refresh-токен подписан тем же секретом: %v", err)
	}
}

func TestVerifyRejectsTampered(t *testing.T) {
	ts := NewTokenService("secret", time.Minute, time.Hour)
	other := NewTokenService("другой-секрет", time.Minute, time.Hour)
	access, _, _ := ts.Issue(User{ID: 1, Login: "admin", Role: RoleSuperAdmin})
	_, err := other.Verify(access)
	if err == nil {
		t.Fatal("токен, подписанный другим секретом, должен отклоняться")
	}
	var ae *apierr.Error
	if !asAPIErr(err, &ae) || ae.Code != apierr.CodeUnauthorized {
		t.Fatalf("ожидался UNAUTHORIZED, got %v", err)
	}
}

func TestReissueFromRefresh(t *testing.T) {
	ts := NewTokenService("secret", time.Minute, time.Hour)
	tid := int64(42)
	_, refresh, err := ts.Issue(User{ID: 1, Login: "admin", Role: RoleSuperAdmin, Name: "Алексей К.", TenantID: &tid})
	if err != nil {
		t.Fatal(err)
	}
	access2, refresh2, err := ts.ReissueFromRefresh(refresh)
	if err != nil {
		t.Fatalf("обмен refresh-токена должен проходить: %v", err)
	}
	if access2 == "" || refresh2 == "" {
		t.Fatal("должна выпускаться новая пара токенов")
	}
	claims, err := ts.Verify(access2)
	if err != nil {
		t.Fatalf("новый access-токен должен быть валиден: %v", err)
	}
	if claims.Role != RoleSuperAdmin || claims.UID != 1 || claims.TenantID == nil || *claims.TenantID != 42 {
		t.Fatalf("claims должны сохраняться: %+v", claims)
	}
	// Access-токен не принимается как refresh.
	access, _, _ := ts.Issue(User{ID: 1, Login: "admin", Role: RoleSuperAdmin})
	if _, _, err := ts.ReissueFromRefresh(access); err == nil {
		t.Fatal("access-токен не должен обмениваться как refresh")
	}
	// Мусор отклоняется.
	if _, _, err := ts.ReissueFromRefresh("not-a-token"); err == nil {
		t.Fatal("некорректный токен должен отклоняться")
	}
}

func asAPIErr(err error, target **apierr.Error) bool {
	if ae, ok := err.(*apierr.Error); ok {
		*target = ae
		return true
	}
	return false
}
