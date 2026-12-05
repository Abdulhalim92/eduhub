package integration_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/telegram"
	"gorm.io/gorm"
)

func newTelegram(db *gorm.DB) *telegram.Service {
	idRepo := identity.NewRepository(db)
	return telegram.NewService(telegram.NewRepository(db), idRepo.AccountIDByDigits)
}

func seedTgAccount(t *testing.T, db *gorm.DB, phone string) int64 {
	t.Helper()
	now := time.Now().UTC()
	a := &identity.Account{Phone: phone, DisplayName: "Пользователь", Locale: "ru", Status: identity.AccountActive, CreatedAt: now, UpdatedAt: now}
	mustExec(t, db, a)
	return a.ID
}

// TestTelegramLinkByContact — присланный боту контакт с телефоном аккаунта привязывает чат;
// Resolve возвращает его. Контакт неизвестного телефона привязки не создаёт.
func TestTelegramLinkByContact(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	accID := seedTgAccount(t, db, "+992905552001")
	svc := newTelegram(db)

	var u telegram.Update
	_ = json.Unmarshal([]byte(`{"message":{"chat":{"id":555},"contact":{"phone_number":"992905552001"}}}`), &u)
	if err := svc.HandleUpdate(ctx, u); err != nil {
		t.Fatalf("привязка по контакту: %v", err)
	}
	chat, ok, err := svc.Resolve(ctx, accID)
	if err != nil || !ok || chat != 555 {
		t.Fatalf("Resolve после привязки: chat=%d ok=%v err=%v", chat, ok, err)
	}

	// Контакт неизвестного номера — без привязки и без ошибки.
	var u2 telegram.Update
	_ = json.Unmarshal([]byte(`{"message":{"chat":{"id":777},"contact":{"phone_number":"992900000009"}}}`), &u2)
	if err := svc.HandleUpdate(ctx, u2); err != nil {
		t.Fatalf("неизвестный контакт не должен давать ошибку: %v", err)
	}
}

// TestTelegramWebhookSecret — вебхук требует верный секрет; с ним привязка срабатывает.
func TestTelegramWebhookSecret(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	accID := seedTgAccount(t, db, "+992905552002")
	svc := newTelegram(db)

	gin.SetMode(gin.TestMode)
	r := gin.New()
	telegram.NewHandler(svc, "shh").RegisterPublic(r)

	body := `{"message":{"chat":{"id":888},"contact":{"phone_number":"992905552002"}}}`
	// Без секрета — 403.
	w := httptest.NewRecorder()
	r.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/telegram/webhook", strings.NewReader(body)))
	if w.Code != http.StatusForbidden {
		t.Fatalf("без секрета ожидался 403, got %d", w.Code)
	}
	// С верным секретом — 200 и привязка.
	w2 := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/telegram/webhook", strings.NewReader(body))
	req.Header.Set("X-Telegram-Bot-Api-Secret-Token", "shh")
	r.ServeHTTP(w2, req)
	if w2.Code != http.StatusOK {
		t.Fatalf("с секретом ожидался 200, got %d %s", w2.Code, w2.Body.String())
	}
	if chat, ok, _ := svc.Resolve(ctx, accID); !ok || chat != 888 {
		t.Fatalf("после вебхука чат должен быть привязан: chat=%d ok=%v", chat, ok)
	}
}
