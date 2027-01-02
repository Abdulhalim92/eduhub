package main

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
)

// TestSeedCenterAccess: у каждого активного центра, кроме демо-центра 1, есть вход администратора, преподаватель, ученик и
// родитель по телефону, группы с учениками и прошедшие занятия с отметками; повторный запуск ничего не дублирует.
func TestSeedCenterAccess(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	baseSeed(t, db)
	cfg := config.Config{Env: "dev", BcryptCost: bcrypt.MinCost}
	if err := seedCenterAccess(ctx, db, cfg); err != nil {
		t.Fatal(err)
	}

	var centers []int64
	if err := db.Raw("SELECT id FROM centers WHERE status = 'active' AND id <> ? ORDER BY id", demoCenterID).Scan(&centers).Error; err != nil {
		t.Fatal(err)
	}
	if len(centers) == 0 {
		t.Fatal("нет активных центров кроме демо-центра")
	}
	for _, cid := range centers {
		login := centerAdminLogin(cid)
		var h string
		if err := db.Raw("SELECT password_hash FROM users WHERE login = ? AND role = 'center_admin' AND tenant_id = ? AND must_change_password = false", login, cid).Scan(&h).Error; err != nil || h == "" {
			t.Fatalf("центр %d: нет входа %s (err=%v)", cid, login, err)
		}
		if bcrypt.CompareHashAndPassword([]byte(h), []byte(demoPassword)) != nil {
			t.Fatalf("центр %d: пароль %s не совпал", cid, login)
		}
		if n := count(t, db, "SELECT count(*) FROM staff WHERE center_id = ? AND role = 'admin' AND status = 'active'", cid); n == 0 {
			t.Fatalf("центр %d: нет администратора в штате", cid)
		}
		if n := count(t, db, "SELECT count(*) FROM staff WHERE center_id = ? AND role = 'teacher' AND status = 'active'", cid); n < 2 {
			t.Fatalf("центр %d: преподавателей %d, нужно не меньше 2", cid, n)
		}

		teacher := count(t, db, `SELECT count(*) FROM staff s JOIN accounts a ON a.id = s.account_id
			JOIN memberships m ON m.account_id = a.id AND m.tenant_id = s.center_id AND m.role = 'teacher'
			JOIN access_credentials c ON c.owner_kind = 'staff' AND c.owner_id = s.id AND c.login = ?
			WHERE s.center_id = ? AND a.phone = ?`, centerTeacherLogin(cid), cid, centerPhone(cid, phoneTeacher))
		if teacher != 1 {
			t.Fatalf("центр %d: преподаватель по телефону и логину не создан", cid)
		}
		student := count(t, db, `SELECT count(*) FROM students s JOIN accounts a ON a.id = s.account_id
			JOIN memberships m ON m.account_id = a.id AND m.tenant_id = s.center_id AND m.role = 'student'
			WHERE s.center_id = ? AND a.phone = ? AND s.group_id IS NOT NULL`, cid, centerPhone(cid, phoneStudent))
		if student != 1 {
			t.Fatalf("центр %d: ученик по телефону не создан", cid)
		}
		children := count(t, db, `SELECT count(*) FROM student_guardians g JOIN accounts a ON a.id = g.account_id
			JOIN memberships m ON m.account_id = a.id AND m.tenant_id = g.tenant_id AND m.role = 'parent'
			WHERE g.tenant_id = ? AND a.phone = ?`, cid, centerPhone(cid, phoneParent))
		if children != 2 {
			t.Fatalf("центр %d: у родителя %d детей, нужно 2", cid, children)
		}
		if n := count(t, db, "SELECT count(*) FROM groups WHERE center_id = ? AND status = 'active'", cid); n < 2 {
			t.Fatalf("центр %d: групп %d, нужно не меньше 2", cid, n)
		}
		if n := count(t, db, "SELECT count(*) FROM lessons WHERE center_id = ? AND status = 'conducted'", cid); n == 0 {
			t.Fatalf("центр %d: нет проведённых занятий", cid)
		}
		if n := count(t, db, `SELECT count(*) FROM attendance a JOIN lessons l ON l.id = a.lesson_id
			WHERE l.center_id = ? AND a.grade IS NOT NULL AND a.grade_scale = 5 AND a.grade BETWEEN 2 AND 5`, cid); n == 0 {
			t.Fatalf("центр %d: нет оценок по шкале 5", cid)
		}
	}

	tables := []string{"users", "accounts", "memberships", "access_credentials", "student_guardians", "staff", "groups", "students", "lessons", "attendance"}
	before := map[string]int64{}
	for _, tb := range tables {
		before[tb] = count(t, db, "SELECT count(*) FROM "+tb)
	}
	if err := seedCenterAccess(ctx, db, cfg); err != nil {
		t.Fatal(err)
	}
	for _, tb := range tables {
		if after := count(t, db, "SELECT count(*) FROM "+tb); after != before[tb] {
			t.Fatalf("повторный запуск изменил %s: %d → %d", tb, before[tb], after)
		}
	}
}

func TestSeedCenterAccessSkipsProd(t *testing.T) {
	db := tempSeedDB(t)
	if err := seedCenterAccess(context.Background(), db, config.Config{Env: "production", BcryptCost: bcrypt.MinCost}); err != nil {
		t.Fatal(err)
	}
	if n := count(t, db, "SELECT count(*) FROM users"); n != 0 {
		t.Fatalf("в production созданы учётки: %d", n)
	}
}
