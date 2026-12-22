package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/scheduler"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func setExpires(t *testing.T, db *gorm.DB, center int64, at time.Time) {
	t.Helper()
	if err := db.Exec("UPDATE centers SET expires_at = ? WHERE id = ?", at, center).Error; err != nil {
		t.Fatalf("set expires: %v", err)
	}
}

func subState(t *testing.T, db *gorm.DB, center int64) string {
	t.Helper()
	var s string
	if err := db.Raw("SELECT subscription_state FROM centers WHERE id = ?", center).Scan(&s).Error; err != nil {
		t.Fatalf("read subscription_state: %v", err)
	}
	return s
}

// TestBR_034_RecomputeTransitions — пересчёт состояния подписки проходит active→grace→read_only→
// suspended по мере удаления now от expires_at; без смены состояния пересчёт идемпотентен (нет аудита).
func TestBR_034_RecomputeTransitions(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	svc := newCenters(db)
	seedStartPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)

	expires := time.Date(2026, 6, 1, 0, 0, 0, 0, time.UTC)
	setExpires(t, db, center, expires)

	// active == уже active (default) → без изменения и без аудита.
	if st, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, -1)); err != nil || changed || st != centers.SubActive {
		t.Fatalf("active: st=%q changed=%v err=%v", st, changed, err)
	}
	// grace → изменение + аудит.
	if st, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, 2)); err != nil || !changed || st != centers.SubGrace {
		t.Fatalf("grace: st=%q changed=%v err=%v", st, changed, err)
	}
	// Повтор на том же now — идемпотентно (нет изменения).
	if _, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, 2)); err != nil || changed {
		t.Fatalf("повтор grace должен быть идемпотентен: changed=%v err=%v", changed, err)
	}
	// read_only.
	if st, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, 10)); err != nil || !changed || st != centers.SubReadOnly {
		t.Fatalf("read_only: st=%q changed=%v err=%v", st, changed, err)
	}
	// День 14 — ещё read_only; день 14 + момент — переход на «Старт» (active, тариф start).
	if st, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, 14).Add(-time.Second)); err != nil || changed || st != centers.SubReadOnly {
		t.Fatalf("день 14: st=%q changed=%v err=%v", st, changed, err)
	}
	if st, changed, err := svc.RecomputeSubscriptionState(ctx, actor(), center, expires.AddDate(0, 0, 14)); err != nil || !changed || st != centers.SubActive {
		t.Fatalf("переход: st=%q changed=%v err=%v", st, changed, err)
	}
	if subState(t, db, center) != centers.SubActive {
		t.Fatalf("итоговое состояние в БД = %q, ожидалось active", subState(t, db, center))
	}
	// Две смены состояния → две записи аудита; переход пишет center.downgraded_to_start.
	if n := auditCount(t, db, "subscription.state_changed"); n != 2 {
		t.Fatalf("ожидалось 2 записи аудита subscription.state_changed, got %d", n)
	}
}

// TestBR_034_ReadOnlyBlocksWrite — в режиме «только чтение» касса центра отклоняет запись (CONFLICT);
// активная подписка пишет свободно.
func TestBR_034_ReadOnlyBlocksWrite(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	centersSvc := newCenters(db)
	cash := newCashier(db)

	// Контроль: центр без срока окончания (active) открывает смену.
	active := makeCenter(t, db, "pro", 0, 0, 0)
	if _, err := cash.OpenShift(ctx, actor(), active, cashier.OpenShiftRequest{CashierName: "Касса 1"}); err != nil {
		t.Fatalf("активный центр должен открывать смену: %v", err)
	}

	// Центр с окончанием 10 дней назад → сейчас режим «только чтение» (grace 7д прошёл, 30д ещё нет).
	ro := makeCenter(t, db, "pro", 0, 0, 0)
	setExpires(t, db, ro, time.Now().UTC().AddDate(0, 0, -10))
	if st, _, err := centersSvc.RecomputeSubscriptionState(ctx, actor(), ro, time.Now().UTC()); err != nil || st != centers.SubReadOnly {
		t.Fatalf("ожидался read_only: st=%q err=%v", st, err)
	}
	if _, err := cash.OpenShift(ctx, actor(), ro, cashier.OpenShiftRequest{CashierName: "Касса 2"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("в режиме «только чтение» открытие смены должно давать CONFLICT, got %v", err)
	}
}

// TestSchedulerChargesJobAcrossCenters — задача ежемесячных начислений перебирает центры и создаёт
// начисления; повторный прогон не дублирует (идемпотентность через cashier).
func TestSchedulerChargesJobAcrossCenters(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)

	repo := centers.NewRepository(db)
	job := scheduler.MonthlyChargesJob(2, repo.AllCenterIDs, newCashier(db), curPeriod)

	if err := job.Run(ctx); err != nil {
		t.Fatalf("прогон задачи начислений: %v", err)
	}
	if got := chargeCount(t, db, center); got != int64(len(students)) {
		t.Fatalf("после прогона должно быть %d начислений, got %d", len(students), got)
	}
	// Повтор — без дублей.
	if err := job.Run(ctx); err != nil {
		t.Fatalf("повторный прогон: %v", err)
	}
	if got := chargeCount(t, db, center); got != int64(len(students)) {
		t.Fatalf("повтор не должен дублировать: %d начислений, ожидалось %d", got, len(students))
	}
}

// TestSchedulerBurnPointsJob — задача сгорания баллов гасит просроченные лоты по всем центрам.
func TestSchedulerBurnPointsJob(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	ctx := context.Background()

	expired := seedLot(t, db, center, students[0], 40, time.Date(2020, 1, 1, 0, 0, 0, 0, time.UTC))
	fresh := seedLot(t, db, center, students[0], 60, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	repo := centers.NewRepository(db)
	job := scheduler.BurnPointsJob(2, repo.AllCenterIDs, newCashier(db))
	if err := job.Run(ctx); err != nil {
		t.Fatalf("прогон задачи сгорания: %v", err)
	}
	if lotRemaining(t, db, expired) != 0 || lotRemaining(t, db, fresh) != 60 {
		t.Fatalf("сгореть должен только истёкший лот: expired=%d fresh=%d", lotRemaining(t, db, expired), lotRemaining(t, db, fresh))
	}
	if auditCount(t, db, "points.burned") != 1 {
		t.Fatal("должна быть запись аудита points.burned")
	}
}

// TestSchedulerSubscriptionJob — задача пересчёта подписки проставляет центру актуальное состояние.
func TestSchedulerSubscriptionJob(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)
	seedStartPlan(t, db)
	setExpires(t, db, center, time.Now().UTC().AddDate(0, 0, -60)) // давно истёк → переход на «Старт»

	repo := centers.NewRepository(db)
	job := scheduler.SubscriptionJob(2, repo.AllCenterIDs, newCenters(db), func() time.Time { return time.Now().UTC() })
	if err := job.Run(ctx); err != nil {
		t.Fatalf("прогон задачи подписки: %v", err)
	}
	if st := subState(t, db, center); st != centers.SubActive {
		t.Fatalf("состояние подписки = %q, ожидалось active (центр на «Старте»)", st)
	}
}

// TestSchedulerLeaderLock — при захваченном advisory-lock другой экземпляр планировщика пропускает
// прогон (не лидер); после снятия блокировки прогон выполняется.
func TestSchedulerLeaderLock(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	const key = int64(987654)

	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	conn, err := sqlDB.Conn(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()

	var held bool
	if err := conn.QueryRowContext(ctx, "SELECT pg_try_advisory_lock($1)", key).Scan(&held); err != nil || !held {
		t.Fatalf("не удалось захватить лок в тесте: held=%v err=%v", held, err)
	}

	s := scheduler.New(db, time.Hour, key, nil)
	ran, err := s.RunOnce(ctx)
	if err != nil || ran {
		t.Fatalf("при захваченном локе прогон не должен состояться: ran=%v err=%v", ran, err)
	}

	// Снимаем блокировку — теперь планировщик становится лидером.
	if _, err := conn.ExecContext(ctx, "SELECT pg_advisory_unlock($1)", key); err != nil {
		t.Fatal(err)
	}
	ran, err = s.RunOnce(ctx)
	if err != nil || !ran {
		t.Fatalf("после снятия лока прогон должен состояться: ran=%v err=%v", ran, err)
	}
}
