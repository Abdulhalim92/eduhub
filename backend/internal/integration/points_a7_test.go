package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// TestPayWithPointsMonthlyCap50 — баллами можно закрыть не более 50% стоимости месяца (Q-029, BR-030),
// лимит кумулятивный по начислению.
func TestPayWithPointsMonthlyCap50(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300) // 300 сомони, 50% = 150
	seedLot(t, db, center, students[0], 3000, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	// Курс по умолчанию 10 баллов/сомони. 1600 баллов = 160 сомони > 150 → отказ.
	if _, err := cash.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 1600}, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("оплата свыше 50%% месяца должна отклоняться, got %v", err)
	}
	// 1000 баллов = 100 сомони ≤ 150 → ок.
	if _, err := cash.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 1000}, ""); err != nil {
		t.Fatalf("оплата 100 из лимита 150 допустима: %v", err)
	}
	// Ещё 600 баллов = 60 сомони: кумулятивно 160 > 150 → отказ.
	if _, err := cash.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 600}, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("кумулятивно свыше 50%% должно отклоняться, got %v", err)
	}
	// Ещё 500 баллов = 50 сомони: кумулятивно ровно 150 = 50% → ок.
	if _, err := cash.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 500}, ""); err != nil {
		t.Fatalf("ровно 50%% допустимо: %v", err)
	}
}

// TestPurgePointHistory24Months — очистка истории баллов (Q-029, BR-030): удаляются только
// потреблённые лоты (remaining = 0) старше 24 месяцев; активные и недавние сохраняются.
func TestPurgePointHistory24Months(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	now := time.Now().UTC()
	old := now.AddDate(-3, 0, 0)    // 3 года назад (старше 24 мес)
	recent := now.AddDate(0, -1, 0) // месяц назад

	mustExec(t, db, &cashier.PointLot{CenterID: center, StudentID: students[0], Amount: 100, Remaining: 0, GrantedAt: old, CreatedAt: old})       // удалить
	mustExec(t, db, &cashier.PointLot{CenterID: center, StudentID: students[0], Amount: 100, Remaining: 50, GrantedAt: old, CreatedAt: old})      // активный — оставить
	mustExec(t, db, &cashier.PointLot{CenterID: center, StudentID: students[0], Amount: 100, Remaining: 0, GrantedAt: recent, CreatedAt: recent}) // недавний — оставить

	n, err := cash.PurgePointHistory(ctx, actor(), center, now)
	if err != nil || n != 1 {
		t.Fatalf("должен удалиться 1 старый потреблённый лот, got n=%d err=%v", n, err)
	}
	var cnt int64
	db.Raw("SELECT count(*) FROM point_lots WHERE center_id = ?", center).Scan(&cnt)
	if cnt != 2 {
		t.Fatalf("должно остаться 2 лота (старый активный + недавний потреблённый), got %d", cnt)
	}
	// Повторный прогон идемпотентен — удалять больше нечего.
	if n2, err := cash.PurgePointHistory(ctx, actor(), center, now); err != nil || n2 != 0 {
		t.Fatalf("повторная очистка должна удалить 0, got n=%d err=%v", n2, err)
	}
}
