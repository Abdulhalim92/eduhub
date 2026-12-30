package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// CTR-PAY-030: ручные записи зарплаты (аванс/штраф/премия) с обязательной причиной, отметка выплаты
// и попадание итога в зарплатные расходы отчёта о прибыли.
func TestSalaryEntriesAndPayout(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, tid, _ := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := time.Now().UTC().Format("2006-01")

	// Штраф без причины — отказ (крит.1).
	_, err := svc.CreateSalaryEntry(ctx, actor(), center, cashier.CreateSalaryEntryRequest{
		TeacherID: tid, Kind: cashier.SalaryFine, Amount: money.FromSomoni(20), Period: period, Reason: "   ",
	})
	if asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("штраф без причины должен отклоняться")
	}

	// Премия +100, аванс −30, штраф −20.
	for _, e := range []cashier.CreateSalaryEntryRequest{
		{TeacherID: tid, Kind: cashier.SalaryBonus, Amount: money.FromSomoni(100), Period: period, Reason: "за результат"},
		{TeacherID: tid, Kind: cashier.SalaryAdvance, Amount: money.FromSomoni(30), Period: period, Reason: "аванс"},
		{TeacherID: tid, Kind: cashier.SalaryFine, Amount: money.FromSomoni(20), Period: period, Reason: "опоздание"},
	} {
		if _, err := svc.CreateSalaryEntry(ctx, actor(), center, e); err != nil {
			t.Fatalf("запись %s: %v", e.Kind, err)
		}
	}

	// Итог к выплате: 0 начислено + 100 − 30 − 20 = 50.
	pay, err := svc.MarkSalaryPayout(ctx, actor(), center, cashier.PayoutRequest{TeacherID: tid, Period: period, Method: cashier.PayoutCash, ReceiptNote: "Расписка"}, "")
	if err != nil {
		t.Fatalf("выплата: %v", err)
	}
	if pay.Amount != money.FromSomoni(50) {
		t.Fatalf("итог выплаты = %v, ожидалось 50", pay.Amount)
	}

	// Повтор за полностью выплаченный период — конфликт (сумма выплат не больше итога).
	if _, err := svc.MarkSalaryPayout(ctx, actor(), center, cashier.PayoutRequest{TeacherID: tid, Period: period, Method: cashier.PayoutCash, ReceiptNote: "Расписка"}, ""); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторная выплата за период должна отклоняться")
	}

	// Отчёт о прибыли: зарплата за месяц = 100 − 30 − 20 = 50 (входит в расходы центра, крит.2).
	rep, err := svc.ProfitReport(ctx, center, period)
	if err != nil {
		t.Fatalf("отчёт: %v", err)
	}
	if rep.Salary != money.FromSomoni(50) {
		t.Fatalf("salary в отчёте = %v, ожидалось 50", rep.Salary)
	}
}
