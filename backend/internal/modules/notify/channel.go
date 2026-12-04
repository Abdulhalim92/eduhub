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

// smsGateway — контракт SMS-шлюза (реализует pkg/smsgw.Client).
type smsGateway interface {
	Send(ctx context.Context, phone, text string) error
}

// SMSChannel доставляет уведомление SMS через реальный шлюз (Q-032). Имя совпадает с видом интеграции.
type SMSChannel struct{ gw smsGateway }

// NewSMSChannel создаёт SMS-канал поверх клиента шлюза.
func NewSMSChannel(gw smsGateway) SMSChannel { return SMSChannel{gw: gw} }

// Name возвращает имя канала.
func (SMSChannel) Name() string { return "sms" }

// Send шлёт тело SMS на телефон получателя.
func (c SMSChannel) Send(ctx context.Context, to Recipient, body string) error {
	return c.gw.Send(ctx, to.Phone, body)
}

// telegramSender — контракт Bot API (реализует pkg/telegram.Client).
type telegramSender interface {
	SendMessage(ctx context.Context, chatID int64, text string) error
}

// chatResolver находит чат Telegram аккаунта (реализует telegram.Service).
type chatResolver func(ctx context.Context, accountID int64) (int64, bool, error)

// TelegramChannel доставляет уведомление в привязанный чат Telegram (INT-NTF-010). Без привязки чата
// доставка невозможна — возвращается ошибка (уведомление останется failed и добьётся после привязки).
type TelegramChannel struct {
	client  telegramSender
	resolve chatResolver
}

// NewTelegramChannel создаёт Telegram-канал.
func NewTelegramChannel(client telegramSender, resolve chatResolver) TelegramChannel {
	return TelegramChannel{client: client, resolve: resolve}
}

// Name возвращает имя канала.
func (TelegramChannel) Name() string { return "telegram" }

// Send доставляет тело в чат получателя, если он привязал Telegram.
func (c TelegramChannel) Send(ctx context.Context, to Recipient, body string) error {
	chatID, ok, err := c.resolve(ctx, to.AccountID)
	if err != nil {
		return err
	}
	if !ok {
		return errNoTelegramLink
	}
	return c.client.SendMessage(ctx, chatID, body)
}

// errNoTelegramLink — у получателя нет привязанного чата Telegram.
var errNoTelegramLink = errTelegram("получатель не привязал Telegram")

type errTelegram string

func (e errTelegram) Error() string { return string(e) }
