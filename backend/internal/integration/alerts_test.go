package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

func diramPtr(somoni int64) *money.Somoni {
	d := money.FromSomoni(somoni)
	return &d
}

// setLargeReversal задаёт порог крупного сторно (и сохраняет прочие дефолты).
func setLargeReversal(t *testing.T, svc *cashier.Service, center int64, somoni int) {
	t.Helper()
	if _, err := svc.UpdateSettings(context.Background(), actor(), center, cashier.UpdateSettingsRequest{
		CoinRate: 10, MaxDiscountPct: 25, CoinTTLDays: 180, LargeReversalSomoni: money.FromSomoni(int64(somoni)),
	}); err != nil {
		t.Fatalf("настройки: %v", err)
	}
}

// TestSYS_AUD_040_LargeReversal — сторно ≥ порога поднимает security.alert ровно один раз; ниже — нет.
func TestSYS_AUD_040_LargeReversal(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setLargeReversal(t, svc, center, 100)

	big, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(300), Method: cashier.MethodCash}, "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Refund(ctx, actor(), center, big.ID, "ошибка"); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("крупное сторно должно поднять один сигнал, got %d", auditCount(t, db, "security.alert"))
	}
	// Мелкое сторно ниже порога — без сигнала.
	small, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(50), Method: cashier.MethodCash}, "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Refund(ctx, actor(), center, small.ID, "мелочь"); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("мелкое сторно не должно поднимать сигнал, got %d", auditCount(t, db, "security.alert"))
	}
}

// TestSYS_AUD_040_ShiftDiscrepancy — расхождение пересчёта и ожидаемой кассы при закрытии смены → сигнал.
func TestSYS_AUD_040_ShiftDiscrepancy(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	sh, err := svc.OpenShift(ctx, actor(), center, cashier.OpenShiftRequest{CashierName: "Касса 1"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash}, ""); err != nil {
		t.Fatal(err)
	}
	// Пересчитали 90 вместо ожидаемых 100 → расхождение.
	if _, err := svc.CloseShift(ctx, actor(), center, sh.ID, diramPtr(90)); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("расхождение смены должно поднять сигнал, got %d", auditCount(t, db, "security.alert"))
	}
	// Новая смена без расхождения — сигнала нет.
	sh2, err := svc.OpenShift(ctx, actor(), center, cashier.OpenShiftRequest{CashierName: "Касса 1"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{StudentID: students[1], GroupID: &gid, Amount: money.FromSomoni(50), Method: cashier.MethodCash}, ""); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.CloseShift(ctx, actor(), center, sh2.ID, diramPtr(50)); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("смена без расхождения не должна поднимать сигнал, got %d", auditCount(t, db, "security.alert"))
	}
}

// TestSYS_AUD_040_MassPointsGrant — крупное начисление баллов одним преподавателем → сигнал.
func TestSYS_AUD_040_MassPointsGrant(t *testing.T) {
	db, _ := freshDB(t)
	jsvc := newJournal(db)
	_, center, gid, _, students := journalGroup(t, db)
	ctx := context.Background()

	if _, err := jsvc.SetBudget(ctx, center, gid, journal.BudgetRequest{Period: "week", Amount: 5000}); err != nil {
		t.Fatal(err)
	}
	// Крупный грант (≥ порога) — сигнал.
	if _, err := jsvc.GrantPoints(ctx, actor(), center, gid, journal.GrantPointsRequest{StudentID: students[0], Amount: 1000, Reason: "массовое начисление"}, ""); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("крупное начисление баллов должно поднять сигнал, got %d", auditCount(t, db, "security.alert"))
	}
	// Обычный грант — без сигнала.
	if _, err := jsvc.GrantPoints(ctx, actor(), center, gid, journal.GrantPointsRequest{StudentID: students[1], Amount: 50, Reason: "за успехи"}, ""); err != nil {
		t.Fatal(err)
	}
	if auditCount(t, db, "security.alert") != 1 {
		t.Fatalf("обычный грант не должен поднимать сигнал, got %d", auditCount(t, db, "security.alert"))
	}
}
