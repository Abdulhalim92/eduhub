package scheduler

import (
	"context"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"golang.org/x/sync/errgroup"
)

// EnumerateFunc возвращает идентификаторы всех центров для перебора задачей.
type EnumerateFunc = func(context.Context) ([]int64, error)

// ChargeGenerator создаёт ежемесячные начисления по центру за период (cashier, BR-029).
type ChargeGenerator interface {
	GenerateMonthlyCharges(ctx context.Context, actor audit.Actor, centerID int64, period string) (int, error)
}

// PointsBurner гасит просроченные баллы центра (cashier, BR-030).
type PointsBurner interface {
	BurnExpiredPoints(ctx context.Context, actor audit.Actor, centerID int64) (int, error)
}

// SubscriptionRecomputer пересчитывает состояние подписки центра (centers, BR-034).
type SubscriptionRecomputer interface {
	RecomputeSubscriptionState(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (string, bool, error)
}

// systemActor — автор плановых действий: система без учётной записи (UID 0).
func systemActor() audit.Actor { return audit.Actor{Name: "Система", Role: "system"} }

// PerCenterJob строит задачу, которая перебирает все центры и выполняет process по каждому с
// ограниченной параллельностью. Ошибка одного центра логируется и не прерывает остальные (повтор —
// на следующем прогоне планировщика).
func PerCenterJob(name string, limit int, enumerate EnumerateFunc, process func(context.Context, int64) error) Job {
	return Job{Name: name, Run: func(ctx context.Context) error {
		ids, err := enumerate(ctx)
		if err != nil {
			return err
		}
		g, gctx := errgroup.WithContext(ctx)
		g.SetLimit(limit)
		for _, id := range ids {
			g.Go(func() error {
				if err := process(gctx, id); err != nil {
					slog.Error("scheduler per-center", "job", name, "center", id, "error", err)
				}
				return nil // ошибка центра не отменяет остальные центры
			})
		}
		return g.Wait()
	}}
}

// MonthlyChargesJob — задача ежемесячных начислений (BR-029). period возвращает текущий месяц ГГГГ-ММ
// в бизнес-календаре центра. Идемпотентность обеспечивает cashier (повтор периода не дублирует).
func MonthlyChargesJob(limit int, enumerate EnumerateFunc, gen ChargeGenerator, period func() string) Job {
	return PerCenterJob("charges.monthly", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := gen.GenerateMonthlyCharges(ctx, systemActor(), id, period())
		return err
	})
}

// BurnPointsJob — задача сгорания просроченных баллов (BR-030). Идемпотентна (сгоревший лот имеет
// remaining = 0).
func BurnPointsJob(limit int, enumerate EnumerateFunc, burner PointsBurner) Job {
	return PerCenterJob("points.burn", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := burner.BurnExpiredPoints(ctx, systemActor(), id)
		return err
	})
}

// SubscriptionJob — задача пересчёта состояния подписки (BR-034). now — текущий момент в UTC.
// Идемпотентна (без изменения состояния ничего не пишет).
func SubscriptionJob(limit int, enumerate EnumerateFunc, rec SubscriptionRecomputer, now func() time.Time) Job {
	return PerCenterJob("subscription.recompute", limit, enumerate, func(ctx context.Context, id int64) error {
		_, _, err := rec.RecomputeSubscriptionState(ctx, systemActor(), id, now())
		return err
	})
}
