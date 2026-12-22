package integration_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

const teacherPhone = "+992 90 555 30 01"
const teacherE164 = "+992905553001"

// seedTeacher создаёт центр pro и преподавателя; возвращает центр и id сотрудника.
func seedTeacher(t *testing.T, db *gorm.DB, role, status string) (center, staffID int64) {
	t.Helper()
	seedProPlan(t, db)
	center = makeCenter(t, db, "pro", 0, 0, 1)
	if err := db.Raw(`INSERT INTO staff (center_id, name, role, phone, status, hired_at) VALUES (?, 'Преп', ?, ?, ?, now()) RETURNING id`,
		center, role, teacherPhone, status).Scan(&staffID).Error; err != nil {
		t.Fatal(err)
	}
	return center, staffID
}

func seedStaffCred(t *testing.T, db *gorm.DB, svc *auth.Service, staffID int64, login, password string, mustChange bool, issued time.Time) {
	t.Helper()
	hash, err := svc.HashPassword(password)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Exec(`INSERT INTO access_credentials (owner_kind, owner_id, login, password_hash, must_change, issued_at)
		VALUES ('staff', ?, ?, ?, ?, ?)`, staffID, login, hash, mustChange, issued).Error; err != nil {
		t.Fatal(err)
	}
}

func smsLogin(t *testing.T, db *gorm.DB) (auth.Claims, error) {
	t.Helper()
	svc, sender := newIdentity(db)
	ctx := context.Background()
	if err := svc.RequestOtp(ctx, teacherPhone); err != nil {
		t.Fatal(err)
	}
	res, err := svc.VerifyOtp(ctx, teacherPhone, sender.codes[teacherE164])
	if err != nil {
		return auth.Claims{}, err
	}
	if res.Session == nil {
		t.Fatalf("ожидалась сессия: %+v", res)
	}
	claims, verr := auth.NewTokenService("test-secret", time.Minute, time.Hour).VerifyAccess(res.Session.Token)
	if verr != nil {
		t.Fatal(verr)
	}
	return *claims, nil
}

func TestTeacherSMSLoginLinksStaffByPhone(t *testing.T) {
	db, _ := freshDB(t)
	_, staffID := seedTeacher(t, db, "teacher", "active")

	claims, err := smsLogin(t, db)
	if err != nil {
		t.Fatalf("вход преподавателя: %v", err)
	}
	if claims.Role != auth.RoleTeacher || claims.StaffID == nil || *claims.StaffID != staffID || claims.AccountID == nil {
		t.Fatalf("claims некорректны: %+v", claims)
	}
	var acc *int64
	db.Raw("SELECT account_id FROM staff WHERE id = ?", staffID).Scan(&acc)
	if acc == nil || *acc != *claims.AccountID {
		t.Fatalf("staff.account_id не привязан: %v", acc)
	}
	// Повторный вход — по account_id, даже если телефон в карточке сотрудника изменился.
	db.Exec("UPDATE staff SET phone = '+992 90 000 00 00' WHERE id = ?", staffID)
	claims2, err := smsLogin(t, db)
	if err != nil || claims2.StaffID == nil || *claims2.StaffID != staffID {
		t.Fatalf("повторный вход: %+v %v", claims2, err)
	}
}

func TestTeacherSMSLoginSuspendedAndDismissed(t *testing.T) {
	for _, tc := range []struct{ status, msg string }{
		{"suspended", auth.StaffSuspendedMessage},
		{"dismissed", ""},
	} {
		db, _ := freshDB(t)
		_, staffID := seedTeacher(t, db, "teacher", "active")
		if _, err := smsLogin(t, db); err != nil {
			t.Fatal(err)
		}
		db.Exec("UPDATE staff SET status = ? WHERE id = ?", tc.status, staffID)
		_, err := smsLogin(t, db)
		ae := asAPIError(t, err)
		if ae.Code != apierr.CodeForbidden || (tc.msg != "" && ae.Message != tc.msg) {
			t.Fatalf("%s: ожидался FORBIDDEN: %v", tc.status, err)
		}
	}
}

func TestStaffPasswordLogin(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	center, staffID := seedTeacher(t, db, "teacher", "active")
	seedStaffCred(t, db, svc, staffID, "teach.one", "Pass12345", false, time.Now())

	// Верный пароль, логин без учёта регистра.
	sess, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: " TEACH.One ", Password: "Pass12345"})
	if err != nil || sess.Token == "" || sess.Role != auth.RoleTeacher || sess.CenterID == nil || *sess.CenterID != center {
		t.Fatalf("вход: %+v %v", sess, err)
	}
	claims, err := auth.NewTokenService("test-secret", time.Minute, time.Hour).VerifyAccess(sess.Token)
	if err != nil || claims.StaffID == nil || *claims.StaffID != staffID || claims.AccountID != nil {
		t.Fatalf("claims: %+v %v", claims, err)
	}

	// Неверный пароль и неверный логин дают одинаковый ответ.
	_, e1 := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.one", Password: "bad"})
	_, e2 := svc.StaffLogin(ctx, auth.LoginRequest{Login: "nobody", Password: "bad"})
	a1, a2 := asAPIError(t, e1), asAPIError(t, e2)
	if a1.Code != apierr.CodeUnauthorized || a1.Code != a2.Code || a1.Message != a2.Message {
		t.Fatalf("ответы различаются: %v / %v", e1, e2)
	}

	// Refresh после приостановки отклоняется.
	db.Exec("UPDATE staff SET status = 'suspended' WHERE id = ?", staffID)
	if _, err := svc.Refresh(ctx, sess.RefreshToken); err == nil || asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("refresh приостановленного: %v", err)
	}
	_, err = svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.one", Password: "Pass12345"})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeForbidden || ae.Message != auth.StaffSuspendedMessage {
		t.Fatalf("вход приостановленного: %v", err)
	}
	db.Exec("UPDATE staff SET status = 'dismissed' WHERE id = ?", staffID)
	if _, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.one", Password: "Pass12345"}); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("вход уволенного: %v", err)
	}
}

func TestStaffPasswordLoginLockout(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	_, staffID := seedTeacher(t, db, "teacher", "active")
	seedStaffCred(t, db, svc, staffID, "teach.two", "Pass12345", false, time.Now())
	for i := 0; i < 5; i++ {
		if _, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.two", Password: "bad"}); asAPIError(t, err).Code != apierr.CodeUnauthorized {
			t.Fatalf("попытка %d: %v", i+1, err)
		}
	}
	if _, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.two", Password: "Pass12345"}); asAPIError(t, err).Code != apierr.CodeLocked {
		t.Fatalf("ожидался LOCKED: %v", err)
	}
}

func TestStaffPasswordLoginAdminForbidden(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	_, staffID := seedTeacher(t, db, "admin", "active")
	seedStaffCred(t, db, svc, staffID, "adm.one", "Pass12345", false, time.Now())
	_, err := svc.StaffLogin(context.Background(), auth.LoginRequest{Login: "adm.one", Password: "Pass12345"})
	if asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("admin должен получить FORBIDDEN: %v", err)
	}
}

func TestStaffTempPassword(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	ctx := context.Background()
	_, staffID := seedTeacher(t, db, "teacher", "active")
	seedStaffCred(t, db, svc, staffID, "teach.tmp", "Temp12345", true, time.Now())

	sess, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.tmp", Password: "Temp12345"})
	if err != nil || !sess.MustChange || sess.Token != "" || sess.RefreshToken != "" {
		t.Fatalf("до смены пароля сессии быть не должно: %+v %v", sess, err)
	}
	for _, np := range []string{"short1", "onlyletters", "12345678", "Temp12345"} {
		_, err := svc.StaffChangePassword(ctx, auth.ChangePasswordRequest{Login: "teach.tmp", Password: "Temp12345", NewPassword: np})
		if asAPIError(t, err).Code != apierr.CodeValidation {
			t.Fatalf("пароль %q должен быть отклонён: %v", np, err)
		}
	}
	sess, err = svc.StaffChangePassword(ctx, auth.ChangePasswordRequest{Login: "teach.tmp", Password: "Temp12345", NewPassword: "NewPass123"})
	if err != nil || sess.Token == "" || sess.MustChange {
		t.Fatalf("смена пароля: %+v %v", sess, err)
	}
	if _, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.tmp", Password: "Temp12345"}); err == nil {
		t.Fatal("старый пароль не должен работать")
	}
	if sess, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.tmp", Password: "NewPass123"}); err != nil || sess.Token == "" || sess.MustChange {
		t.Fatalf("вход новым паролем: %+v %v", sess, err)
	}
	var n int
	db.Raw("SELECT count(*) FROM audit_log WHERE action = 'auth.password_changed' AND entity_type = 'staff' AND coalesce(reason,'') NOT LIKE '%Pass%'").Scan(&n)
	if n != 1 {
		t.Fatalf("ожидалась одна запись аудита без пароля, got %d", n)
	}
}

func TestStaffTempPasswordExpired(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	_, staffID := seedTeacher(t, db, "teacher", "active")
	seedStaffCred(t, db, svc, staffID, "teach.old", "Temp12345", true, time.Now().Add(-25*time.Hour))
	ctx := context.Background()
	if _, err := svc.StaffLogin(ctx, auth.LoginRequest{Login: "teach.old", Password: "Temp12345"}); err == nil || asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("истёкший временный пароль: %v", err)
	}
	if _, err := svc.StaffChangePassword(ctx, auth.ChangePasswordRequest{Login: "teach.old", Password: "Temp12345", NewPassword: "NewPass123"}); err == nil {
		t.Fatal("смена по истёкшему паролю должна быть отклонена")
	}
}

func TestTeacherTokenPassesRequireRole(t *testing.T) {
	db, _ := freshDB(t)
	svc := newAuth(db)
	_, staffID := seedTeacher(t, db, "teacher", "active")
	seedStaffCred(t, db, svc, staffID, "teach.rbac", "Pass12345", false, time.Now())
	sess, err := svc.StaffLogin(context.Background(), auth.LoginRequest{Login: "teach.rbac", Password: "Pass12345"})
	if err != nil {
		t.Fatal(err)
	}
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.GET("/t", auth.Middleware(auth.NewTokenService("test-secret", time.Minute, time.Hour)), auth.RequireRole(auth.RoleTeacher),
		func(c *gin.Context) { c.Status(http.StatusNoContent) })
	req := httptest.NewRequest(http.MethodGet, "/t", nil)
	req.Header.Set("Authorization", "Bearer "+sess.Token)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	if w.Code != http.StatusNoContent {
		t.Fatalf("статус %d: %s", w.Code, w.Body.String())
	}
}
