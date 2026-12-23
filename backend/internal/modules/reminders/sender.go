// Package reminders — доставка напоминаний об оплате через notify (PLT-BIL-060, Q-012). Резолвит аккаунт
// владельца центра по телефону и шлёт уведомление по первому включённому каналу. Реализует интерфейс
// billing.ReminderSender структурно (без импорта billing — нет цикла).
package reminders

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/modules/notify"
)

// accountFinder резолвит аккаунт по цифрам телефона (реализует identity.Repository.AccountIDByDigits).
type accountFinder = func(ctx context.Context, phoneDigits string) (int64, bool, error)

// NotifySender шлёт напоминания об оплате через notify по первому включённому каналу из channels.
type NotifySender struct {
	notify   *notify.Service
	finder   accountFinder
	channels []string // порядок предпочтения, напр. ["telegram", "sms"]
}

// NewNotifySender создаёт отправитель напоминаний.
func NewNotifySender(n *notify.Service, finder accountFinder, channels []string) *NotifySender {
	return &NotifySender{notify: n, finder: finder, channels: channels}
}

// SendInvoiceReminder резолвит аккаунт владельца по телефону и доставляет напоминание по первому
// включённому каналу (тумблер проверяет notify). sent=true — уведомление создано на включённом канале;
// false — аккаунта нет или все каналы выключены.
func (s *NotifySender) SendInvoiceReminder(ctx context.Context, centerID int64, ownerPhone, invoiceID string, amountSomoni money.Somoni, dueDate string) (bool, error) {
	if ownerPhone == "" {
		return false, nil
	}
	accID, ok, err := s.finder(ctx, digitsOnly(ownerPhone))
	if err != nil || !ok {
		return false, err
	}
	cid := centerID
	day := time.Now().UTC().Format("2006-01-02")
	data := map[string]string{"amount": amountSomoni.String(), "due": dueDate}
	for _, ch := range s.channels {
		res, err := s.notify.Notify(ctx, notify.Request{
			EventKey:  "invoice_reminder:" + invoiceID + ":" + day + ":" + ch,
			AccountID: accID, CenterID: &cid, Channel: ch, Template: "invoice.reminder", Data: data,
		})
		if err != nil {
			continue // неизвестный канал — пробуем следующий
		}
		if res.Status != "skipped" {
			return true, nil // канал включён — уведомление создано
		}
	}
	return false, nil
}

func digitsOnly(s string) string {
	b := make([]byte, 0, len(s))
	for i := 0; i < len(s); i++ {
		if s[i] >= '0' && s[i] <= '9' {
			b = append(b, s[i])
		}
	}
	return string(b)
}

// SendDowngradeNotice уведомляет владельца центра о переходе на «Старт» и приостановке сверх лимита
// (BR-034, BR-044). Адресат — владелец по телефону центра; у менеджера платформы нет аккаунта для
// адресации, поэтому ему уведомление не шлётся (виден в аудите и в DTO центра: downgradedAt).
func (s *NotifySender) SendDowngradeNotice(ctx context.Context, centerID int64, ownerPhone string, suspendedStaff, suspendedBranches int, storageOver bool) error {
	if ownerPhone == "" {
		return nil
	}
	accID, ok, err := s.finder(ctx, digitsOnly(ownerPhone))
	if err != nil || !ok {
		return err
	}
	cid := centerID
	data := map[string]string{"staff": strconv.Itoa(suspendedStaff), "branches": strconv.Itoa(suspendedBranches)}
	for _, ch := range s.channels {
		res, err := s.notify.Notify(ctx, notify.Request{
			EventKey:  "center_downgraded:" + strconv.FormatInt(centerID, 10) + ":" + time.Now().UTC().Format("2006-01-02") + ":" + ch,
			AccountID: accID, CenterID: &cid, Channel: ch, Template: "center.downgraded", Data: data,
		})
		if err != nil {
			continue
		}
		if res.Status != "skipped" {
			return nil
		}
	}
	return nil
}
