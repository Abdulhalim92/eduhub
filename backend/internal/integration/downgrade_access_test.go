package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Увольнение приостановленного сотрудника не уменьшает staff_used (его место уже свободно).
func TestRemoveSuspendedStaffKeepsStaffUsed(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 1)
	id := plStaff(t, db, center, "s1", "teacher", "suspended", "2026-01-01T10:00:00Z")
	if err := db.Exec("UPDATE staff SET suspended_reason = 'plan_downgrade', suspended_at = now() WHERE id = ?", id).Error; err != nil {
		t.Fatal(err)
	}
	cab := newCabinet(db)
	list, err := cab.StaffList(ctx, center, "", "", 1, 10)
	if err != nil || len(list.Items) != 1 || list.Items[0].Status != "suspended" ||
		list.Items[0].SuspendedReason == nil || *list.Items[0].SuspendedReason != "plan_downgrade" {
		t.Fatalf("список должен отдавать status и suspendedReason: %+v / %v", list.Items, err)
	}
	if _, err := cab.RemoveStaff(ctx, actor(), center, id, "увольнение по заявлению"); err != nil {
		t.Fatal(err)
	}
	var used int
	db.Raw("SELECT staff_used FROM centers WHERE id = ?", center).Scan(&used)
	if used != 1 {
		t.Fatalf("staff_used = %d, ожидалось 1 (место приостановленного уже свободно)", used)
	}
}

// Загрузка отклоняется LIMIT_EXCEEDED, пока учтённый объём больше лимита тарифа.
func TestUploadRejectedWhenStorageOverLimit(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	setStorageLimit(t, db, center, 2)
	if err := db.Exec("UPDATE centers SET storage_used_gb = 3 WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}
	_, err := newFiles(db).RequestUpload(context.Background(), actor(), center,
		files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 1024})
	if err == nil || asAPIError(t, err).Code != apierr.CodeLimitExceeded {
		t.Fatalf("ожидался LIMIT_EXCEEDED: %v", err)
	}
}

// Приостановленный сотрудник не входит по OTP (членство уже есть).
func TestSuspendedStaffLoginForbidden(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	const phone, norm = "+992 90 555 20 01", "+992905552001"
	center := makeCenter(t, db, "pro", 0, 0, 1)
	if err := db.Exec(`INSERT INTO staff (center_id, name, role, phone, status, hired_at, suspended_reason, suspended_at)
		VALUES (?, 'Преп', 'teacher', ?, 'suspended', now(), 'plan_downgrade', now())`, center, phone).Error; err != nil {
		t.Fatal(err)
	}
	svc, sender := newIdentity(db)
	ctx := context.Background()
	if err := svc.RequestOtp(ctx, phone); err != nil {
		t.Fatal(err)
	}
	// Членство создано ранее (до приостановки).
	var acc int64
	db.Raw("SELECT id FROM accounts WHERE phone = ?", norm).Scan(&acc)
	if acc == 0 {
		if err := db.Exec("INSERT INTO accounts (phone, display_name, locale, status) VALUES (?, 'Преп', 'ru', 'active')", norm).Error; err != nil {
			t.Fatal(err)
		}
		db.Raw("SELECT id FROM accounts WHERE phone = ?", norm).Scan(&acc)
	}
	if err := db.Exec("INSERT INTO memberships (account_id, tenant_id, role, status, created_by, created_at) VALUES (?, ?, 'teacher', 'active', 't', now())", acc, center).Error; err != nil {
		t.Fatal(err)
	}
	_, err := svc.VerifyOtp(ctx, phone, sender.codes[norm])
	if err == nil || asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("приостановленный сотрудник не должен входить: %v", err)
	}
}
