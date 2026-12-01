package notify

import (
	"context"
	"log/slog"
)

// Recipient — адресат уведомления для канала.
type Recipient struct {
	AccountID int64
	Phone     string
	Locale    string
}

// Channel доставляет уведомление по своему каналу (SMS/push/Telegram — шаги 4.2/4.3).
type Channel interface {
	Name() string
	Send(ctx context.Context, to Recipient, body string) error
}

// LogChannel — стаб-канал: «доставка» в лог (без реальной отправки).
type LogChannel struct{}

// Name возвращает имя канала.
func (LogChannel) Name() string { return "log" }

// Send имитирует доставку, записывая событие в лог (без PII тела).
func (LogChannel) Send(ctx context.Context, to Recipient, _ string) error {
	slog.InfoContext(ctx, "notify.send", "channel", "log", "account", to.AccountID, "locale", to.Locale)
	return nil
}
