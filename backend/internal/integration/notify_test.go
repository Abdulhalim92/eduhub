package integration_test

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"gorm.io/gorm"
)

// toggleChannel — тестовый канал: при fail=true возвращает ошибку (для проверки повтора).
type toggleChannel struct{ fail *bool }

func (toggleChannel) Name() string { return "log" }
func (c toggleChannel) Send(_ context.Context, _ notify.Recipient, _ string) error {
	if *c.fail {
		return errors.New("канал недоступен")
	}
	return nil
}

func newNotify(db *gorm.DB, fail *bool) *notify.Service {
	return notify.NewService(notify.NewRepository(db), map[string]notify.Channel{"log": toggleChannel{fail}}, audit.New())
}

var acctSeq int64

func seedAccount(t *testing.T, db *gorm.DB, locale string) int64 {
	t.Helper()
	acctSeq++
	var id int64
	phone := fmt.Sprintf("+99290%07d", acctSeq)
	err := db.Raw(`INSERT INTO accounts (phone, display_name, locale, status, created_at, updated_at)
		VALUES (?, 'Получатель', ?, 'active', now(), now()) RETURNING id`, phone, locale).Scan(&id).Error
	if err != nil {
		t.Fatalf("seed account: %v", err)
	}
	return id
}

// TestINT_NTF_010_Language — язык сообщения берётся из профиля получателя (accounts.locale).
func TestINT_NTF_010_Language(t *testing.T) {
	db, _ := freshDB(t)
	okFail := false
	svc := newNotify(db, &okFail)
	ctx := context.Background()

	tg := seedAccount(t, db, "tg")
	ru := seedAccount(t, db, "ru")

	nTg, err := svc.Notify(ctx, notify.Request{EventKey: "e-tg", AccountID: tg, Channel: "log", Template: "payment.accepted", Data: map[string]string{"amount": "300"}})
	if err != nil {
		t.Fatal(err)
	}
	if nTg.Lang != "tg" || nTg.Body == "" || !strings.Contains(nTg.Body, "Пардохт") {
		t.Fatalf("tg-получатель должен получить tg-текст: %+v", nTg)
	}
	nRu, err := svc.Notify(ctx, notify.Request{EventKey: "e-ru", AccountID: ru, Channel: "log", Template: "payment.accepted", Data: map[string]string{"amount": "300"}})
	if err != nil {
		t.Fatal(err)
	}
	if nRu.Lang != "ru" || !strings.Contains(nRu.Body, "Платёж принят") {
		t.Fatalf("ru-получатель должен получить ru-текст: %+v", nRu)
	}
}

// TestINT_NTF_010_Idempotent — повтор события с тем же ключом не создаёт второе уведомление.
func TestINT_NTF_010_Idempotent(t *testing.T) {
	db, _ := freshDB(t)
	okFail := false
	svc := newNotify(db, &okFail)
	ctx := context.Background()
	acc := seedAccount(t, db, "ru")

	req := notify.Request{EventKey: "evt-1", AccountID: acc, Channel: "log", Template: "payment.accepted", Data: map[string]string{"amount": "100"}}
	n1, err := svc.Notify(ctx, req)
	if err != nil {
		t.Fatal(err)
	}
	n2, err := svc.Notify(ctx, req)
	if err != nil || n2.ID != n1.ID {
		t.Fatalf("повтор ключа события должен вернуть то же уведомление: %+v / %+v / %v", n1, n2, err)
	}
	list, err := svc.List(ctx, acc)
	if err != nil || len(list) != 1 {
		t.Fatalf("должно быть одно уведомление: %+v / %v", list, err)
	}
}

// TestINT_NTF_010_RetryOnChannelFailure — ошибка канала уводит уведомление в повтор (failed), повтор добивает.
func TestINT_NTF_010_RetryOnChannelFailure(t *testing.T) {
	db, _ := freshDB(t)
	fail := true
	svc := newNotify(db, &fail)
	ctx := context.Background()
	acc := seedAccount(t, db, "ru")

	n, err := svc.Notify(ctx, notify.Request{EventKey: "evt-f", AccountID: acc, Channel: "log", Template: "payment.accepted", Data: map[string]string{"amount": "100"}})
	if err != nil {
		t.Fatalf("сбой канала не должен быть ошибкой вызова (уведомление сохраняется): %v", err)
	}
	if n.Status != notify.StatusFailed {
		t.Fatalf("при сбое канала статус должен быть failed: %+v", n)
	}
	// Канал заработал — повтор добивает отправку.
	fail = false
	done, err := svc.RetryFailed(ctx)
	if err != nil || done != 1 {
		t.Fatalf("повтор должен отправить 1 уведомление: %d / %v", done, err)
	}
	list, _ := svc.List(ctx, acc)
	if len(list) != 1 || list[0].Status != notify.StatusSent {
		t.Fatalf("после повтора уведомление должно быть sent: %+v", list)
	}
}
