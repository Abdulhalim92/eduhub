package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// TestBR_037_PercentDiscountAppliedToCharge — крит.1: начисление 300 + скидка 10% → к оплате 270,
// база 300 сохранена, скидка 30 отдельной строкой; у неназначенного ученика скидки нет. Повтор того
// же назначения отклоняется.
func TestBR_037_PercentDiscountAppliedToCharge(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	period := curPeriod()

	rule, err := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "Семья 10%", Kind: cashier.DiscountPercent, Percent: 10})
	if err != nil {
		t.Fatalf("создание правила: %v", err)
	}
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "семья от двух учеников"}); err != nil {
		t.Fatalf("назначение скидки: %v", err)
	}
	// Повтор активного назначения — конфликт.
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "повтор"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повторное назначение должно давать CONFLICT, got %v", err)
	}

	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period); err != nil {
		t.Fatalf("генерация: %v", err)
	}
	c0, _ := svc.ListCharges(ctx, center, students[0], period)
	if len(c0) != 1 || c0[0].Base != money.FromSomoni(300) || c0[0].Discount != money.FromSomoni(30) || c0[0].Total != money.FromSomoni(270) {
		t.Fatalf("начисление со скидкой неверно: %+v", c0)
	}
	c1, _ := svc.ListCharges(ctx, center, students[1], period)
	if len(c1) != 1 || c1[0].Discount != money.FromSomoni(0) || c1[0].Total != money.FromSomoni(300) {
		t.Fatalf("у неназначенного ученика скидки быть не должно: %+v", c1)
	}
}

// TestBR_037_AssignRequiresReason — крит.2: назначение без причины отклоняется.
func TestBR_037_AssignRequiresReason(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	rule, err := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "Скидка 10%", Kind: cashier.DiscountPercent, Percent: 10})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "   "}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("назначение без причины должно отклоняться, got %v", err)
	}
}

// TestBR_037_FixedDiscount — фиксированная скидка 50 сомони: начисление 300 → к оплате 250.
func TestBR_037_FixedDiscount(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	period := curPeriod()

	rule, err := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "Фикс 50", Kind: cashier.DiscountFixed, Amount: money.FromSomoni(50)})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "льгота"}); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period); err != nil {
		t.Fatal(err)
	}
	c0, _ := svc.ListCharges(ctx, center, students[0], period)
	if c0[0].Discount != money.FromSomoni(50) || c0[0].Total != money.FromSomoni(250) {
		t.Fatalf("фиксированная скидка неверна: %+v", c0[0])
	}
}

// TestBR_037_RevokeAffectsFutureOnly — крит.3: снятие скидки не меняет закрытые месяцы, будущие
// считаются без неё.
func TestBR_037_RevokeAffectsFutureOnly(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)

	rule, _ := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "10%", Kind: cashier.DiscountPercent, Percent: 10})
	a, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "семья"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-03"); err != nil {
		t.Fatal(err)
	}
	if err := svc.RevokeDiscount(ctx, actor(), center, a.ID); err != nil {
		t.Fatalf("снятие скидки: %v", err)
	}
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-04"); err != nil {
		t.Fatal(err)
	}
	march, _ := svc.ListCharges(ctx, center, students[0], "2026-03")
	if march[0].Total != money.FromSomoni(270) {
		t.Fatalf("март (до снятия) должен остаться со скидкой 270: %+v", march[0])
	}
	april, _ := svc.ListCharges(ctx, center, students[0], "2026-04")
	if april[0].Discount != money.FromSomoni(0) || april[0].Total != money.FromSomoni(300) {
		t.Fatalf("апрель (после снятия) должен быть без скидки 300: %+v", april[0])
	}
}

// TestBR_037_ExpiredRuleExcluded — крит.4: истёкшее по сроку правило не применяется к новым месяцам,
// но действует для месяцев до срока.
func TestBR_037_ExpiredRuleExcluded(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)

	validUntil := time.Date(2026, 3, 1, 0, 0, 0, 0, time.UTC)
	rule, _ := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "до марта", Kind: cashier.DiscountPercent, Percent: 10, ValidUntil: &validUntil})
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "акция"}); err != nil {
		t.Fatal(err)
	}
	// Апрель (после срока) — без скидки.
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-04"); err != nil {
		t.Fatal(err)
	}
	apr, _ := svc.ListCharges(ctx, center, students[0], "2026-04")
	if apr[0].Discount != money.FromSomoni(0) {
		t.Fatalf("после срока действия скидки быть не должно: %+v", apr[0])
	}
	// Февраль (до срока) — со скидкой.
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-02"); err != nil {
		t.Fatal(err)
	}
	feb, _ := svc.ListCharges(ctx, center, students[0], "2026-02")
	if feb[0].Discount != money.FromSomoni(30) {
		t.Fatalf("до срока действия скидка должна применяться: %+v", feb[0])
	}
}

// TestBR_037_ReportDiscounts — скидки начислений периода попадают отдельной строкой в отчёт прибыли.
func TestBR_037_ReportDiscounts(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	period := curPeriod()

	rule, _ := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "10%", Kind: cashier.DiscountPercent, Percent: 10})
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "семья"}); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period); err != nil {
		t.Fatal(err)
	}
	rep, err := svc.ProfitReport(ctx, center, period)
	if err != nil {
		t.Fatal(err)
	}
	if rep.Discounts != money.FromSomoni(30) {
		t.Fatalf("в отчёте скидки должны быть 30: %+v", rep.Discounts)
	}
}
