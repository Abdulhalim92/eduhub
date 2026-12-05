// Package modnotify — доставка владельцу центра уведомлений о решениях модерации каталога (PLT-MOD-030)
// через notify. Резолвит аккаунт владельца по телефону и шлёт по первому включённому каналу. Реализует
// интерфейс moderation.DecisionNotifier структурно (без импорта moderation — нет цикла).
package modnotify

import (
	"context"

	"github.com/line/eduhub-backend/internal/modules/notify"
)

// accountFinder резолвит аккаунт по цифрам телефона (реализует identity.Repository.AccountIDByDigits).
type accountFinder = func(ctx context.Context, phoneDigits string) (int64, bool, error)

// decisionTemplate сопоставляет решение модерации с шаблоном уведомления. Неизвестное решение не шлётся.
var decisionTemplate = map[string]string{
	"published": "moderation.published",
	"returned":  "moderation.returned",
	"rejected":  "moderation.rejected",
}

// Sender шлёт уведомление о решении модерации по первому включённому каналу из channels.
type Sender struct {
	notify   *notify.Service
	finder   accountFinder
	channels []string // порядок предпочтения, напр. ["telegram", "sms"]
}

// NewSender создаёт отправитель уведомлений модерации.
func NewSender(n *notify.Service, finder accountFinder, channels []string) *Sender {
	return &Sender{notify: n, finder: finder, channels: channels}
}

// NotifyDecision резолвит аккаунт владельца по телефону и доставляет уведомление о решении по первому
// включённому каналу (тумблер проверяет notify). Нет аккаунта/неизвестное решение/все каналы выключены —
// тихий no-op (nil). Дедуп по заявке+решению, чтобы повтор решения не слал дубль в тот же момент.
func (s *Sender) NotifyDecision(ctx context.Context, centerID int64, ownerPhone, branch, decision, reason string) error {
	template, ok := decisionTemplate[decision]
	if !ok || ownerPhone == "" {
		return nil
	}
	accID, found, err := s.finder(ctx, digitsOnly(ownerPhone))
	if err != nil || !found {
		return err
	}
	cid := centerID
	data := map[string]string{"branch": branch, "reason": reason}
	for _, ch := range s.channels {
		res, err := s.notify.Notify(ctx, notify.Request{
			EventKey:  "moderation_decision:" + decision + ":" + branch + ":" + ch,
			AccountID: accID, CenterID: &cid, Channel: ch, Template: template, Data: data,
		})
		if err != nil {
			continue // неизвестный канал — пробуем следующий
		}
		if res.Status != "skipped" {
			return nil // канал включён — уведомление создано
		}
	}
	return nil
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
