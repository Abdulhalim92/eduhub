package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
)

// TestCTR_COI_010_Totals — итоги аналитики баллов: выдано, потрачено (оплата баллами) и сгорело
// считаются из лотов; баланс = выдано − потрачено − сгорело.
func TestCTR_COI_010_Totals(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, cash, center, students[0], gid, period, 300)

	// Выдано 100 (лот со сроком) + засеянный истёкший лот 30.
	if _, err := cab.GrantCoin(ctx, actor(), center, students[0], 100, "за успехи в учёбе"); err != nil {
		t.Fatal(err)
	}
	seedLot(t, db, center, students[0], 30, time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC))

	// Сначала сгорание (гасит истёкший лот 30), затем оплата баллами 50 (из активного лота).
	if n, err := cash.BurnExpiredPoints(ctx, actor(), center); err != nil || n != 30 {
		t.Fatalf("сгорание: n=%d err=%v", n, err)
	}
	if _, err := cash.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 50,
	}, ""); err != nil {
		t.Fatalf("оплата баллами: %v", err)
	}

	res, err := cab.Analytics(ctx, center, nil, nil, nil, "", 1, 100)
	if err != nil {
		t.Fatal(err)
	}
	if res.Totals.Granted != 130 {
		t.Fatalf("выдано должно быть 130, got %d", res.Totals.Granted)
	}
	if res.Totals.Spent != 50 {
		t.Fatalf("потрачено должно быть 50, got %d", res.Totals.Spent)
	}
	if res.Totals.Burned != 30 {
		t.Fatalf("сгорело должно быть 30, got %d", res.Totals.Burned)
	}
	if res.Totals.Coin != 50 {
		t.Fatalf("баланс должен быть 50 (130−50−30), got %d", res.Totals.Coin)
	}
}

// TestCTR_COI_010_RankAndRange — рейтинг по убыванию и фильтр диапазона остатка (регресс существующего).
func TestCTR_COI_010_RankAndRange(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, _, _, students := journalGroup(t, db)
	ctx := context.Background()
	if _, err := cab.GrantCoin(ctx, actor(), center, students[0], 50, "успехи ученика один"); err != nil {
		t.Fatal(err)
	}
	if _, err := cab.GrantCoin(ctx, actor(), center, students[1], 80, "успехи ученика два"); err != nil {
		t.Fatal(err)
	}
	// Рейтинг по убыванию: первым ученик с 80.
	res, err := cab.Analytics(ctx, center, nil, nil, nil, "", 1, 100)
	if err != nil || len(res.Items) < 2 || res.Items[0].Coin != 80 {
		t.Fatalf("рейтинг должен быть по убыванию (80 первым): %+v / %v", res.Items, err)
	}
	// Диапазон «от 50 до 50» — только ученик с остатком 50.
	from, to := 50, 50
	res, err = cab.Analytics(ctx, center, nil, &from, &to, "", 1, 100)
	if err != nil || len(res.Items) != 1 || res.Items[0].Coin != 50 {
		t.Fatalf("диапазон 50..50 должен вернуть одного ученика с 50: %+v / %v", res.Items, err)
	}
}
