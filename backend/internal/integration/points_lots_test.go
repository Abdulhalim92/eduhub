package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// TestBR_030_ExpiredLotNotSpendable — истёкший, ещё не сожжённый лот нельзя потратить: списание идёт из активного,
// нехватка активных баллов → POINTS_INSUFFICIENT без списаний, сгорание затем гасит истёкший лот.
func TestBR_030_ExpiredLotNotSpendable(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)

	expired := seedLot(t, db, center, students[0], 100, time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC))
	active := seedLot(t, db, center, students[0], 100, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	if _, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 150,
	}, ""); asAPIError(t, err).Code != apierr.CodePointsInsufficient {
		t.Fatalf("150 при 100 активных → POINTS_INSUFFICIENT, got %v", err)
	}
	if lotRemaining(t, db, expired) != 100 || lotRemaining(t, db, active) != 100 || studentCoin(t, db, students[0]) != 200 {
		t.Fatalf("после отказа ничего не списано: expired=%d active=%d coin=%d",
			lotRemaining(t, db, expired), lotRemaining(t, db, active), studentCoin(t, db, students[0]))
	}

	if _, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 100,
	}, ""); err != nil {
		t.Fatalf("оплата баллами: %v", err)
	}
	if lotRemaining(t, db, expired) != 100 || lotRemaining(t, db, active) != 0 || studentCoin(t, db, students[0]) != 100 {
		t.Fatalf("списан активный лот: expired=%d active=%d coin=%d",
			lotRemaining(t, db, expired), lotRemaining(t, db, active), studentCoin(t, db, students[0]))
	}

	n, err := svc.BurnExpiredPoints(ctx, actor(), center)
	if err != nil || n != 100 {
		t.Fatalf("сгорание: n=%d err=%v (ожид 100)", n, err)
	}
	if lotRemaining(t, db, expired) != 0 || studentCoin(t, db, students[0]) != 0 {
		t.Fatalf("истёкший лот сожжён: expired=%d coin=%d", lotRemaining(t, db, expired), studentCoin(t, db, students[0]))
	}
}

// TestBR_030_ExpiredLotNotSpendableDiscount — то же для оплаты со скидкой баллами.
func TestBR_030_ExpiredLotNotSpendableDiscount(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	st := students[0]

	expired := seedLot(t, db, center, st, 100, time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC))
	active := seedLot(t, db, center, st, 100, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	req := cashier.ChargeRequest{StudentID: st, GroupID: &gid, Amount: money.FromSomoni(1000), Method: cashier.MethodCash, DiscountCoin: 150}
	if _, err := svc.Charge(ctx, actor(), center, req, "k-expired-1"); asAPIError(t, err).Code != apierr.CodePointsInsufficient {
		t.Fatalf("скидка 150 баллами при 100 активных → POINTS_INSUFFICIENT, got %v", err)
	}
	if lotRemaining(t, db, expired) != 100 || lotRemaining(t, db, active) != 100 {
		t.Fatalf("после отказа ничего не списано: expired=%d active=%d", lotRemaining(t, db, expired), lotRemaining(t, db, active))
	}
	req.DiscountCoin = 100
	if _, err := svc.Charge(ctx, actor(), center, req, "k-expired-2"); err != nil {
		t.Fatalf("оплата со скидкой: %v", err)
	}
	if lotRemaining(t, db, expired) != 100 || lotRemaining(t, db, active) != 0 {
		t.Fatalf("списан активный лот: expired=%d active=%d", lotRemaining(t, db, expired), lotRemaining(t, db, active))
	}
}

// seedLot вставляет лот баллов и синхронно увеличивает кэш students.coin. Возвращает id лота.
func seedLot(t *testing.T, db *gorm.DB, center, student int64, amount int, expires time.Time) int64 {
	t.Helper()
	var id int64
	err := db.Raw(`INSERT INTO point_lots (center_id, student_id, amount, remaining, granted_at, expires_at, source, note, created_at)
		VALUES (?, ?, ?, ?, now(), ?, 'test', '', now()) RETURNING id`,
		center, student, amount, amount, expires).Scan(&id).Error
	if err != nil {
		t.Fatalf("seed lot: %v", err)
	}
	if err := db.Exec("UPDATE students SET coin = coin + ? WHERE id = ?", amount, student).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

// seedCoinLot сеет лот баллов с дальним сроком (для тестов, где баллы задавались напрямую через coin).
func seedCoinLot(t *testing.T, db *gorm.DB, center, student int64, amount int) {
	t.Helper()
	seedLot(t, db, center, student, amount, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
}

func lotRemaining(t *testing.T, db *gorm.DB, id int64) int {
	t.Helper()
	var r int
	db.Raw("SELECT remaining FROM point_lots WHERE id = ?", id).Scan(&r)
	return r
}

// TestBR_030_FIFOSpend — списание баллов идёт по лотам в порядке срока (FIFO): 50 (раньше) + 80, трата 70
// → первый лот 0, второй 60.
func TestBR_030_FIFOSpend(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)

	lotA := seedLot(t, db, center, students[0], 50, time.Date(2030, 4, 1, 0, 0, 0, 0, time.UTC))
	lotB := seedLot(t, db, center, students[0], 80, time.Date(2030, 6, 1, 0, 0, 0, 0, time.UTC))

	// Курс по умолчанию 10 баллов/сомони → 70 баллов = 7 сомони.
	if _, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 70,
	}, ""); err != nil {
		t.Fatalf("оплата баллами: %v", err)
	}
	if lotRemaining(t, db, lotA) != 0 || lotRemaining(t, db, lotB) != 60 {
		t.Fatalf("FIFO: лот A=%d (ожид 0), лот B=%d (ожид 60)", lotRemaining(t, db, lotA), lotRemaining(t, db, lotB))
	}
}

// TestCTR_FIN_030_PayWithPoints — оплата месяца баллами уменьшает долг по зафиксированному курсу.
func TestCTR_FIN_030_PayWithPoints(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 6, 1, 0, 0, 0, 0, time.UTC))

	p, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 500,
	}, "")
	if err != nil {
		t.Fatalf("оплата баллами: %v", err)
	}
	// Курс 10 → 500 баллов = 50 сомони; долг 300 − 50 = 250.
	if p.Final != money.FromSomoni(50) || p.DiscountCoin != 500 || p.Method != cashier.MethodPoints {
		t.Fatalf("запись оплаты баллами неверна (курс фиксируется): %+v", p)
	}
	if outstandingOf(t, svc, center, students[0], period) != money.FromSomoni(250) {
		t.Fatalf("долг должен быть 250, got %v", outstandingOf(t, svc, center, students[0], period))
	}
}

// TestCTR_FIN_030_OverBalanceAndDebt — трата сверх остатка баллов или сверх долга месяца отклоняется.
func TestCTR_FIN_030_OverBalanceAndDebt(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 100, time.Date(2030, 6, 1, 0, 0, 0, 0, time.UTC))

	// Сверх остатка баллов (есть 100, тратим 200).
	if _, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[0], GroupID: gid, Period: period, Points: 200,
	}, ""); asAPIError(t, err).Code != apierr.CodePointsInsufficient {
		t.Fatalf("сверх остатка баллов → POINTS_INSUFFICIENT, got %v", err)
	}
	// Сверх долга: долг 300 → максимум 3000 баллов (курс 10). Начисление маленькое: 50 сомони.
	mkCharge(t, svc, center, students[1], gid, "2026-05", 50)
	seedLot(t, db, center, students[1], 1000, time.Date(2030, 6, 1, 0, 0, 0, 0, time.UTC))
	if _, err := svc.PayWithPoints(ctx, actor(), center, cashier.PayPointsRequest{
		StudentID: students[1], GroupID: gid, Period: "2026-05", Points: 1000, // 100 сомони > долг 50
	}, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("сверх долга → VALIDATION, got %v", err)
	}
}

// TestBR_030_Burn — истёкший лот сгорает: остаток обнуляется, кэш уменьшается; повтор идемпотентен.
func TestBR_030_Burn(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	expired := seedLot(t, db, center, students[0], 40, time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC))
	fresh := seedLot(t, db, center, students[0], 60, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	n, err := svc.BurnExpiredPoints(ctx, actor(), center)
	if err != nil || n != 40 {
		t.Fatalf("сгорание: n=%d err=%v (ожид 40)", n, err)
	}
	if lotRemaining(t, db, expired) != 0 || lotRemaining(t, db, fresh) != 60 {
		t.Fatalf("сгорел только истёкший лот: expired=%d fresh=%d", lotRemaining(t, db, expired), lotRemaining(t, db, fresh))
	}
	if studentCoin(t, db, students[0]) != 60 {
		t.Fatalf("кэш баллов должен стать 60, got %d", studentCoin(t, db, students[0]))
	}
	if auditCount(t, db, "points.burned") != 1 {
		t.Fatal("должна быть запись аудита points.burned")
	}
	// Повтор — ничего не сгорает.
	n2, err := svc.BurnExpiredPoints(ctx, actor(), center)
	if err != nil || n2 != 0 {
		t.Fatalf("повтор сгорания должен быть 0: n=%d err=%v", n2, err)
	}
}

// TestCTR_FIN_030_GrantCreatesLot — начисление баллов (касса-грант через cabinet) создаёт лот.
func TestCTR_FIN_030_GrantCreatesLot(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, _, _, students := journalGroup(t, db)
	ctx := context.Background()
	if _, err := cab.GrantCoin(ctx, actor(), center, students[0], 25, "за успехи в учёбе"); err != nil {
		t.Fatalf("начисление: %v", err)
	}
	var lots int64
	db.Raw("SELECT count(*) FROM point_lots WHERE student_id = ? AND remaining = 25", students[0]).Scan(&lots)
	if lots != 1 {
		t.Fatalf("начисление должно создать лот, got %d", lots)
	}
	if studentCoin(t, db, students[0]) != 25 {
		t.Fatalf("кэш баллов должен быть 25, got %d", studentCoin(t, db, students[0]))
	}
}
