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
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/database"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/internal/modules/achievements"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/integrations"
	"github.com/line/eduhub-backend/internal/modules/invites"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/internal/modules/planlimits"
	"github.com/line/eduhub-backend/internal/modules/reminders"
	"github.com/line/eduhub-backend/internal/modules/telegram"
	"github.com/line/eduhub-backend/internal/scheduler"
	"github.com/line/eduhub-backend/pkg/smsgw"
	telegramapi "github.com/line/eduhub-backend/pkg/telegram"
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
	authSvc := auth.NewService(db, auth.NewRepository(db), auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL), rec, cfg.BcryptCost)
	cashierSvc := cashier.NewService(cashier.NewRepository(db), rec, idempotency.New(db))
	billingSvc := billing.NewService(billing.NewRepository(db), rec, idempotency.New(db))

	// Доставка напоминаний об оплате (PLT-BIL-060): notify с каналами по конфигу и тумблером
	// интеграций; аккаунт владельца резолвится по телефону центра. Без настроенных провайдеров работает
	// только лог-канал — напоминание остаётся в истории счёта.
	idRepo := identity.NewRepository(db)
	integrationsSvc := integrations.NewService(integrations.NewRepository(db), rec)
	notifyChannels := map[string]notify.Channel{"log": notify.LogChannel{}}
	if cfg.Integrations.SMSGatewayURL != "" {
		notifyChannels["sms"] = notify.NewSMSChannel(smsgw.New(cfg.Integrations.SMSGatewayURL, cfg.Integrations.SMSGatewayLogin, cfg.Integrations.SMSGatewayPassword))
	}
	if cfg.Integrations.TelegramBotToken != "" {
		tgSvc := telegram.NewService(telegram.NewRepository(db), idRepo.AccountIDByDigits)
		notifyChannels["telegram"] = notify.NewTelegramChannel(telegramapi.New(cfg.Integrations.TelegramBotToken), tgSvc.Resolve)
	}
	notifySvc := notify.NewService(notify.NewRepository(db), notifyChannels, rec)
	notifySvc.SetGate(integrationsSvc.IsEnabled)
	remindSender := reminders.NewNotifySender(notifySvc, idRepo.AccountIDByDigits, []string{"telegram", "sms"})
	billingSvc.SetReminderSender(remindSender)
	centersSvc.SetDowngradeDeps(billingSvc, planlimits.NewService(rec))
	centersSvc.SetDowngradeNotifier(remindSender)

	// Период начислений — текущий месяц в бизнес-календаре центра (A4, BR-029).
	curPeriod := func() string { return clock.MonthPeriod(time.Now()) }
	nowUTC := func() time.Time { return time.Now().UTC() }

	jobs := []scheduler.Job{
		scheduler.MonthlyChargesJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc, curPeriod),
		scheduler.BurnPointsJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc),
		scheduler.PointsHistoryCleanupJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc, nowUTC),
		scheduler.AutoCoinRulesJob(perCenterLimit, centersRepo.AllCenterIDs, cashierSvc, nowUTC),
		scheduler.SubscriptionJob(perCenterLimit, centersRepo.AllCenterIDs, centersSvc, nowUTC),
		scheduler.PlanDowngradeJob(perCenterLimit, centersRepo.AllCenterIDs, billingSvc, nowUTC),
		scheduler.InvoiceReminderJob(perCenterLimit, centersRepo.AllCenterIDs, billingSvc, nowUTC),
		scheduler.RevokedTokensCleanupJob(authSvc, nowUTC),
		scheduler.AchievementsJob(perCenterLimit, centersRepo.AllCenterIDs, achievements.NewService(achievements.NewRepository(db), identity.NewRepository(db)), nowUTC),
		scheduler.StaffInvitesExpiryJob(invites.NewService(invites.NewRepository(db), rec), nowUTC),
	}

	s := scheduler.New(db, cfg.WorkerInterval, schedulerLockKey, jobs)
	slog.Info("worker started", "interval", cfg.WorkerInterval.String())
	s.Run(ctx)
	slog.Info("worker stopped")
	return nil
}
