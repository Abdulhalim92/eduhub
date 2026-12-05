package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
)

// Блок E: вход по OTP возвращает членства не только ученику/родителю, но и сотруднику центра
// (teacher/admin) — авто-привязка по телефону, т.к. staff не хранит account_id.
func TestOtpLoginAutolinksStaff(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	const phone = "+992 90 555 02 22"
	if _, err := cab.AddStaff(ctx, actor(), center, cabinet.AddStaffRequest{
		Name: "Преподаватель Мобильный", Role: cabinet.RoleTeacher, Phone: phone, Login: "teach01",
	}); err != nil {
		t.Fatalf("добавление сотрудника: %v", err)
	}

	svc, sender := newIdentity(db)
	if err := svc.RequestOtp(ctx, phone); err != nil {
		t.Fatalf("запрос кода: %v", err)
	}
	code := sender.codes["+992905550222"]
	if code == "" {
		t.Fatal("код не отправлен")
	}

	res, err := svc.VerifyOtp(ctx, phone, code)
	if err != nil {
		t.Fatalf("проверка кода: %v", err)
	}
	// Единственное членство teacher → сразу сессия сотрудника выбранного центра.
	if res.Session == nil || res.Session.Role != cabinet.RoleTeacher || res.Session.TenantID != center {
		t.Fatalf("ожидалась сессия сотрудника (teacher) центра %d: %+v", center, res)
	}

	var accountID int64
	db.Raw("SELECT id FROM accounts WHERE regexp_replace(phone, '\\D', '', 'g') = ?", "992905550222").Scan(&accountID)
	if accountID == 0 {
		t.Fatal("аккаунт сотрудника должен быть создан")
	}
	var n int64
	db.Raw("SELECT count(*) FROM memberships WHERE account_id = ? AND tenant_id = ? AND role = 'teacher'", accountID, center).Scan(&n)
	if n != 1 {
		t.Fatalf("ожидалось одно членство teacher, got %d", n)
	}
}
