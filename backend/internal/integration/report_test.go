package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

func curPeriod() string { return time.Now().UTC().Format("2006-01") }

// TestCTR_FIN_080_ProfitReport — критерий 1: прибыль = поступления − расходы − зарплата
// (10 000 − 3 000 − 500 − 4 000 = 2 500); деньги и баллы раздельно; разбивка по способам.
func TestCTR_FIN_080_ProfitReport(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	cash := newCashier(db)
	jsvc := journalWithCashier(db)
	ctx := context.Background()

	// Поступление: 10 000 наличными, без баллов.
	if _, err := cash.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], Amount: money.FromSomoni(10000), Method: cashier.MethodCash,
	}, ""); err != nil {
		t.Fatal(err)
	}

	// Расходы: аренда 3 000 и прочее 500.
	if _, err := cash.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "rent", Amount: money.FromSomoni(3000)}); err != nil {
		t.Fatal(err)
	}
	if _, err := cash.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "other", Amount: money.FromSomoni(500)}); err != nil {
		t.Fatal(err)
	}

	// Зарплата 4 000: фикс-схема + одно проведённое занятие (accrual.At = now → текущий месяц).
	if _, err := cash.UpsertScheme(ctx, actor(), center, cashier.UpsertSchemeRequest{TeacherID: tid, Type: cashier.SchemeFixed, Rate: money.FromSomoni(4000)}); err != nil {
		t.Fatal(err)
	}
	l, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.SetAttendance(ctx, center, l.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}}); err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Conduct(ctx, actor(), center, l.ID); err != nil {
		t.Fatal(err)
	}

	rep, err := cash.ProfitReport(ctx, center, curPeriod())
	if err != nil {
		t.Fatalf("отчёт: %v", err)
	}
	if rep.MoneyReceived.Somoni() != 10000 || rep.PointsUsed.Somoni() != 0 {
		t.Fatalf("деньги/баллы: %+v", rep)
	}
	if rep.ByMethod["cash"].Somoni() != 10000 {
		t.Fatalf("разбивка по способам: %+v", rep.ByMethod)
	}
	if rep.ExpensesDirect.Somoni() != 3500 || rep.Salary.Somoni() != 4000 || rep.ExpensesTotal.Somoni() != 7500 {
		t.Fatalf("расходы: %+v", rep)
	}
	if rep.Profit.Somoni() != 2500 {
		t.Fatalf("прибыль должна быть 2500, got %d", rep.Profit.Somoni())
	}
}

// TestCTR_FIN_070_ReportReconciliationLines — критерии 3–5: несверенные, самосверки и сторно
// отдельными строками; сторнированный платёж не входит в поступления; баллы отдельно.
func TestCTR_FIN_070_ReportReconciliationLines(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	if err := db.Exec("UPDATE students SET coin = 1000 WHERE id = ?", students[0]).Error; err != nil {
		t.Fatal(err)
	}

	charge := func(uid int64, amount int64, discountCoin int) cashier.PaymentDTO {
		t.Helper()
		p, err := svc.Charge(ctx, cashierBy(uid, "Касса"), center, cashier.ChargeRequest{
			StudentID: students[0], Amount: money.FromSomoni(amount), Method: cashier.MethodCash, DiscountCoin: discountCoin,
		}, "")
		if err != nil {
			t.Fatal(err)
		}
		return p
	}

	pA := charge(1, 300, 0)   // сверит другой
	charge(1, 200, 0)         // pB: останется несверенным (200 → Unreconciled)
	pC := charge(1, 100, 0)   // самосверка
	pD := charge(1, 400, 0)   // сторно
	pE := charge(1, 100, 100) // с баллами: курс 10 → 10 сомони скидки, деньги 90

	if _, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), center, pA.ID, false); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Reconcile(ctx, cashierBy(1, "Касса"), center, pC.ID, true); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Reconcile(ctx, cashierBy(2, "Админ"), center, pE.ID, false); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Refund(ctx, cashierBy(2, "Админ"), center, pD.ID, "ошибка кассира"); err != nil {
		t.Fatal(err)
	}

	rep, err := svc.ProfitReport(ctx, center, curPeriod())
	if err != nil {
		t.Fatal(err)
	}
	// Деньги: pA 300 + pB 200 + pC 100 + pE 90 = 690 (pD сторнирован — не в поступлениях).
	if rep.MoneyReceived.Somoni() != 690 {
		t.Fatalf("поступления без сторно должны быть 690, got %d", rep.MoneyReceived.Somoni())
	}
	if rep.PointsUsed.Somoni() != 10 {
		t.Fatalf("баллы отдельной строкой должны быть 10, got %d", rep.PointsUsed.Somoni())
	}
	if rep.Unreconciled.Somoni() != 200 {
		t.Fatalf("несверенные должны быть 200 (pB), got %d", rep.Unreconciled.Somoni())
	}
	if rep.SelfReconciled.Somoni() != 100 {
		t.Fatalf("самосверки должны быть 100 (pC), got %d", rep.SelfReconciled.Somoni())
	}
	if len(rep.Reversals) != 1 || rep.Reversals[0].PaymentID != pD.ID {
		t.Fatalf("в списке сторно должен быть pD: %+v", rep.Reversals)
	}
}
