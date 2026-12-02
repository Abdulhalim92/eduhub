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
	SubGrace    = "grace"     // льготный срок 7 дней после окончания: доступ сохраняется
	SubReadOnly = "read_only" // после льготного срока и до блокировки входа: запись запрещена
	SubSuspend  = "suspended" // через 30 дней режима «только чтение»: вход блокируется
)

const (
	graceDays    = 7  // льготный срок после окончания оплаченного периода (BR-034)
	readOnlyDays = 30 // срок режима «только чтение» до блокировки входа (BR-034, A5)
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
// expiresAt = nil — бесплатный тариф «Старт», подписка не истекает (всегда active).
func SubscriptionState(expiresAt *time.Time, now time.Time) string {
	if expiresAt == nil {
		return SubActive
	}
	graceEnd := expiresAt.AddDate(0, 0, graceDays)
	readOnlyEnd := graceEnd.AddDate(0, 0, readOnlyDays)
	switch {
	case now.Before(*expiresAt):
		return SubActive
	case now.Before(graceEnd):
		return SubGrace
	case now.Before(readOnlyEnd):
		return SubReadOnly
	default:
		return SubSuspend
	}
}

// RecomputeSubscriptionState пересчитывает состояние подписки центра от expires_at (BR-034) и, если
// оно изменилось, сохраняет новое значение и пишет запись в аудит. Идемпотентно: без изменения —
// ничего не пишет. Вызывается планировщиком (cmd/worker) по каждому центру в своей транзакции.
// Возвращает актуальное состояние и признак изменения.
func (s *Service) RecomputeSubscriptionState(ctx context.Context, actor audit.Actor, id int64, now time.Time) (string, bool, error) {
	var (
		state   string
		changed bool
	)
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		c, err := s.repo.FindByIDTx(ctx, tx, id)
		if err != nil {
			return err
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
	return state, changed, err
}
