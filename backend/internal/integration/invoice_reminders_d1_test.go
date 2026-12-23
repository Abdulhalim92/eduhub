package integration_test

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"testing"
	"time"
)

// fakeReminder — тестовый отправитель напоминаний (реализует billing.ReminderSender структурно).
type fakeReminder struct{ calls []string }

func (f *fakeReminder) SendInvoiceReminder(_ context.Context, _ int64, _, invoiceID string, _ money.Somoni, _ string) (bool, error) {
	f.calls = append(f.calls, invoiceID)
	return true, nil
}

// TestInvoiceRemindersOverdue — напоминания по просроченным счетам (PLT-BIL-060, Q-012): просроченный
// счёт напоминается раз в сутки (событие в истории + вызов отправителя); не просроченный — нет; повтор
// в тот же день идемпотентен.
func TestInvoiceRemindersOverdue(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	fake := &fakeReminder{}
	bill.SetReminderSender(fake)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)

	inv, err := bill.RenewalInvoice(ctx, actor(), id)
	if err != nil {
		t.Fatalf("счёт на продление: %v", err)
	}
	now := time.Now().UTC()

	// Срок оплаты ещё не истёк (+7 дней) — напоминаний нет.
	if n, err := bill.RemindOverdue(ctx, actor(), id, now); err != nil || n != 0 {
		t.Fatalf("не просроченный счёт не должен напоминаться: n=%d err=%v", n, err)
	}
	if len(fake.calls) != 0 {
		t.Fatalf("отправитель не должен вызываться для не просроченного счёта: %+v", fake.calls)
	}

	// Просрочим счёт — одно напоминание (событие + вызов отправителя).
	db.Exec("UPDATE invoices SET due_at = ? WHERE id = ?", now.AddDate(0, 0, -1), inv.ID)
	n, err := bill.RemindOverdue(ctx, actor(), id, now)
	if err != nil || n != 1 {
		t.Fatalf("просроченный счёт должен дать 1 напоминание: n=%d err=%v", n, err)
	}
	if len(fake.calls) != 1 || fake.calls[0] != inv.ID {
		t.Fatalf("отправитель должен быть вызван для счёта %s: %+v", inv.ID, fake.calls)
	}

	// Повтор в тот же день — идемпотентно (не чаще раза в сутки).
	if n2, err := bill.RemindOverdue(ctx, actor(), id, now); err != nil || n2 != 0 {
		t.Fatalf("повтор в тот же день не должен напоминать: n=%d err=%v", n2, err)
	}
	if len(fake.calls) != 1 {
		t.Fatalf("отправитель не должен вызываться повторно, got %d", len(fake.calls))
	}
}
