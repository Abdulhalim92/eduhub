package main

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
)

// BR-038: демо-администратор и демо-кассир имеют членство с филиалом и строку штата; второй филиал с группой.
func TestSeedDemoAdminAndCashier(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	baseSeed(t, db)
	cfg := config.Config{Env: "dev", BcryptCost: bcrypt.MinCost}
	for i := 0; i < 2; i++ { // повторный запуск без дублей
		if err := seedDemo(ctx, db, cfg); err != nil {
			t.Fatal(err)
		}
	}
	for phone, role := range map[string]string{demoAdminPhone: "admin", demoCashierPhone: "cashier"} {
		if n := count(t, db, `SELECT count(*) FROM memberships m JOIN accounts a ON a.id = m.account_id
			WHERE a.phone = ? AND m.tenant_id = 1 AND m.role = ? AND m.status = 'active' AND m.branch_id IS NOT NULL`, phone, role); n != 1 {
			t.Fatalf("%s: членств с филиалом %d, нужно 1", role, n)
		}
		if n := count(t, db, "SELECT count(*) FROM staff WHERE center_id = 1 AND role = ? AND phone = ?", role, phone); n != 1 {
			t.Fatalf("%s: строк штата %d, нужно 1", role, n)
		}
	}
	if n := count(t, db, "SELECT count(*) FROM branches WHERE center_id = 1"); n < 2 {
		t.Fatalf("в демо-центре нужно минимум 2 филиала, got %d", n)
	}
	if n := count(t, db, "SELECT count(*) FROM groups g JOIN branches b ON b.id = g.branch_id WHERE g.center_id = 1 AND g.name = ?", demoGroupBranch2); n != 1 {
		t.Fatalf("группа второго филиала: %d", n)
	}
	m := count(t, db, `SELECT m.branch_id FROM memberships m JOIN accounts a ON a.id = m.account_id WHERE a.phone = ? AND m.role = 'admin'`, demoAdminPhone)
	c := count(t, db, `SELECT m.branch_id FROM memberships m JOIN accounts a ON a.id = m.account_id WHERE a.phone = ? AND m.role = 'cashier'`, demoCashierPhone)
	if m == 0 || m != c {
		t.Fatalf("админ и кассир работают в одном филиале: %d vs %d", m, c)
	}
}
