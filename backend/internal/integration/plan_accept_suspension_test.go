package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/plans"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

type asFixture struct {
	center   int64
	adm, t1  int64
	t2, t3   int64
	t4       int64
	b1, b2   int64
	b3       int64
	bill     *billing.Service
	ctx      context.Context
	database *gorm.DB
}

// asSetup: центр на «Про» (900) с 5 сотрудниками и 3 филиалами; тариф «mini» (1000) вмещает 2 и 1.
func asSetup(t *testing.T, balance int64) *asFixture {
	t.Helper()
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	mustExec(t, db, &plans.Plan{ID: "mini", Name: "Мини", PriceDiram: money.FromSomoni(1000), LimitStaff: 2, LimitStorageGB: 50, LimitBranches: 1, Active: true})
	c := makeCenter(t, db, "pro", balance, 0, 5)
	f := &asFixture{center: c, bill: newBilling(db), ctx: context.Background(), database: db}
	f.adm = plStaff(t, db, c, "adm", "admin", "active", "2026-02-01T10:00:00Z")
	f.t1 = plStaff(t, db, c, "t1", "teacher", "active", "2026-01-01T10:00:00Z")
	f.t2 = plStaff(t, db, c, "t2", "teacher", "active", "2026-01-02T10:00:00Z")
	f.t3 = plStaff(t, db, c, "t3", "teacher", "active", "2026-01-03T10:00:00Z")
	f.t4 = plStaff(t, db, c, "t4", "teacher", "active", "2026-01-04T10:00:00Z")
	f.b1 = plBranch(t, db, c, "main", true, "2026-01-01T10:00:00Z")
	f.b2 = plBranch(t, db, c, "b2", false, "2026-01-02T10:00:00Z")
	f.b3 = plBranch(t, db, c, "b3", false, "2026-01-03T10:00:00Z")
	if err := db.Exec("UPDATE centers SET branches_used = 3 WHERE id = ?", c).Error; err != nil {
		t.Fatal(err)
	}
	return f
}

func (f *asFixture) assertSuspended(t *testing.T) {
	t.Helper()
	for _, id := range []int64{f.t2, f.t3, f.t4} {
		if s := plStatus(t, f.database, "staff", id); s != "suspended" {
			t.Fatalf("сотрудник %d: статус %s, ожидался suspended", id, s)
		}
	}
	for _, id := range []int64{f.adm, f.t1} {
		if s := plStatus(t, f.database, "staff", id); s != "active" {
			t.Fatalf("сотрудник %d: статус %s, ожидался active", id, s)
		}
	}
	if plStatus(t, f.database, "branches", f.b1) != "active" ||
		plStatus(t, f.database, "branches", f.b2) != "suspended" ||
		plStatus(t, f.database, "branches", f.b3) != "suspended" {
		t.Fatal("филиалы: главный остаётся, остальные приостановлены")
	}
}

func accept() *bool { v := true; return &v }

func TestPlanChangeWithoutAcceptanceRejected(t *testing.T) {
	f := asSetup(t, 5000)
	for name, acc := range map[string]*bool{"nil": nil, "false": new(bool)} {
		_, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
			billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", AcceptSuspension: acc}, "")
		ae := asAPIError(t, err)
		if ae.Code != apierr.CodeValidation || ae.Fields["plan"] == "" {
			t.Fatalf("%s: ожидался VALIDATION fields.plan, got %+v", name, ae)
		}
	}
	if planOf(t, f.database, f.center) != "pro" {
		t.Fatal("тариф не должен измениться")
	}
}

func TestPlanChangeAcceptedViaInvoiceSuspendsOnPayment(t *testing.T) {
	f := asSetup(t, 0)
	res, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", AcceptSuspension: accept()}, "k1")
	if err != nil || res.Mode != "invoice" {
		t.Fatalf("ожидался счёт: %+v %v", res, err)
	}
	// Повтор с тем же ключом — тот же результат, второго счёта нет.
	res2, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", AcceptSuspension: accept()}, "k1")
	if err != nil || res2.Invoice == nil || res2.Invoice.ID != res.Invoice.ID {
		t.Fatalf("повтор должен вернуть тот же счёт: %+v %v", res2, err)
	}
	var cnt int64
	f.database.Raw("SELECT count(*) FROM invoices WHERE center_id = ? AND kind = ?", f.center, billing.KindPlanChange).Scan(&cnt)
	if cnt != 1 {
		t.Fatalf("счетов %d, ожидался 1", cnt)
	}

	if _, err := f.bill.ConfirmPayment(f.ctx, actor(), res.Invoice.ID, evidence(1000), "p1"); err != nil {
		t.Fatalf("оплата: %v", err)
	}
	if planOf(t, f.database, f.center) != "mini" {
		t.Fatal("тариф должен стать mini")
	}
	f.assertSuspended(t)

	// Повторная оплата — отказ, без повторного аудита лимитов.
	before := plAudit(t, f.database, f.center)
	if _, err := f.bill.ConfirmPayment(f.ctx, actor(), res.Invoice.ID, evidence(1000), "p2"); err == nil {
		t.Fatal("повторная оплата закрытого счёта должна быть отклонена")
	}
	if plAudit(t, f.database, f.center) != before {
		t.Fatal("повторная оплата не должна писать аудит лимитов")
	}
	f.assertSuspended(t)
}

func TestPlanChangeAcceptedFromBalance(t *testing.T) {
	f := asSetup(t, 5000)
	res, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", PayFromBalance: true, AcceptSuspension: accept()}, "")
	if err != nil || res.Mode != "paid" {
		t.Fatalf("ожидалась оплата с баланса: %+v %v", res, err)
	}
	f.assertSuspended(t)
}

func TestPlanChangeAcceptedDeferred(t *testing.T) {
	f := asSetup(t, 0)
	res, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", DeferPayment: true, DeferConfirmed: true, AcceptSuspension: accept()}, "")
	if err != nil || res.Mode != "deferred" {
		t.Fatalf("ожидалась отсрочка: %+v %v", res, err)
	}
	f.assertSuspended(t)
}

func TestPlanChangeAcceptedFreePlanAndRestoreOnUpgrade(t *testing.T) {
	f := asSetup(t, 5000)
	res, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "start", Reason: "переход на бесплатный", AcceptSuspension: accept()}, "")
	if err != nil || res.Mode != "applied" {
		t.Fatalf("ожидалось применение: %+v %v", res, err)
	}
	// «Старт»: сотрудников 5, филиалов 2 — приостанавливаются филиал b3 (сотрудники вмещаются).
	if plStatus(t, f.database, "branches", f.b3) != "suspended" || plStatus(t, f.database, "branches", f.b2) != "active" {
		t.Fatal("на «Старт» приостанавливается только третий филиал")
	}
	// Переход на «Про» с баланса — восстановление.
	up, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "pro", Reason: "рост центра", PayFromBalance: true}, "")
	if err != nil || up.Mode != "paid" {
		t.Fatalf("апгрейд: %+v %v", up, err)
	}
	if plStatus(t, f.database, "branches", f.b3) != "active" {
		t.Fatal("после повышения тарифа филиал должен быть восстановлен")
	}
}

func TestOldInvoiceWithoutFlagStillConflicts(t *testing.T) {
	f := asSetup(t, 0)
	res, err := f.bill.RequestPlanChange(f.ctx, actor(), f.center,
		billing.PlanChangeRequest{PlanID: "mini", Reason: "сокращение", AcceptSuspension: accept()}, "")
	if err != nil {
		t.Fatal(err)
	}
	if err := f.database.Exec("UPDATE invoices SET accept_suspension = FALSE WHERE id = ?", res.Invoice.ID).Error; err != nil {
		t.Fatal(err)
	}
	_, err = f.bill.ConfirmPayment(f.ctx, actor(), res.Invoice.ID, evidence(1000), "")
	if asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("ожидался CONFLICT, got %v", err)
	}
	if planOf(t, f.database, f.center) != "pro" {
		t.Fatal("тариф не должен измениться")
	}
}
