package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/database"
	"gorm.io/gorm"
)

// ADR 0005: политика RLS на students изолирует центры на уровне БД независимо от проверок приложения.
// Под ролью liniya_app с установленным app.tenant_id видны только строки своего центра.
func TestRLSStudentsIsolation(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	a := makeCenter(t, db, "pro", 0, 0, 0)
	b := makeCenter(t, db, "pro", 0, 0, 0)
	ctx := context.Background()

	// Вставки от владельца (суперпользователь обходит RLS) — готовим данные двух центров.
	ins := func(center int64, name string) {
		if err := db.Exec("INSERT INTO students (center_id, name, status) VALUES (?, ?, 'active')", center, name).Error; err != nil {
			t.Fatalf("seed student: %v", err)
		}
	}
	ins(a, "A1")
	ins(a, "A2")
	ins(b, "B1")

	// Центр A видит только своих двух учеников.
	var nA int64
	if err := database.WithTenantTx(ctx, db, a, func(tx *gorm.DB) error {
		return tx.Raw("SELECT count(*) FROM students").Scan(&nA).Error
	}); err != nil {
		t.Fatalf("tenant A: %v", err)
	}
	if nA != 2 {
		t.Fatalf("центр A должен видеть 2 своих учеников, got %d", nA)
	}

	// Явный фильтр по чужому центру всё равно не отдаёт строки (RLS режет на уровне БД).
	if err := database.WithTenantTx(ctx, db, a, func(tx *gorm.DB) error {
		var m int64
		if err := tx.Raw("SELECT count(*) FROM students WHERE center_id = ?", b).Scan(&m).Error; err != nil {
			return err
		}
		if m != 0 {
			t.Fatalf("центр A не должен видеть учеников B, got %d", m)
		}
		return nil
	}); err != nil {
		t.Fatalf("tenant A cross-check: %v", err)
	}

	// Центр B видит только своего одного.
	var nB int64
	if err := database.WithTenantTx(ctx, db, b, func(tx *gorm.DB) error {
		return tx.Raw("SELECT count(*) FROM students").Scan(&nB).Error
	}); err != nil {
		t.Fatalf("tenant B: %v", err)
	}
	if nB != 1 {
		t.Fatalf("центр B должен видеть 1 ученика, got %d", nB)
	}

	// WITH CHECK: вставка ученика чужого центра под контекстом A отклоняется политикой.
	err := database.WithTenantTx(ctx, db, a, func(tx *gorm.DB) error {
		return tx.Exec("INSERT INTO students (center_id, name, status) VALUES (?, ?, 'active')", b, "X").Error
	})
	if err == nil {
		t.Fatal("вставка ученика чужого центра должна отклоняться RLS (WITH CHECK)")
	}
}
