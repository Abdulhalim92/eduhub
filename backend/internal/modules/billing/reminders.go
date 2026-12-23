package billing

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
)

// ReminderSender доставляет напоминание об оплате владельцу центра (PLT-BIL-060, Q-012). Реализуется
// адаптером поверх notify (резолвит аккаунт владельца по телефону, шлёт по включённому каналу на языке
// аккаунта); внедряется в сервер/воркер, чтобы billing не зависел от notify. sent=true — реально отправлено
// (аккаунт найден и канал включён); false — получатель не достижим (напоминание осталось в истории счёта).
type ReminderSender interface {
	SendInvoiceReminder(ctx context.Context, centerID int64, ownerPhone, invoiceID string, amountSomoni money.Somoni, dueDate string) (bool, error)
}

// SetReminderSender подключает доставку напоминаний (вызывается при сборке сервера/воркера).
func (s *Service) SetReminderSender(rs ReminderSender) { s.reminderSender = rs }

// RemindOverdue шлёт напоминания по просроченным открытым счетам центра (PLT-BIL-060, Q-012): не чаще
// раза в сутки на счёт (по reminded_at). Фиксирует событие в истории счёта; при наличии отправителя —
// доставляет владельцу (канал по тумблеру, язык аккаунта). Идемпотентно. Возвращает число напоминаний.
func (s *Service) RemindOverdue(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error) {
	invoices, err := s.repo.OpenInvoices(ctx, centerID)
	if err != nil {
		return 0, err
	}
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	count := 0
	ownerPhone := ""
	haveOwner := false
	for i := range invoices {
		inv := &invoices[i]
		if inv.DueAt == nil || !inv.DueAt.Before(now) {
			continue // не просрочен
		}
		if inv.RemindedAt != nil && !inv.RemindedAt.Before(today) {
			continue // уже напоминали сегодня
		}
		if !haveOwner {
			c, err := s.repo.Center(ctx, s.db, centerID)
			if err != nil {
				return count, err
			}
			ownerPhone = c.Phone
			haveOwner = true
		}
		reminded := now
		if err := s.db.Transaction(func(tx *gorm.DB) error {
			inv.RemindedAt = &reminded
			if err := s.repo.Save(ctx, tx, inv); err != nil {
				return err
			}
			return s.repo.AddEvent(ctx, tx, Event{InvoiceID: inv.ID, Type: "reminded", ActorName: actor.Name, ActorRole: actor.Role, Text: "Напоминание об оплате (по расписанию)"})
		}); err != nil {
			return count, err
		}
		if s.reminderSender != nil {
			due := ""
			if inv.DueAt != nil {
				due = inv.DueAt.Format("02.01.2006")
			}
			if _, err := s.reminderSender.SendInvoiceReminder(ctx, centerID, ownerPhone, inv.ID, inv.AmountDiram, due); err != nil {
				// Ошибка доставки не срывает напоминания по другим счетам — событие уже записано.
				slog.WarnContext(ctx, "invoice reminder delivery failed", "center", centerID, "invoice", inv.ID, "error", err)
			}
		}
		count++
	}
	return count, nil
}
