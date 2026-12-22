package centers

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
)

// Состояния подписки центра (BR-034). Независимы от Center.Status (решение платформы, ADR 0024).
const (
	SubActive   = "active"    // оплаченный период действует, либо бесплатный тариф (expires_at = NULL)
	SubGrace    = "grace"     // льготный срок 7 суток после окончания: доступ сохраняется
	SubReadOnly = "read_only" // следующие 7 суток: запись запрещена
	// SubSuspend — устаревшее состояние (вход закрыт через 30 суток). По сроку больше не наступает;
	// центры, оставшиеся в нём, воркер переводит на «Старт». Значение остаётся в CHECK таблицы.
	SubSuspend = "suspended"
)

const (
	graceDays    = 7 // льготный срок после окончания оплаченного периода (BR-034)
	readOnlyDays = 7 // срок режима «только чтение» до перехода на «Старт» (BR-034)
)

// CenterWritable сообщает, что центр доступен для изменений: не заблокирован платформой (BR-012) и
// подписка не в режиме «только чтение»/после блокировки (BR-034). Используется общим гейтом записи
// (middleware.CenterWritable). Читает уже сохранённое состояние подписки, которое ведёт планировщик.
func CenterWritable(status, subscriptionState string) bool {
	if status == "blocked" {
		return false
	}
	return subscriptionState != SubReadOnly && subscriptionState != SubSuspend
}

// SubscriptionState вычисляет состояние подписки по сроку окончания и моменту now (BR-034).
// expiresAt = nil — бесплатный тариф «Старт», подписка не истекает (всегда active). После режима
// «только чтение» состояние остаётся read_only до перехода на «Старт» (см. DowngradeDue).
func SubscriptionState(expiresAt *time.Time, now time.Time) string {
	if expiresAt == nil {
		return SubActive
	}
	graceEnd := expiresAt.AddDate(0, 0, graceDays)
	switch {
	case now.Before(*expiresAt):
		return SubActive
	case now.Before(graceEnd):
		return SubGrace
	default:
		return SubReadOnly
	}
}

// DowngradeDue сообщает, что режим «только чтение» закончился и центр переводится на «Старт»
// (BR-034, BR-044). Граница включена: момент expires_at + 14 суток уже даёт переход.
func DowngradeDue(expiresAt *time.Time, now time.Time) bool {
	if expiresAt == nil {
		return false
	}
	return !now.Before(expiresAt.AddDate(0, 0, graceDays+readOnlyDays))
}

// RecomputeSubscriptionState пересчитывает состояние подписки центра от expires_at (BR-034) и, если
// оно изменилось, сохраняет новое значение и пишет запись в аудит. По окончании режима «только
// чтение» (а также для центров в устаревшем состоянии suspended) переводит центр на «Старт» —
// DowngradeToStart. Идемпотентно: без изменения — ничего не пишет. Вызывается планировщиком
// (cmd/worker) по каждому центру в своей транзакции. Возвращает актуальное состояние и признак изменения.
func (s *Service) RecomputeSubscriptionState(ctx context.Context, actor audit.Actor, id int64, now time.Time) (string, bool, error) {
	var (
		state   string
		changed bool
		down    *DowngradeResult
	)
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		c, err := s.repo.FindByIDTx(ctx, tx, id)
		if err != nil {
			return err
		}
		if DowngradeDue(c.ExpiresAt, now) || c.SubscriptionState == SubSuspend {
			down, err = s.downgradeToStartTx(ctx, tx, actor, id, now)
			if err != nil {
				return err
			}
			state, changed = SubActive, down.Changed
			return nil
		}
		was := c.SubscriptionState
		state = SubscriptionState(c.ExpiresAt, now)
		if state == was {
			return nil
		}
		c.SubscriptionState = state
		if err := s.repo.SaveTx(ctx, tx, c); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor:      actor,
			Action:     "subscription.state_changed",
			EntityType: "center",
			EntityID:   itoa(c.ID),
			EntityName: c.Name,
			Before:     map[string]any{"state": was},
			After:      map[string]any{"state": state},
			Reason:     "Пересчёт состояния подписки",
		}); err != nil {
			return err
		}
		changed = true
		return nil
	})
	if err != nil {
		return state, false, err
	}
	if down != nil && down.Changed {
		s.notifyDowngrade(ctx, down)
	}
	return state, changed, nil
}
