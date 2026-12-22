package centers

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/planlimits"
	"gorm.io/gorm"
)

// StartPlanID — бесплатный тариф, на который центр переходит при неоплате подписки (BR-034, BR-044).
const StartPlanID = "start"

// RenewalCanceller отменяет открытые счета на продление центра в транзакции tx (реализует billing;
// billing импортирует centers, поэтому зависимость внедряется при сборке — без цикла импорта).
type RenewalCanceller interface {
	CancelRenewalsForNonPayment(ctx context.Context, tx *gorm.DB, actor audit.Actor, centerID int64) ([]string, error)
}

// PlanLimitsApplier приостанавливает ресурсы сверх лимитов тарифа (реализует planlimits.Service).
type PlanLimitsApplier interface {
	ApplyPlanLimits(ctx context.Context, tx *gorm.DB, actor audit.Actor, centerID int64,
		limits planlimits.Limits, reason planlimits.Reason) (planlimits.Result, error)
}

// DowngradeNotifier уведомляет владельца центра о переходе на «Старт» (вызывается после коммита).
type DowngradeNotifier interface {
	SendDowngradeNotice(ctx context.Context, centerID int64, ownerPhone string, suspendedStaff, suspendedBranches int, storageOver bool) error
}

// SetDowngradeDeps внедряет отмену счетов и применение лимитов (сборка воркера/сервера).
func (s *Service) SetDowngradeDeps(c RenewalCanceller, l PlanLimitsApplier) {
	s.renewals, s.limits = c, l
}

// SetDowngradeNotifier внедряет доставку уведомления о переходе на «Старт».
func (s *Service) SetDowngradeNotifier(n DowngradeNotifier) { s.downNotifier = n }

// DowngradeResult — итог перехода на «Старт».
type DowngradeResult struct {
	Changed          bool
	CenterID         int64
	OwnerPhone       string
	CancelledInvoice []string
	Limits           planlimits.Result
}

// DowngradeToStart переводит центр на «Старт» при неоплате подписки (BR-034, BR-044) в одной
// транзакции: блокировка центра, смена тарифа и состояния, отмена счёта на продление, приостановка
// сверх лимитов «Старт», аудит. Идемпотентно: центр на «Старте» в состоянии active без срока не меняется.
func (s *Service) DowngradeToStart(ctx context.Context, actor audit.Actor, id int64, now time.Time) (*DowngradeResult, error) {
	var res *DowngradeResult
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		res, err = s.downgradeToStartTx(ctx, tx, actor, id, now)
		return err
	})
	if err != nil {
		return nil, err
	}
	if res.Changed {
		s.notifyDowngrade(ctx, res)
	}
	return res, nil
}

func (s *Service) downgradeToStartTx(ctx context.Context, tx *gorm.DB, actor audit.Actor, id int64, now time.Time) (*DowngradeResult, error) {
	if s.renewals == nil || s.limits == nil {
		return nil, errors.New("centers: зависимости перехода на «Старт» не внедрены")
	}
	c, err := s.repo.FindForUpdateTx(ctx, tx, id)
	if err != nil {
		return nil, err
	}
	res := &DowngradeResult{CenterID: id, OwnerPhone: c.Phone}
	if c.PlanID == StartPlanID && c.SubscriptionState == SubActive && c.ExpiresAt == nil {
		return res, nil
	}
	// Пока ждали блокировку, оплата могла продлить подписку: тогда перехода нет.
	if c.SubscriptionState != SubSuspend && !DowngradeDue(c.ExpiresAt, now) {
		return res, nil
	}

	var lim struct {
		Staff, Branches, Storage int
	}
	if err := tx.WithContext(ctx).Raw(
		"SELECT limit_staff AS staff, limit_branches AS branches, limit_storage_gb AS storage FROM plans WHERE id = ?", StartPlanID).
		Scan(&lim).Error; err != nil {
		return nil, fmt.Errorf("centers: лимиты тарифа «Старт»: %w", err)
	}
	if lim.Staff == 0 && lim.Branches == 0 && lim.Storage == 0 {
		return nil, errors.New("centers: тариф «Старт» не найден")
	}

	wasPlan, wasState := c.PlanID, c.SubscriptionState
	res.CancelledInvoice, err = s.renewals.CancelRenewalsForNonPayment(ctx, tx, actor, id)
	if err != nil {
		return nil, err
	}
	if err := tx.WithContext(ctx).Exec(`UPDATE centers SET plan_id = ?, subscription_state = ?, expires_at = NULL,
		scheduled_plan_id = NULL, reminded = FALSE, downgraded_at = ?, updated_at = now() WHERE id = ?`,
		StartPlanID, SubActive, now.UTC(), id).Error; err != nil {
		return nil, fmt.Errorf("centers: переход на «Старт»: %w", err)
	}
	res.Limits, err = s.limits.ApplyPlanLimits(ctx, tx, actor, id,
		planlimits.Limits{Staff: lim.Staff, Branches: lim.Branches, StorageGB: lim.Storage}, planlimits.ReasonDowngrade)
	if err != nil {
		return nil, err
	}
	if wasPlan != StartPlanID {
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "plan.changed", EntityType: "center", EntityID: itoa(id), EntityName: c.Name,
			Before: map[string]any{"plan": wasPlan}, After: map[string]any{"plan": StartPlanID},
			Reason: "Неоплата подписки: переход на «Старт»",
		}); err != nil {
			return nil, err
		}
	}
	if err := s.audit.Log(ctx, tx, audit.Event{
		Actor: actor, Action: "center.downgraded_to_start", EntityType: "center", EntityID: itoa(id), EntityName: c.Name,
		Before: map[string]any{"plan": wasPlan, "state": wasState},
		After: map[string]any{
			"plan": StartPlanID, "state": SubActive, "cancelledInvoices": res.CancelledInvoice,
			"suspendedStaff": len(res.Limits.SuspendedStaff), "suspendedBranches": len(res.Limits.SuspendedBranches),
			"storageOver": res.Limits.StorageOver,
		},
		Reason: "Неоплата подписки",
	}); err != nil {
		return nil, err
	}
	res.Changed = true
	return res, nil
}

func (s *Service) notifyDowngrade(ctx context.Context, r *DowngradeResult) {
	if s.downNotifier == nil {
		return
	}
	if err := s.downNotifier.SendDowngradeNotice(ctx, r.CenterID, r.OwnerPhone,
		len(r.Limits.SuspendedStaff), len(r.Limits.SuspendedBranches), r.Limits.StorageOver); err != nil {
		slog.WarnContext(ctx, "downgrade notice failed", "center", r.CenterID, "error", err)
	}
}
