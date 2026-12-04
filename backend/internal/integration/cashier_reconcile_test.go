package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// cashierBy — актор кассы/администратора с идентификатором пользователя (uid), по которому
// определяется авторство платежа для правила самосверки (BR-040).
func cashierBy(uid int64, name string) audit.Actor {
	return audit.Actor{Name: name, Role: "Владелец центра", UID: uid}
}

func reconcileAuditCount(t *testing.T, db *gorm.DB) int64 {
	t.Helper()
	var n int64
	if err := db.Table("audit_log").Where("action = ?", "payment.reconciled").Count(&n).Error; err != nil {
		t.Fatalf("count audit: %v", err)
	}
	return n
}

// TestCTR_FIN_070_ReconcileOthersPayment — критерий 1: сверка чужого платежа ставит «Сверен»
// без пометки самосверки и пишет запись в аудит.
func TestCTR_FIN_070_ReconcileOthersPayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	// Платёж принял кассир uid=1.
	p, err := svc.Charge(ctx, cashierBy(1, "Касса 1"), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash,
	}, "")
	if err != nil {
		t.Fatal(err)
	}
	if p.ReconciledAt != nil || p.SelfReconciled {
		t.Fatalf("свежий платёж не должен быть сверен: %+v", p)
	}

	// Сверяет администратор uid=2 — чужой платёж, подтверждение не требуется.
	r, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), center, p.ID, false)
	if err != nil {
		t.Fatalf("сверка чужого платежа: %v", err)
	}
	if r.ReconciledAt == nil || r.SelfReconciled {
		t.Fatalf("чужой платёж должен быть сверен без пометки самосверки: %+v", r)
	}
	if reconcileAuditCount(t, db) != 1 {
		t.Fatalf("должна быть одна запись аудита payment.reconciled, got %d", reconcileAuditCount(t, db))
	}
}

// TestBR_040_SelfReconcileRequiresConfirmation — критерии 2 и 3: свой платёж без подтверждения
// отклоняется (SELF_RECONCILE), с подтверждением — сверяется с пометкой «самосверка».
func TestBR_040_SelfReconcileRequiresConfirmation(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	// Платёж принял сам uid=7.
	p, err := svc.Charge(ctx, cashierBy(7, "Касса 7"), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash,
	}, "")
	if err != nil {
		t.Fatal(err)
	}

	// Он же сверяет без подтверждения — отказ.
	if _, err := svc.Reconcile(ctx, cashierBy(7, "Касса 7"), center, p.ID, false); asAPIError(t, err).Code != "SELF_RECONCILE" {
		t.Fatalf("самосверка без подтверждения должна давать SELF_RECONCILE, got %v", err)
	}
	// Платёж не должен считаться сверенным после отказа.
	var self bool
	db.Raw("SELECT self_reconciled FROM payments WHERE id = ?", p.ID).Scan(&self)
	var reconciledAt *string
	db.Raw("SELECT reconciled_at FROM payments WHERE id = ?", p.ID).Scan(&reconciledAt)
	if reconciledAt != nil {
		t.Fatal("после отказа платёж не должен быть сверен")
	}

	// Он же с подтверждением — «самосверка».
	r, err := svc.Reconcile(ctx, cashierBy(7, "Касса 7"), center, p.ID, true)
	if err != nil {
		t.Fatalf("самосверка с подтверждением: %v", err)
	}
	if r.ReconciledAt == nil || !r.SelfReconciled {
		t.Fatalf("самосверка с подтверждением должна пометить selfReconciled: %+v", r)
	}
}

// TestCTR_FIN_070_ReversedCannotBeReconciled — критерий 4: сторнированный платёж сверить нельзя.
func TestCTR_FIN_070_ReversedCannotBeReconciled(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	p, err := svc.Charge(ctx, cashierBy(1, "Касса 1"), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash,
	}, "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Refund(ctx, cashierBy(2, "Админ"), center, p.ID, "ошибка кассира"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), center, p.ID, false); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("сторнированный платёж нельзя сверить (CONFLICT), got %v", err)
	}
}

// TestCTR_FIN_070_ReconcileIdempotent — критерий 6 (план 3.8): повтор сверки не меняет результат
// и не пишет вторую запись аудита.
func TestCTR_FIN_070_ReconcileIdempotent(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	p, err := svc.Charge(ctx, cashierBy(1, "Касса 1"), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash,
	}, "")
	if err != nil {
		t.Fatal(err)
	}
	r1, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), center, p.ID, false)
	if err != nil {
		t.Fatal(err)
	}
	r2, err := svc.Reconcile(ctx, cashierBy(3, "Админ 2"), center, p.ID, false)
	if err != nil {
		t.Fatalf("повтор сверки: %v", err)
	}
	// Сравниваем с точностью БД: TIMESTAMPTZ хранит микросекунды, а r1 вернулся из памяти с наносекундами.
	if r2.ReconciledAt == nil || !r1.ReconciledAt.Truncate(time.Microsecond).Equal(r2.ReconciledAt.Truncate(time.Microsecond)) {
		t.Fatalf("повтор должен вернуть прежний момент сверки: %+v / %+v", r1, r2)
	}
	if reconcileAuditCount(t, db) != 1 {
		t.Fatalf("повтор не должен писать вторую запись аудита, got %d", reconcileAuditCount(t, db))
	}
}

// TestCTR_FIN_070_ReconcileCrossCenter — чужой центр не может сверить чужой платёж (BR-022).
func TestCTR_FIN_070_ReconcileCrossCenter(t *testing.T) {
	db, _ := freshDB(t)
	_, centerA, gidA, _, studentsA := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	centerB := makeCenter(t, db, "pro", 0, 0, 0)

	p, err := svc.Charge(ctx, cashierBy(1, "Касса 1"), centerA, cashier.ChargeRequest{
		StudentID: studentsA[0], GroupID: &gidA, Amount: money.FromSomoni(100), Method: cashier.MethodCash,
	}, "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), centerB, p.ID, false); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("платёж другого центра должен быть недоступен (NOT_FOUND), got %v", err)
	}
}
