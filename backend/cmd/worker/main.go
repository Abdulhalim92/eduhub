// Command worker — плановые задачи платформы «Линия»: ежемесячные начисления (BR-029), сгорание
// баллов (BR-030) и пересчёт состояния подписки (BR-034). Запускается отдельно от cmd/api; лидер
// выбирается через advisory lock (ADR 0010), поэтому несколько экземпляров безопасны.
package main

import (
	"context"
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/database"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/scheduler"
)

// schedulerLockKey — ключ advisory-lock лидера планировщика (общий для всех экземпляров воркера).
const schedulerLockKey = 920001

// perCenterLimit — ограничение параллельности при переборе центров.
const perCenterLimit = 4

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	if err := run(); err != nil {
		slog.Error("fatal", "error", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}
	if err := migrate.Up(cfg.DatabaseURL); err != nil {
		return err
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	db, err := database.Open(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer func() { _ = database.Close(db) }()

	rec := audit.New()
	centersRepo := centers.NewRepository(db)
	centersSvc := centers.NewService(centersRepo, rec)
	cashierSvc := cashier.NewService(cashier.NewRepository(db), rec, idempotency.New(db))

	// Период начислений — текущий месяц в бизнес-календаре центра (A4, BR-029).
	curPeriod := func() string { return clock.MonthPeriod(time.Now()) }
	nowUTC := func() time.Time { return time.Now().UTC() }

	jobs := []scheduler.Job{
		scheduler.MonthlyChargesJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc, curPeriod),
		scheduler.BurnPointsJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc),
		scheduler.SubscriptionJob(perCenterLimit, centersRepo.AllCenterIDs, centersSvc, nowUTC),
	}

	s := scheduler.New(db, cfg.WorkerInterval, schedulerLockKey, jobs)
	slog.Info("worker started", "interval", cfg.WorkerInterval.String())
	s.Run(ctx)
	slog.Info("worker stopped")
	return nil
}
