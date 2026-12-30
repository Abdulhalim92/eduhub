package main

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
)

// LRN-TCH-030, BR-042: у демо-преподавателя один личный курс, он прикреплён к демо-группе A; повтор без дублей.
func TestSeedDemoCourses(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	baseSeed(t, db)
	cfg := config.Config{Env: "dev", BcryptCost: bcrypt.MinCost, AcquiringKey: make([]byte, 32)}
	for i := 0; i < 2; i++ {
		if err := seedDemo(ctx, db, cfg); err != nil {
			t.Fatal(err)
		}
	}
	if n := count(t, db, "SELECT count(*) FROM courses WHERE owner_center_id = 1 AND owner_staff_id IS NOT NULL AND title = ?", demoPersonalCourse); n != 1 {
		t.Fatalf("личных курсов демо-преподавателя: %d, нужно 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM groups g JOIN courses c ON c.id = g.course_id
		WHERE g.center_id = 1 AND g.name = ? AND c.title = ?`, demoGroupA, demoPersonalCourse); n != 1 {
		t.Fatalf("курс демо-группы A не прикреплён")
	}
	if n := count(t, db, `SELECT count(*) FROM homeworks h JOIN groups g ON g.id = h.group_id WHERE g.center_id = 1 AND g.name = ?`, demoGroupA); n != 2 {
		t.Fatalf("ДЗ демо-группы A: %d, нужно 2 (без дублей)", n)
	}
	if n := count(t, db, `SELECT count(*) FROM tests WHERE center_id = 1 AND is_exam AND title = ?`, demoExamTitle); n != 1 {
		t.Fatalf("демо-экзамен: %d, нужен 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM student_achievements WHERE center_id = 1`); n != 2 {
		t.Fatalf("демо-достижения: %d, нужно 2 (без дублей)", n)
	}
	if n := count(t, db, `SELECT count(*) FROM ratings WHERE center_id = 1 AND object_kind = 'center'`); n != 1 {
		t.Fatalf("демо-оценка центра: %d, нужна 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM transfer_requests WHERE center_id = 1 AND status = 'pending'`); n != 1 {
		t.Fatalf("демо-заявка о переводе: %d, нужна 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM acquiring_connections WHERE center_id = 1 AND conn_token = ? AND active`, demoAcquiringToken); n != 1 {
		t.Fatalf("демо-подключение эквайринга: %d, нужно 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM staff_payout_methods WHERE center_id = 1 AND requisites_mask = '0101'`); n != 1 {
		t.Fatalf("демо-способ получения зарплаты: %d, нужен 1", n)
	}
	if n := count(t, db, `SELECT count(*) FROM dialogs`); n != 3 {
		t.Fatalf("демо-диалоги: %d, нужно 3", n)
	}
}
