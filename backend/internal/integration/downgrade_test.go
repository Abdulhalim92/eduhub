package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func dgInvoiceStatus(t *testing.T, db *gorm.DB, id string) string {
	t.Helper()
	var s string
	if err := db.Raw("SELECT status FROM invoices WHERE id = ?", id).Scan(&s).Error; err != nil {
		t.Fatal(err)
	}
	return s
}

type dgCenter struct {
	Plan       string
	State      string
	Expires    *time.Time
	Downgraded *time.Time
}

func dgRead(t *testing.T, db *gorm.DB, id int64) dgCenter {
	t.Helper()
	var c dgCenter
	if err := db.Raw("SELECT plan_id AS plan, subscription_state AS state, expires_at AS expires, downgraded_at AS downgraded FROM centers WHERE id = ?", id).
		Row().Scan(&c.Plan, &c.State, &c.Expires, &c.Downgraded); err != nil {
		t.Fatal(err)
	}
	return c
}

// dgSetup: центр «Про» с просрочкой > 14 суток, 7 сотрудников (лимит «Старт» = 5), 4 филиала (лимит 2),
// открытый счёт на продление.
func dgSetup(t *testing.T, db *gorm.DB) (center int64, invoice string, staff []int64, branches []int64) {
	t.Helper()
	seedProPlan(t, db)
	seedStartPlan(t, db)
	center = makeCenter(t, db, "pro", 0, 0, 7)
	setExpires(t, db, center, time.Now().UTC().AddDate(0, 0, -20))
	staff = append(staff, plStaff(t, db, center, "t1", "teacher", "active", "2026-01-01T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "t2", "teacher", "active", "2026-01-02T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "t3", "teacher", "active", "2026-01-03T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "t4", "teacher", "active", "2026-01-04T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "t5", "teacher", "active", "2026-01-05T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "t6", "teacher", "active", "2026-01-06T10:00:00Z"))
	staff = append(staff, plStaff(t, db, center, "adm", "admin", "active", "2026-02-01T10:00:00Z"))
	branches = append(branches, plBranch(t, db, center, "main", true, "2026-01-01T10:00:00Z"))
	branches = append(branches, plBranch(t, db, center, "b2", false, "2026-01-02T10:00:00Z"))
	branches = append(branches, plBranch(t, db, center, "b3", false, "2026-01-03T10:00:00Z"))
	branches = append(branches, plBranch(t, db, center, "b4", false, "2026-01-04T10:00:00Z"))
	inv, err := newBilling(db).RenewalInvoice(context.Background(), actor(), center)
	if err != nil {
		t.Fatalf("счёт на продление: %v", err)
	}
	return center, inv.ID, staff, branches
}

func TestDowngradeToStart(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	center, inv, staff, branches := dgSetup(t, db)
	svc := newCenters(db)
	now := time.Now().UTC()

	res, err := svc.DowngradeToStart(ctx, actor(), center, now)
	if err != nil || !res.Changed {
		t.Fatalf("переход: %+v / %v", res, err)
	}
	c := dgRead(t, db, center)
	if c.Plan != "start" || c.State != centers.SubActive || c.Expires != nil || c.Downgraded == nil {
		t.Fatalf("центр после перехода: %+v", c)
	}
	if dgInvoiceStatus(t, db, inv) != "cancelled" {
		t.Fatal("счёт на продление должен быть отменён")
	}
	// Лимит 5: администратор первым, затем по hired_at → t1..t4; t5, t6 приостановлены.
	for i, id := range staff {
		want := "active"
		if i == 4 || i == 5 {
			want = "suspended"
		}
		if got := plStatus(t, db, "staff", id); got != want {
			t.Errorf("сотрудник %d: %s, ожидалось %s", i, got, want)
		}
	}
	// Лимит 2: главный + самый ранний; b3, b4 приостановлены.
	for i, id := range branches {
		want := "active"
		if i >= 2 {
			want = "suspended"
		}
		if got := plStatus(t, db, "branches", id); got != want {
			t.Errorf("филиал %d: %s, ожидалось %s", i, got, want)
		}
	}
	if auditCount(t, db, "center.downgraded_to_start") != 1 || auditCount(t, db, "plan.changed") != 1 || auditCount(t, db, "invoice.cancelled") != 1 {
		t.Fatal("ожидался аудит перехода, смены тарифа и отмены счёта")
	}

	// Повтор — ничего не меняет и не пишет аудит.
	before := auditCount(t, db, "center.downgraded_to_start")
	total := func() (n int64) { db.Raw("SELECT count(*) FROM audit_log").Scan(&n); return }
	t0 := total()
	res, err = svc.DowngradeToStart(ctx, actor(), center, now.Add(time.Hour))
	if err != nil || res.Changed {
		t.Fatalf("повтор: %+v / %v", res, err)
	}
	if auditCount(t, db, "center.downgraded_to_start") != before || total() != t0 {
		t.Fatal("повторный запуск не должен писать аудит")
	}
}

func TestDowngradeToStartNotDueIsNoop(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	center, inv, _, _ := dgSetup(t, db)
	setExpires(t, db, center, time.Now().UTC().AddDate(0, 0, -10))
	res, err := newCenters(db).DowngradeToStart(ctx, actor(), center, time.Now().UTC())
	if err != nil || res.Changed {
		t.Fatalf("до срока перехода: %+v / %v", res, err)
	}
	if dgRead(t, db, center).Plan != "pro" || dgInvoiceStatus(t, db, inv) != "pending" {
		t.Fatal("до срока ничего не меняется")
	}
}

func TestDowngradeToStartRollback(t *testing.T) {
	db, _ := freshDB(t)
	center, inv, staff, _ := dgSetup(t, db)
	bad := audit.Actor{Name: "a\x00b", Role: "SuperAdmin"}
	if _, err := newCenters(db).DowngradeToStart(context.Background(), bad, center, time.Now().UTC()); err == nil {
		t.Fatal("ожидалась ошибка аудита")
	}
	c := dgRead(t, db, center)
	if c.Plan != "pro" || c.Downgraded != nil || c.Expires == nil {
		t.Fatalf("центр должен откатиться: %+v", c)
	}
	if dgInvoiceStatus(t, db, inv) != "pending" || plStatus(t, db, "staff", staff[5]) != "active" {
		t.Fatal("счёт и сотрудники должны откатиться")
	}
}

func TestDowngradeLegacySuspendedCenter(t *testing.T) {
	db, _ := freshDB(t)
	center, _, _, _ := dgSetup(t, db)
	setCenterState(t, db, center, "active", "suspended")
	setExpires(t, db, center, time.Now().UTC().AddDate(0, 0, -3)) // срок не вышел, но состояние устаревшее
	st, changed, err := newCenters(db).RecomputeSubscriptionState(context.Background(), actor(), center, time.Now().UTC())
	if err != nil || !changed || st != centers.SubActive {
		t.Fatalf("legacy suspended: %s %v %v", st, changed, err)
	}
	if c := dgRead(t, db, center); c.Plan != "start" || c.State != "active" {
		t.Fatalf("центр: %+v", c)
	}
}

// Оплата прошла раньше воркера: подписка продлена, перехода нет.
func TestDowngradeRacePaymentFirst(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	center, inv, _, _ := dgSetup(t, db)
	if _, err := newBilling(db).ConfirmPayment(ctx, actor(), inv, evidence(900), "race1"); err != nil {
		t.Fatalf("оплата: %v", err)
	}
	st, changed, err := newCenters(db).RecomputeSubscriptionState(ctx, actor(), center, time.Now().UTC())
	if err != nil || changed && st != centers.SubActive {
		t.Fatalf("после оплаты: %s %v %v", st, changed, err)
	}
	if c := dgRead(t, db, center); c.Plan != "pro" || c.Downgraded != nil {
		t.Fatalf("перехода быть не должно: %+v", c)
	}
}

// Воркер раньше оплаты: счёт отменён, оплата отклонена.
func TestDowngradeRaceWorkerFirst(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	center, inv, _, _ := dgSetup(t, db)
	if _, _, err := newCenters(db).RecomputeSubscriptionState(ctx, actor(), center, time.Now().UTC()); err != nil {
		t.Fatal(err)
	}
	_, err := newBilling(db).ConfirmPayment(ctx, actor(), inv, evidence(900), "race2")
	if err == nil || asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("оплата отменённого счёта должна быть отклонена: %v", err)
	}
	if c := dgRead(t, db, center); c.Plan != "start" || c.Expires != nil {
		t.Fatalf("центр: %+v", c)
	}
}

func TestCenterDTODowngradedAt(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	center, _, _, _ := dgSetup(t, db)
	svc := newCenters(db)
	dto, err := svc.DTOByID(ctx, center)
	if err != nil || dto.DowngradedAt != nil {
		t.Fatalf("до перехода: %+v / %v", dto.DowngradedAt, err)
	}
	if _, err := svc.DowngradeToStart(ctx, actor(), center, time.Now().UTC()); err != nil {
		t.Fatal(err)
	}
	dto, err = svc.DTOByID(ctx, center)
	if err != nil || dto.DowngradedAt == nil {
		t.Fatalf("после перехода downgradedAt должен быть задан: %v", err)
	}
}
