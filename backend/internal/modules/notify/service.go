// Package notify — ядро уведомлений (INT-NTF-010): событие → сообщение на языке получателя,
// идемпотентно по ключу события, доставка выбранным каналом. Реальные каналы (SMS/push/Telegram) —
// шаги 4.2/4.3; воркер/ретраи по расписанию — позже, повтор неудач здесь через триггер RetryFailed.
package notify

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// gatedChannels — каналы, управляемые пер-центровым тумблером интеграций (PLT-CTR-040).
var gatedChannels = map[string]bool{"sms": true, "telegram": true, "push": true}

// Service реализует отправку уведомлений.
type Service struct {
	repo     *Repository
	channels map[string]Channel
	audit    *audit.Recorder
	gate     func(ctx context.Context, centerID int64, kind string) bool
}

// NewService создаёт сервис уведомлений с реестром каналов.
func NewService(repo *Repository, channels map[string]Channel, rec *audit.Recorder) *Service {
	return &Service{repo: repo, channels: channels, audit: rec}
}

// SetGate внедряет проверку пер-центрового тумблера интеграции (integrations.IsEnabled). Без гейта
// все каналы считаются включёнными (для тестов и платформенных уведомлений).
func (s *Service) SetGate(gate func(ctx context.Context, centerID int64, kind string) bool) {
	s.gate = gate
}

// channelEnabled сообщает, разрешён ли канал для центра: негейтируемые (log) всегда; гейтируемые —
// по тумблеру центра. Платформенные уведомления (без центра) не гейтируются.
func (s *Service) channelEnabled(ctx context.Context, channel string, centerID *int64) bool {
	if !gatedChannels[channel] || s.gate == nil || centerID == nil {
		return true
	}
	return s.gate(ctx, *centerID, channel)
}

// Notify отправляет уведомление идемпотентно по EventKey. Язык берётся из профиля получателя.
// Повтор с тем же ключом возвращает прежнее уведомление, не отправляя второго.
func (s *Service) Notify(ctx context.Context, req Request) (NotificationDTO, error) {
	ch, ok := s.channels[req.Channel]
	if !ok {
		return NotificationDTO{}, apierr.Field("Неизвестный канал уведомления", "channel", req.Channel)
	}
	// Канал выключен для центра тумблером интеграции — не отправляем и не сохраняем (PLT-CTR-040).
	if !s.channelEnabled(ctx, req.Channel, req.CenterID) {
		return NotificationDTO{Channel: req.Channel, EventKey: req.EventKey, Status: "skipped"}, nil
	}
	acc, err := s.repo.FindAccount(ctx, s.repo.DB(), req.AccountID)
	if err != nil {
		return NotificationDTO{}, err
	}
	lang := acc.Locale
	body, err := render(req.Template, lang, req.Data)
	if err != nil {
		return NotificationDTO{}, err
	}
	n := &Notification{
		AccountID: req.AccountID, CenterID: req.CenterID, EventKey: req.EventKey, Channel: req.Channel,
		TemplateKey: req.Template, Lang: lang, Body: body, Status: StatusPending, CreatedAt: time.Now().UTC(),
	}
	created, err := s.repo.CreateIfAbsent(ctx, s.repo.DB(), n)
	if err != nil {
		return NotificationDTO{}, err
	}
	if !created {
		// Дедуп: уведомление по этому событию уже есть — второго не отправляем.
		existing, err := s.repo.ByEventKey(ctx, s.repo.DB(), req.EventKey)
		if err != nil {
			return NotificationDTO{}, err
		}
		return toDTO(existing), nil
	}
	s.deliver(ctx, n, ch, Recipient{AccountID: acc.ID, Phone: acc.Phone, Locale: lang})
	if err := s.repo.Save(ctx, s.repo.DB(), n); err != nil {
		return NotificationDTO{}, err
	}
	return toDTO(n), nil
}

// deliver пытается отправить уведомление каналом и проставляет статус (sent/failed). Ошибка канала не
// теряет уведомление — остаётся failed для повтора (INT-NTF-010).
func (s *Service) deliver(ctx context.Context, n *Notification, ch Channel, to Recipient) {
	n.Attempts++
	if err := ch.Send(ctx, to, n.Body); err != nil {
		n.Status = StatusFailed
		return
	}
	now := time.Now().UTC()
	n.Status = StatusSent
	n.SentAt = &now
}

// RetryFailed повторяет отправку неотправленных уведомлений (триггер вместо воркера). Возвращает число
// успешно доставленных при этом повторе.
func (s *Service) RetryFailed(ctx context.Context) (int, error) {
	failed, err := s.repo.Failed(ctx)
	if err != nil {
		return 0, err
	}
	sent := 0
	for i := range failed {
		n := &failed[i]
		ch, ok := s.channels[n.Channel]
		if !ok {
			continue
		}
		acc, err := s.repo.FindAccount(ctx, s.repo.DB(), n.AccountID)
		if err != nil {
			return sent, err
		}
		s.deliver(ctx, n, ch, Recipient{AccountID: acc.ID, Phone: acc.Phone, Locale: n.Lang})
		if err := s.repo.Save(ctx, s.repo.DB(), n); err != nil {
			return sent, err
		}
		if n.Status == StatusSent {
			sent++
		}
	}
	if sent > 0 {
		_ = s.audit.Log(ctx, s.repo.DB(), audit.Event{
			Actor: audit.Actor{Name: "Уведомления", Role: "Система"}, Action: "notify.retry_run",
			EntityType: "platform", After: map[string]any{"sent": sent}, Reason: "Повтор отправки уведомлений",
		})
	}
	return sent, nil
}

// List возвращает уведомления получателя.
func (s *Service) List(ctx context.Context, accountID int64) ([]NotificationDTO, error) {
	rows, err := s.repo.ListByAccount(ctx, accountID)
	if err != nil {
		return nil, err
	}
	out := make([]NotificationDTO, 0, len(rows))
	for i := range rows {
		out = append(out, toDTO(&rows[i]))
	}
	return out, nil
}
