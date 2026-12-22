package integration_test

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func countOf(t *testing.T, db *gorm.DB, query string, args ...any) int64 {
	t.Helper()
	var n int64
	if err := db.Raw(query, args...).Scan(&n).Error; err != nil {
		t.Fatal(err)
	}
	return n
}

func pointsState(t *testing.T, db *gorm.DB, center int64) (payments, remaining, audits int64) {
	t.Helper()
	payments = countOf(t, db, "SELECT count(*) FROM payments WHERE center_id = ? AND method = 'points'", center)
	remaining = countOf(t, db, "SELECT COALESCE(sum(remaining),0) FROM point_lots WHERE center_id = ?", center)
	audits = countOf(t, db, "SELECT count(*) FROM audit_log WHERE action = 'payment.points'")
	return
}

// Повтор с тем же Idempotency-Key возвращает прежний платёж и не списывает баллы второй раз.
func TestPayWithPoints_IdempotentReplay(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
	req := cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 200}

	p1, err := cash.PayWithPoints(ctx, actor(), center, req, "key-1")
	if err != nil {
		t.Fatal(err)
	}
	pay1, rem1, aud1 := pointsState(t, db, center)
	p2, err := cash.PayWithPoints(ctx, actor(), center, req, "key-1")
	if err != nil {
		t.Fatalf("повтор: %v", err)
	}
	pay2, rem2, aud2 := pointsState(t, db, center)
	if p1.ID != p2.ID || p1.ReceiptNo != p2.ReceiptNo {
		t.Fatalf("ответ повтора отличается: %+v vs %+v", p1, p2)
	}
	if pay1 != 1 || pay1 != pay2 || rem1 != 300 || rem1 != rem2 || aud1 != 1 || aud1 != aud2 {
		t.Fatalf("повтор изменил состояние: payments %d→%d, remaining %d→%d, audit %d→%d", pay1, pay2, rem1, rem2, aud1, aud2)
	}
	if studentCoin(t, db, students[0]) != 300 {
		t.Fatalf("coin должен быть 300, got %d", studentCoin(t, db, students[0]))
	}
}

// Параллельные запросы с одним ключом дают ровно одно списание.
func TestPayWithPoints_IdempotentConcurrent(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
	req := cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 200}

	const n = 6
	var wg sync.WaitGroup
	errs := make([]error, n)
	ids := make([]int64, n)
	for i := 0; i < n; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			p, err := cash.PayWithPoints(ctx, actor(), center, req, "key-par")
			errs[i], ids[i] = err, p.ID
		}(i)
	}
	wg.Wait()
	var okID int64
	for i := range errs {
		if errs[i] != nil {
			continue
		}
		if okID == 0 {
			okID = ids[i]
		}
		if ids[i] == 0 || ids[i] != okID {
			t.Fatalf("разные платежи в ответах: %v", ids)
		}
	}
	if okID == 0 {
		t.Fatalf("ни один запрос не успешен: %v", errs)
	}
	pay, rem, aud := pointsState(t, db, center)
	if pay != 1 || rem != 300 || aud != 1 {
		t.Fatalf("ожидалось одно списание: payments=%d remaining=%d audit=%d", pay, rem, aud)
	}
}

// Ошибка посреди операции откатывает захват ключа: после исправления запроса тот же ключ работает.
func TestPayWithPoints_FailedAttemptDoesNotHoldKey(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 3000, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	over := cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 1600}
	if _, err := cash.PayWithPoints(ctx, actor(), center, over, "key-err"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("ожидалась ошибка лимита 50%%, got %v", err)
	}
	if k := countOf(t, db, "SELECT count(*) FROM idempotency_keys WHERE key = 'key-err'"); k != 0 {
		t.Fatalf("ключ не должен остаться захваченным, got %d", k)
	}
	if pay, rem, aud := pointsState(t, db, center); pay != 0 || rem != 3000 || aud != 0 {
		t.Fatalf("неудачная попытка изменила состояние: %d %d %d", pay, rem, aud)
	}
	fixed := over
	fixed.Points = 500
	p, err := cash.PayWithPoints(ctx, actor(), center, fixed, "key-err")
	if err != nil || p.ID == 0 {
		t.Fatalf("исправленный запрос с тем же ключом: %+v / %v", p, err)
	}
}

// Пустой ключ — поведение без идемпотентности: каждый вызов создаёт платёж.
func TestPayWithPoints_EmptyKeyNotIdempotent(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
	req := cashier.PayPointsRequest{StudentID: students[0], GroupID: gid, Period: period, Points: 200}
	for i := 0; i < 2; i++ {
		if _, err := cash.PayWithPoints(ctx, actor(), center, req, ""); err != nil {
			t.Fatal(err)
		}
	}
	if pay, rem, _ := pointsState(t, db, center); pay != 2 || rem != 100 {
		t.Fatalf("payments=%d remaining=%d, ожидалось 2 и 100", pay, rem)
	}
	if k := countOf(t, db, "SELECT count(*) FROM idempotency_keys"); k != 0 {
		t.Fatalf("ключи не должны создаваться, got %d", k)
	}
}
