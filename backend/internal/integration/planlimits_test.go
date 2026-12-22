package integration_test

import (
	"context"
	"reflect"
	"strconv"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/internal/modules/planlimits"
	"gorm.io/gorm"
)

func plStaff(t *testing.T, db *gorm.DB, center int64, name, role, status, hired string) int64 {
	t.Helper()
	var id int64
	if err := db.Raw(`INSERT INTO staff (center_id, name, role, phone, status, hired_at) VALUES (?, ?, ?, ?, ?, ?) RETURNING id`,
		center, name, role, "+992 90 "+name, status, hired).Scan(&id).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

func plBranch(t *testing.T, db *gorm.DB, center int64, name string, main bool, created string) int64 {
	t.Helper()
	var id int64
	if err := db.Raw(`INSERT INTO branches (center_id, name, is_main, created_at) VALUES (?, ?, ?, ?) RETURNING id`,
		center, name, main, created).Scan(&id).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

func plPublish(t *testing.T, db *gorm.DB, center, branch int64) int64 {
	t.Helper()
	var id int64
	if err := db.Raw(`INSERT INTO branch_submissions (center_id, branch, city, address, gps_lat, gps_lng, geo_lat, geo_lng, status, branch_id)
		VALUES (?, 'b', 'Душанбе', 'ул. 1', 0, 0, 0, 0, 'published', ?) RETURNING id`, center, branch).Scan(&id).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

func plApply(t *testing.T, db *gorm.DB, a audit.Actor, center int64, l planlimits.Limits, r planlimits.Reason) (planlimits.Result, error) {
	t.Helper()
	svc := planlimits.NewService(audit.New())
	var res planlimits.Result
	err := db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Exec("SELECT id FROM centers WHERE id = ? FOR UPDATE", center).Error; err != nil {
			return err
		}
		var e error
		res, e = svc.ApplyPlanLimits(context.Background(), tx, a, center, l, r)
		return e
	})
	return res, err
}

func plStatus(t *testing.T, db *gorm.DB, table string, id int64) string {
	t.Helper()
	var s string
	if err := db.Raw("SELECT status FROM "+table+" WHERE id = ?", id).Scan(&s).Error; err != nil {
		t.Fatal(err)
	}
	return s
}

func plAudit(t *testing.T, db *gorm.DB, center int64) int64 {
	t.Helper()
	var n int64
	if err := db.Raw("SELECT count(*) FROM audit_log WHERE entity_type = 'center' AND entity_id = ? AND (action LIKE 'staff.%' OR action LIKE 'branch.%' OR action = 'center.plan_limits_applied')",
		strconv.FormatInt(center, 10)).Scan(&n).Error; err != nil {
		t.Fatal(err)
	}
	return n
}

func TestPlanLimitsStaffOrderAndRestore(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	c := makeCenter(t, db, "pro", 0, 0, 5)
	t1 := plStaff(t, db, c, "t1", "teacher", "active", "2026-01-01T10:00:00Z")
	t2 := plStaff(t, db, c, "t2", "teacher", "active", "2026-01-02T10:00:00Z")
	t3 := plStaff(t, db, c, "t3", "teacher", "active", "2026-01-03T10:00:00Z")
	adm := plStaff(t, db, c, "adm", "admin", "active", "2026-02-01T10:00:00Z")
	gone := plStaff(t, db, c, "gone", "teacher", "dismissed", "2026-01-01T09:00:00Z")

	res, err := plApply(t, db, actor(), c, planlimits.Limits{Staff: 2, Branches: 5, StorageGB: 50}, planlimits.ReasonDowngrade)
	if err != nil {
		t.Fatal(err)
	}
	if want := []int64{t2, t3}; !reflect.DeepEqual(res.SuspendedStaff, want) {
		t.Fatalf("приостановлены %v, ожидались %v", res.SuspendedStaff, want)
	}
	if plStatus(t, db, "staff", adm) != "active" || plStatus(t, db, "staff", t1) != "active" || plStatus(t, db, "staff", gone) != "dismissed" {
		t.Fatal("админ и первый по hired_at остаются активными, уволенный не тронут")
	}
	var used int
	db.Raw("SELECT staff_used FROM centers WHERE id = ?", c).Scan(&used)
	if used != 2 {
		t.Fatalf("staff_used = %d, ожидалось 2", used)
	}

	// Идемпотентность.
	before := plAudit(t, db, c)
	res, err = plApply(t, db, actor(), c, planlimits.Limits{Staff: 2, Branches: 5, StorageGB: 50}, planlimits.ReasonDowngrade)
	if err != nil || res.Changed() || plAudit(t, db, c) != before {
		t.Fatalf("повтор должен быть пустым: %+v err=%v audit %d→%d", res, err, before, plAudit(t, db, c))
	}

	// Лимит вырос: восстановление в том же порядке.
	res, err = plApply(t, db, actor(), c, planlimits.Limits{Staff: 3, Branches: 5, StorageGB: 50}, planlimits.ReasonChange)
	if err != nil {
		t.Fatal(err)
	}
	if want := []int64{t2}; !reflect.DeepEqual(res.RestoredStaff, want) || len(res.SuspendedStaff) != 0 {
		t.Fatalf("восстановлены %v, ожидались %v", res.RestoredStaff, want)
	}
	var reason *string
	db.Raw("SELECT suspended_reason FROM staff WHERE id = ?", t2).Scan(&reason)
	if reason != nil || plStatus(t, db, "staff", t3) != "suspended" {
		t.Fatal("у восстановленного причина очищена, t3 остался приостановленным")
	}
	db.Raw("SELECT staff_used FROM centers WHERE id = ?", c).Scan(&used)
	if used != 3 {
		t.Fatalf("staff_used = %d, ожидалось 3", used)
	}
}

func TestPlanLimitsBranchesAndStorage(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	c := makeCenter(t, db, "pro", 0, 0, 0)
	b2 := plBranch(t, db, c, "B2", false, "2026-01-02T10:00:00Z")
	main := plBranch(t, db, c, "Main", true, "2026-01-05T10:00:00Z")
	b3 := plBranch(t, db, c, "B3", false, "2026-01-03T10:00:00Z")
	sub := plPublish(t, db, c, b3)
	mainSub := plPublish(t, db, c, main)
	db.Exec("UPDATE centers SET storage_used_gb = 7 WHERE id = ?", c)

	res, err := plApply(t, db, actor(), c, planlimits.Limits{Staff: 5, Branches: 2, StorageGB: 5}, planlimits.ReasonDowngrade)
	if err != nil {
		t.Fatal(err)
	}
	if want := []int64{b3}; !reflect.DeepEqual(res.SuspendedBranches, want) {
		t.Fatalf("приостановлены %v, ожидались %v", res.SuspendedBranches, want)
	}
	if !res.StorageOver {
		t.Fatal("StorageOver должен быть true")
	}
	if plStatus(t, db, "branches", main) != "active" || plStatus(t, db, "branches", b2) != "active" {
		t.Fatal("главный и ранний филиал остаются активными")
	}
	if plStatus(t, db, "branch_submissions", sub) != "returned" || plStatus(t, db, "branch_submissions", mainSub) != "published" {
		t.Fatal("заявка приостановленного филиала снимается с публикации, остальные не трогаются")
	}

	res, err = plApply(t, db, actor(), c, planlimits.Limits{Staff: 5, Branches: 3, StorageGB: 50}, planlimits.ReasonChange)
	if err != nil {
		t.Fatal(err)
	}
	if want := []int64{b3}; !reflect.DeepEqual(res.RestoredBranches, want) || res.StorageOver {
		t.Fatalf("восстановлены %v, StorageOver=%v", res.RestoredBranches, res.StorageOver)
	}
	if plStatus(t, db, "branch_submissions", sub) != "returned" {
		t.Fatal("публикация при восстановлении не возвращается автоматически")
	}
}

func TestPlanLimitsRollback(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	c := makeCenter(t, db, "pro", 0, 0, 2)
	s1 := plStaff(t, db, c, "a", "teacher", "active", "2026-01-01T10:00:00Z")
	s2 := plStaff(t, db, c, "b", "teacher", "active", "2026-01-02T10:00:00Z")
	bad := audit.Actor{Name: "a\x00b", Role: "SuperAdmin"}

	if _, err := plApply(t, db, bad, c, planlimits.Limits{Staff: 1, Branches: 5, StorageGB: 50}, planlimits.ReasonDowngrade); err == nil {
		t.Fatal("ожидалась ошибка аудита")
	}
	if plStatus(t, db, "staff", s1) != "active" || plStatus(t, db, "staff", s2) != "active" {
		t.Fatal("после ошибки статусы должны откатиться")
	}
	var used int
	db.Raw("SELECT staff_used FROM centers WHERE id = ?", c).Scan(&used)
	if used != 2 {
		t.Fatalf("staff_used = %d после отката", used)
	}
}

func TestPlanLimitsMigrationUpDownUp(t *testing.T) {
	db, url := freshDB(t)
	seedProPlan(t, db)
	c := makeCenter(t, db, "pro", 0, 0, 1)
	id := plStaff(t, db, c, "a", "teacher", "suspended", "2026-01-01T10:00:00Z")
	if err := migrate.To(url, 52); err != nil {
		t.Fatalf("down to 52: %v", err)
	}
	if got := plStatus(t, db, "staff", id); got != "active" {
		t.Fatalf("DOWN должен вернуть suspended→active, получено %s", got)
	}
	if err := migrate.Up(url); err != nil {
		t.Fatalf("up: %v", err)
	}
}
