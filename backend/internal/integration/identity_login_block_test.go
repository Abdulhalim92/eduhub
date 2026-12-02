package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// setCenterState задаёт статус платформы и состояние подписки центра (для login-block, BR-034).
func setCenterState(t *testing.T, db *gorm.DB, center int64, status, sub string) {
	t.Helper()
	if err := db.Exec("UPDATE centers SET status = ?, subscription_state = ? WHERE id = ?", status, sub, center).Error; err != nil {
		t.Fatalf("set center state: %v", err)
	}
}

// loginOtp выполняет вход по OTP для телефона и возвращает результат (норм. телефон — без пробелов).
func loginOtp(t *testing.T, svc *identity.Service, sender *captureSender, phone, norm string) (identity.VerifyResult, error) {
	t.Helper()
	ctx := context.Background()
	if err := svc.RequestOtp(ctx, phone); err != nil {
		t.Fatalf("запрос кода: %v", err)
	}
	code := sender.codes[norm]
	if code == "" {
		t.Fatalf("код не отправлен для %s", norm)
	}
	return svc.VerifyOtp(ctx, phone, code)
}

// TestBR_034_StudentLoginBlockedWhenSuspended — ученик истёкшего центра (suspended) не входит.
func TestBR_034_StudentLoginBlockedWhenSuspended(t *testing.T) {
	db, _ := freshDB(t)
	const phone, norm = "+992 90 555 10 01", "+992905551001"
	center, _ := studentWithPhone(t, db, phone)
	setCenterState(t, db, center, "active", "suspended")
	svc, sender := newIdentity(db)

	if _, err := loginOtp(t, svc, sender, phone, norm); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("ученик истёкшего центра не должен входить, got %v", err)
	}
}

// TestBR_034_StudentLoginBlockedWhenPlatformBlocked — ученик платформенно заблокированного центра не входит.
func TestBR_034_StudentLoginBlockedWhenPlatformBlocked(t *testing.T) {
	db, _ := freshDB(t)
	const phone, norm = "+992 90 555 10 02", "+992905551002"
	center, _ := studentWithPhone(t, db, phone)
	setCenterState(t, db, center, "blocked", "active")
	svc, sender := newIdentity(db)

	if _, err := loginOtp(t, svc, sender, phone, norm); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("ученик заблокированного центра не должен входить, got %v", err)
	}
}

// TestBR_034_ReadOnlyLoginAllowed — режим «только чтение» вход не блокирует (запись уже ограничена кассой).
func TestBR_034_ReadOnlyLoginAllowed(t *testing.T) {
	db, _ := freshDB(t)
	const phone, norm = "+992 90 555 10 03", "+992905551003"
	center, studentID := studentWithPhone(t, db, phone)
	setCenterState(t, db, center, "active", "read_only")
	svc, sender := newIdentity(db)

	res, err := loginOtp(t, svc, sender, phone, norm)
	if err != nil || res.Session == nil || res.Session.StudentID == nil || *res.Session.StudentID != studentID {
		t.Fatalf("в режиме «только чтение» ученик должен входить: %+v / %v", res, err)
	}
}

// TestBR_034_OwnerLoginAllowedWhenSuspended — владелец (center_admin) истёкшего центра входит (A12 —
// чтобы оплатить счёт), в отличие от ученика/родителя.
func TestBR_034_OwnerLoginAllowedWhenSuspended(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	setCenterState(t, db, center, "active", "suspended")

	const phone, norm = "+992 90 555 10 09", "+992905551009"
	now := time.Now().UTC()
	mustExec(t, db, &identity.Account{Phone: norm, DisplayName: "Владелец", Locale: "ru", Status: identity.AccountActive, CreatedAt: now, UpdatedAt: now})
	var accID int64
	db.Raw("SELECT id FROM accounts WHERE phone = ?", norm).Scan(&accID)
	mustExec(t, db, &identity.Membership{AccountID: accID, TenantID: center, Role: "owner", Status: identity.MembershipActive, CreatedBy: "test", CreatedAt: now})

	svc, sender := newIdentity(db)
	res, err := loginOtp(t, svc, sender, phone, norm)
	if err != nil || res.Session == nil || res.Session.Role != "owner" {
		t.Fatalf("владелец истёкшего центра должен входить (A12): %+v / %v", res, err)
	}
}
