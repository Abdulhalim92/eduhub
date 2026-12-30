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

// PointHistoryPurger удаляет потреблённые лоты баллов старше срока хранения (cashier, BR-030).
type PointHistoryPurger interface {
	PurgePointHistory(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error)
}

// AutoCoinRuleRunner исполняет автоправила начисления баллов (cashier, CTR-CIN-010).
type AutoCoinRuleRunner interface {
	RunAutoCoinRules(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error)
}

// SubscriptionRecomputer пересчитывает состояние подписки центра (centers, BR-034).
type SubscriptionRecomputer interface {
	RecomputeSubscriptionState(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (string, bool, error)
}

// ScheduledDowngradeApplier применяет запланированное понижение тарифа по истечении периода (billing).
type ScheduledDowngradeApplier interface {
	ApplyScheduledDowngrade(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (bool, error)
}

// OverdueReminder шлёт напоминания по просроченным счетам центра (billing, PLT-BIL-060).
type OverdueReminder interface {
	RemindOverdue(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error)
}

// AchievementsComputer считает достижения центра за прошлый месяц (achievements, BR-052).
type AchievementsComputer interface {
	ComputeMonthlyAchievements(ctx context.Context, centerID int64, now time.Time) (int, error)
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

// PointsHistoryCleanupJob — задача очистки истории баллов (BR-030): удаляет потреблённые лоты
// старше 24 месяцев. Идемпотентна (нечего удалять — ничего не делает).
func PointsHistoryCleanupJob(limit int, enumerate EnumerateFunc, purger PointHistoryPurger, now func() time.Time) Job {
	return PerCenterJob("points.history_cleanup", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := purger.PurgePointHistory(ctx, systemActor(), id, now())
		return err
	})
}

// AutoCoinRulesJob — задача ночного исполнения автоправил баллов (CTR-CIN-010). Идемпотентна
// (награда за период выдаётся один раз).
func AutoCoinRulesJob(limit int, enumerate EnumerateFunc, runner AutoCoinRuleRunner, now func() time.Time) Job {
	return PerCenterJob("points.auto_rules", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := runner.RunAutoCoinRules(ctx, systemActor(), id, now())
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

// InvoiceReminderJob — задача напоминаний по просроченным счетам (PLT-BIL-060). Идемпотентна
// (не чаще раза в сутки на счёт).
func InvoiceReminderJob(limit int, enumerate EnumerateFunc, r OverdueReminder, now func() time.Time) Job {
	return PerCenterJob("billing.reminders", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := r.RemindOverdue(ctx, systemActor(), id, now())
		return err
	})
}

// PlanDowngradeJob — задача применения запланированных понижений тарифа (PLT-TRF-020).
// Идемпотентна: без расписания или до истечения оплаченного периода ничего не делает.
func PlanDowngradeJob(limit int, enumerate EnumerateFunc, applier ScheduledDowngradeApplier, now func() time.Time) Job {
	return PerCenterJob("plan.downgrade", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := applier.ApplyScheduledDowngrade(ctx, systemActor(), id, now())
		return err
	})
}

// RevokedTokenPurger удаляет истёкшие записи отозванных токенов (auth).
type RevokedTokenPurger interface {
	PurgeExpiredRevoked(ctx context.Context, now time.Time) (int64, error)
}

// RevokedTokensCleanupJob чистит revoked_tokens с expires_at < now. Идемпотентна.
func RevokedTokensCleanupJob(purger RevokedTokenPurger, now func() time.Time) Job {
	return Job{Name: "auth.revoked_tokens_cleanup", Run: func(ctx context.Context) error {
		_, err := purger.PurgeExpiredRevoked(ctx, now())
		return err
	}}
}

// AchievementsJob — достижения учеников за прошлый месяц (LRN-PRN-050, BR-052). Идемпотентна: на каждом
// прогоне пересчитывает прошлый месяц, уже выданное не дублируется и не отзывается.
func AchievementsJob(limit int, enumerate EnumerateFunc, c AchievementsComputer, now func() time.Time) Job {
	return PerCenterJob("achievements.monthly", limit, enumerate, func(ctx context.Context, id int64) error {
		_, err := c.ComputeMonthlyAchievements(ctx, id, now())
		return err
	})
}

// InviteExpirer переводит просроченные приглашения в штат в «Истекло» (invites).
type InviteExpirer interface {
	ExpireDue(ctx context.Context, now time.Time) (int64, error)
}

// StaffInvitesExpiryJob — приглашения без ответа 7 дней истекают, место по лимиту освобождается (BR-041).
// Идемпотентна.
func StaffInvitesExpiryJob(e InviteExpirer, now func() time.Time) Job {
	return Job{Name: "staff.invites_expiry", Run: func(ctx context.Context) error {
		_, err := e.ExpireDue(ctx, now())
		return err
	}}
}
