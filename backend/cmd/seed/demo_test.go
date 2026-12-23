package main

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

func baseSeed(t *testing.T, db *gorm.DB) {
	t.Helper()
	ctx := context.Background()
	if err := seedPlans(ctx, db); err != nil {
		t.Fatal(err)
	}
	managerIDs, err := seedManagers(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	for _, step := range []func() error{
		func() error { return seedCenters(ctx, db, managerIDs) },
		func() error { return seedModeration(ctx, db) },
		func() error { return seedCabinet(ctx, db) },
		func() error { return seedBranches(ctx, db) },
		func() error { return seedPointLots(ctx, db) },
		func() error { return seedMobileDemo(ctx, db) },
	} {
		if err := step(); err != nil {
			t.Fatal(err)
		}
	}
}

func count(t *testing.T, db *gorm.DB, q string, args ...any) int64 {
	t.Helper()
	var n int64
	if err := db.Raw(q, args...).Scan(&n).Error; err != nil {
		t.Fatalf("%s: %v", q, err)
	}
	return n
}

var demoTables = []string{
	"users", "accounts", "memberships", "access_credentials", "student_guardians", "groups", "students", "lessons", "attendance",
	"tests", "test_submissions", "group_point_budgets", "point_grants", "point_lots", "charges", "payments", "cash_shifts",
	"discount_rules", "discount_assignments", "expenses", "recurring_expenses", "salary_schemes", "salary_accruals",
	"salary_entries", "salary_payouts", "nps_responses", "notifications", "catalog_leads", "connect_requests",
	"branch_submissions", "branches", "assets", "asset_issues",
}

func TestSeedDemo(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	baseSeed(t, db)
	cfg := config.Config{Env: "dev", BcryptCost: bcrypt.MinCost}
	if err := seedDemo(ctx, db, cfg); err != nil {
		t.Fatal(err)
	}

	for _, login := range []string{"demo_admin", "demo_center"} {
		var h string
		if err := db.Raw("SELECT password_hash FROM users WHERE login = ? AND must_change_password = false", login).Scan(&h).Error; err != nil || h == "" {
			t.Fatalf("%s: нет учётки (err=%v)", login, err)
		}
		if bcrypt.CompareHashAndPassword([]byte(h), []byte(demoPassword)) != nil {
			t.Fatalf("%s: пароль не совпал", login)
		}
	}
	var h string
	if err := db.Raw("SELECT password_hash FROM access_credentials WHERE owner_kind = 'staff' AND login = 'demo_teacher' AND must_change = false").Scan(&h).Error; err != nil || h == "" {
		t.Fatalf("demo_teacher: нет учётных данных (err=%v)", err)
	}
	if bcrypt.CompareHashAndPassword([]byte(h), []byte(demoPassword)) != nil {
		t.Fatal("demo_teacher: пароль не совпал")
	}

	teacherAcc := count(t, db, "SELECT id FROM accounts WHERE phone = ?", demoTeacherPhone)
	if teacherAcc == 0 {
		t.Fatal("нет аккаунта преподавателя")
	}
	tid := count(t, db, "SELECT id FROM staff WHERE account_id = ? AND role = 'teacher' AND status = 'active'", teacherAcc)
	if tid == 0 {
		t.Fatal("staff.account_id не привязан")
	}
	if count(t, db, "SELECT count(*) FROM memberships WHERE account_id = ? AND tenant_id = 1 AND role = 'teacher'", teacherAcc) != 1 {
		t.Fatal("нет членства teacher")
	}
	for _, p := range []string{demoStudent2Phone, demoStudent3Phone} {
		if count(t, db, "SELECT count(*) FROM students s JOIN memberships m ON m.account_id = s.account_id AND m.role = 'student' JOIN accounts a ON a.id = s.account_id WHERE a.phone = ?", p) != 1 {
			t.Fatalf("ученик %s не связан", p)
		}
	}
	if count(t, db, "SELECT count(*) FROM student_guardians g JOIN accounts a ON a.id = g.account_id WHERE a.phone = ?", demoParent2Phone) != 2 {
		t.Fatal("у второго демо-родителя должно быть два ребёнка")
	}

	if n := count(t, db, "SELECT count(*) FROM groups WHERE teacher_id = ? AND status = 'active'", tid); n < 3 {
		t.Fatalf("групп у демо-преподавателя %d, нужно >= 3", n)
	}
	past := count(t, db, "SELECT count(*) FROM lessons WHERE teacher_id = ? AND status = 'conducted' AND started_at IS NOT NULL AND conducted_at IS NOT NULL AND date < current_date", tid)
	future := count(t, db, "SELECT count(*) FROM lessons WHERE teacher_id = ? AND status = 'planned' AND date >= current_date - 1", tid)
	if past < 15 || future < 4 {
		t.Fatalf("занятий: прошлых %d, будущих %d", past, future)
	}
	for _, st := range []string{"present", "late", "absent", "excused"} {
		if count(t, db, "SELECT count(*) FROM attendance a JOIN lessons l ON l.id = a.lesson_id WHERE l.teacher_id = ? AND a.status = ?", tid, st) == 0 {
			t.Fatalf("нет посещаемости %s", st)
		}
	}
	if count(t, db, "SELECT count(*) FROM test_submissions") == 0 || count(t, db, "SELECT count(*) FROM salary_accruals WHERE teacher_id = ?", tid) == 0 {
		t.Fatal("нет сдач тестов или начислений зарплаты")
	}
	if n := mismatches(t, db); n != 0 {
		t.Fatalf("у %d учеников coin != сумма лотов", n)
	}
	if n := count(t, db, `SELECT count(*) FROM charges c WHERE c.paid_somoni <>
		COALESCE((SELECT SUM(amount_somoni - overpay_somoni) FROM payments p WHERE p.charge_id = c.id AND p.status = 'paid'), 0)`); n != 0 {
		t.Fatalf("у %d начислений paid_somoni != сумма оплаченных платежей", n)
	}
	if count(t, db, "SELECT count(*) FROM payments WHERE status = 'refunded' AND refund_reason <> ''") == 0 {
		t.Fatal("нет возвратов с причиной")
	}
	for _, m := range []string{"cash", "card", "pos", "p2p", "points"} {
		if count(t, db, "SELECT count(*) FROM payments WHERE method = ?", m) == 0 {
			t.Fatalf("нет платежей %s", m)
		}
	}

	before := map[string]int64{}
	for _, tb := range demoTables {
		before[tb] = count(t, db, "SELECT count(*) FROM "+tb)
	}
	if err := seedDemo(ctx, db, cfg); err != nil {
		t.Fatal(err)
	}
	for _, tb := range demoTables {
		if after := count(t, db, "SELECT count(*) FROM "+tb); after != before[tb] {
			t.Fatalf("повторный запуск изменил %s: %d -> %d", tb, before[tb], after)
		}
	}
}

func TestSeedDemoSkippedInProduction(t *testing.T) {
	db := tempSeedDB(t)
	baseSeed(t, db)
	if err := seedDemo(context.Background(), db, config.Config{Env: "production", BcryptCost: bcrypt.MinCost}); err != nil {
		t.Fatal(err)
	}
	if n := count(t, db, "SELECT count(*) FROM users WHERE login LIKE 'demo\\_%'"); n != 0 {
		t.Fatalf("в production создано %d демо-пользователей", n)
	}
	if n := count(t, db, "SELECT count(*) FROM accounts WHERE phone IN (?, ?)", demoTeacherPhone, demoParent2Phone); n != 0 {
		t.Fatalf("в production создано %d демо-аккаунтов", n)
	}
	if n := count(t, db, "SELECT count(*) FROM access_credentials WHERE login = 'demo_teacher'"); n != 0 {
		t.Fatal("в production создан demo_teacher")
	}
}
