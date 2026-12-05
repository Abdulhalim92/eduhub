package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/identity"
)

// TestChildSelfLoginAgeGate — возрастной гейт самостоятельного входа ребёнка (Q-037, BR-036): при
// OTP-входе ребёнку младше child_self_login_age (по умолчанию 8) членство student не создаётся; ребёнку
// не младше порога — сессия ученика выдаётся.
func TestChildSelfLoginAgeGate(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc, sender := newIdentity(db)
	ctx := context.Background()

	add := func(name, phone, login, birth string) {
		b := birth
		if _, err := cab.AddStudent(ctx, actor(), center, cabinet.AddStudentRequest{Name: name, Phone: phone, Login: login, BirthDate: &b}); err != nil {
			t.Fatalf("добавление ученика %s: %v", name, err)
		}
	}
	login := func(phone, key string) identity.VerifyResult {
		if err := svc.RequestOtp(ctx, phone); err != nil {
			t.Fatalf("запрос кода: %v", err)
		}
		code := sender.codes[key]
		if code == "" {
			t.Fatalf("код не отправлен на %s", key)
		}
		res, err := svc.VerifyOtp(ctx, phone, code)
		if err != nil {
			t.Fatalf("проверка кода: %v", err)
		}
		return res
	}

	// Младше порога (8): самостоятельное членство student не создаётся.
	add("Малыш", "+992 90 555 00 10", "young01", "2021-06-01")
	young := login("+992 90 555 00 10", "+992905550010")
	if young.Session != nil || len(young.Memberships) != 0 {
		t.Fatalf("младше 8: самостоятельный вход должен быть закрыт (нет членства), got %+v", young)
	}

	// Не младше порога: сессия ученика выдаётся.
	add("Подросток", "+992 90 555 00 11", "teen01", "2010-01-01")
	teen := login("+992 90 555 00 11", "+992905550011")
	if teen.Session == nil || teen.Session.Role != identity.RoleStudent {
		t.Fatalf(">=8: ожидалась сессия ученика, got %+v", teen)
	}
}
