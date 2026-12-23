package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/money"
)

// TestCTR_ANL_010_Debtors — свод должников: агрегат остатка и просрочки по ученикам, нулевые исключены,
// сортировка по убыванию долга.
func TestCTR_ANL_010_Debtors(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	// s0: прошлый месяц, не оплачен → остаток 300, просрочен.
	mkCharge(t, svc, center, students[0], gid, "2026-01", 300)
	// s1: текущий месяц 500, оплачено 100 → остаток 400, не просрочен.
	mkCharge(t, svc, center, students[1], gid, period, 500)
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[1], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatal(err)
	}
	// s2: текущий месяц 200, оплачено полностью → долга нет (в сводку не попадает).
	s2 := addStudent(t, cab, center, 30)
	mkCharge(t, svc, center, s2, gid, period, 200)
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: s2, GroupID: &gid, Amount: money.FromSomoni(200), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatal(err)
	}

	debtors, err := svc.DebtorsSummary(ctx, center)
	if err != nil {
		t.Fatalf("свод должников: %v", err)
	}
	if len(debtors) != 2 {
		t.Fatalf("должников должно быть 2 (s2 без долга исключён): %+v", debtors)
	}
	// Сортировка по убыванию: первым s1 (400), затем s0 (300).
	if debtors[0].StudentID != students[1] || debtors[0].Outstanding != money.FromSomoni(400) || debtors[0].Overdue != money.FromSomoni(0) {
		t.Fatalf("первый должник s1: остаток 400, просрочка 0: %+v", debtors[0])
	}
	if debtors[1].StudentID != students[0] || debtors[1].Outstanding != money.FromSomoni(300) || debtors[1].Overdue != money.FromSomoni(300) {
		t.Fatalf("второй должник s0: остаток 300, просрочка 300: %+v", debtors[1])
	}
}
