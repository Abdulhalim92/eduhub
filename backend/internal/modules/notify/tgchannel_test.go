package notify

import (
	"context"
	"errors"
	"testing"
)

type fakeSender struct {
	chatID int64
	text   string
}

func (f *fakeSender) SendMessage(_ context.Context, chatID int64, text string) error {
	f.chatID, f.text = chatID, text
	return nil
}

func TestTelegramChannelSendsToLinkedChat(t *testing.T) {
	snd := &fakeSender{}
	ch := NewTelegramChannel(snd, func(_ context.Context, accountID int64) (int64, bool, error) {
		if accountID == 7 {
			return 555, true, nil
		}
		return 0, false, nil
	})
	if ch.Name() != "telegram" {
		t.Fatalf("имя канала = %s", ch.Name())
	}
	// Привязанный аккаунт → доставка в его чат.
	if err := ch.Send(context.Background(), Recipient{AccountID: 7}, "тело"); err != nil {
		t.Fatalf("отправка: %v", err)
	}
	if snd.chatID != 555 || snd.text != "тело" {
		t.Fatalf("доставка не в тот чат: %+v", snd)
	}
	// Непривязанный аккаунт → ошибка (уведомление останется failed до привязки).
	if err := ch.Send(context.Background(), Recipient{AccountID: 9}, "тело"); !errors.Is(err, errNoTelegramLink) {
		t.Fatalf("ожидалась ошибка «нет привязки», got %v", err)
	}
}
