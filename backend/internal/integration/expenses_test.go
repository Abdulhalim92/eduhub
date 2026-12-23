package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

func expenseCount(t *testing.T, db *gorm.DB, centerID int64) int64 {
	t.Helper()
	var n int64
	if err := db.Table("expenses").Where("center_id = ?", centerID).Count(&n).Error; err != nil {
		t.Fatalf("count expenses: %v", err)
	}
	return n
}

// TestCTR_FIN_080_AddAndValidate — критерий 4: разовый расход создаётся; пустая категория и нулевая
// сумма отклоняются.
func TestCTR_FIN_080_AddAndValidate(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newCashier(db)
	ctx := context.Background()

	if _, err := svc.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "", Amount: money.FromSomoni(100)}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("расход без категории должен отклоняться")
	}
	if _, err := svc.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "rent", Amount: money.FromSomoni(0)}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("нулевая сумма должна отклоняться")
	}

	e, err := svc.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "rent", Amount: money.FromSomoni(3000), Note: "аренда зала"})
	if err != nil {
		t.Fatalf("добавление расхода: %v", err)
	}
	if e.Amount != money.FromSomoni(3000) || e.Category != "rent" || e.Status != cashier.ExpenseActive {
		t.Fatalf("неверный расход: %+v", e)
	}
	list, err := svc.ListExpenses(ctx, center, "", "")
	if err != nil || len(list.Items) != 1 {
		t.Fatalf("список расходов: %+v / %v", list, err)
	}
	if len(list.Categories) == 0 {
		t.Fatal("в ответе должны быть базовые категории")
	}
}

// TestCTR_FIN_080_ReverseWithReason — критерий 3: отмена только сторно с причиной; без причины отказ;
// исходная запись остаётся; повтор отмены — конфликт.
func TestCTR_FIN_080_ReverseWithReason(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newCashier(db)
	ctx := context.Background()

	e, err := svc.AddExpense(ctx, actor(), center, cashier.AddExpenseRequest{Category: "ads", Amount: money.FromSomoni(500)})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.ReverseExpense(ctx, actor(), center, e.ID, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("отмена без причины должна отклоняться")
	}
	r, err := svc.ReverseExpense(ctx, actor(), center, e.ID, "ошибочная запись")
	if err != nil || r.Status != cashier.ExpenseReversed || r.ReversedAt == nil {
		t.Fatalf("сторно: %+v / %v", r, err)
	}
	// Исходная запись не удалена — всё так же одна строка.
	if expenseCount(t, db, center) != 1 {
		t.Fatalf("исходная запись должна остаться, got %d", expenseCount(t, db, center))
	}
	if _, err := svc.ReverseExpense(ctx, actor(), center, e.ID, "ещё раз"); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторная отмена должна давать конфликт")
	}
}

// TestCTR_FIN_080_RecurringMaterialize — критерий 2: повторяющийся расход создаётся за период ровно один
// раз; выключенный шаблон не материализуется; следующий период даёт новый расход.
func TestCTR_FIN_080_RecurringMaterialize(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newCashier(db)
	ctx := context.Background()

	rec, err := svc.CreateRecurring(ctx, actor(), center, cashier.CreateRecurringRequest{Category: "rent", Amount: money.FromSomoni(3000), Note: "аренда"})
	if err != nil || !rec.Active {
		t.Fatalf("шаблон: %+v / %v", rec, err)
	}

	// Первый запуск за март — один расход.
	n, err := svc.MaterializeRecurring(ctx, actor(), center, "2026-03")
	if err != nil || n != 1 {
		t.Fatalf("материализация марта должна создать 1 расход, got %d / %v", n, err)
	}
	// Повтор того же периода — без дубля.
	n, err = svc.MaterializeRecurring(ctx, actor(), center, "2026-03")
	if err != nil || n != 0 {
		t.Fatalf("повтор марта не должен создавать расходов, got %d / %v", n, err)
	}
	if expenseCount(t, db, center) != 1 {
		t.Fatalf("после двух запусков марта должен быть 1 расход, got %d", expenseCount(t, db, center))
	}
	// Следующий период — новый расход.
	n, err = svc.MaterializeRecurring(ctx, actor(), center, "2026-04")
	if err != nil || n != 1 {
		t.Fatalf("материализация апреля должна создать 1 расход, got %d / %v", n, err)
	}

	// Выключенный шаблон не материализуется.
	if _, err := svc.DisableRecurring(ctx, actor(), center, rec.ID); err != nil {
		t.Fatal(err)
	}
	n, err = svc.MaterializeRecurring(ctx, actor(), center, "2026-05")
	if err != nil || n != 0 {
		t.Fatalf("выключенный шаблон не должен материализоваться, got %d / %v", n, err)
	}
	if expenseCount(t, db, center) != 2 {
		t.Fatalf("итого должно быть 2 расхода (март, апрель), got %d", expenseCount(t, db, center))
	}
}

// TestCTR_FIN_080_CrossCenterIsolation — чужой центр не видит и не отменяет расходы (BR-022).
func TestCTR_FIN_080_CrossCenterIsolation(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	centerA := makeCenter(t, db, "pro", 0, 0, 0)
	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newCashier(db)
	ctx := context.Background()

	e, err := svc.AddExpense(ctx, actor(), centerA, cashier.AddExpenseRequest{Category: "tax", Amount: money.FromSomoni(100)})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.ReverseExpense(ctx, actor(), centerB, e.ID, "чужой"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("расход другого центра должен быть недоступен (NOT_FOUND)")
	}
	list, err := svc.ListExpenses(ctx, centerB, "", "")
	if err != nil || len(list.Items) != 0 {
		t.Fatalf("у другого центра не должно быть расходов: %+v / %v", list, err)
	}
}
