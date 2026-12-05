package telegram

import (
	"crypto/subtle"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler принимает вебхук Telegram Bot API.
type Handler struct {
	svc    *Service
	secret string
}

// NewHandler создаёт обработчик вебхука. secret сверяется с заголовком, которым Telegram подписывает
// доставку (устанавливается при setWebhook). Пустой secret означает «интеграция не настроена».
func NewHandler(svc *Service, secret string) *Handler {
	return &Handler{svc: svc, secret: secret}
}

// RegisterPublic подключает публичный маршрут вебхука (без токена пользователя).
func (h *Handler) RegisterPublic(r gin.IRoutes) {
	r.POST("/telegram/webhook", h.webhook)
}

func (h *Handler) webhook(c *gin.Context) {
	// Проверка секрета Telegram в постоянном времени (защита от подделки вебхука).
	got := c.GetHeader("X-Telegram-Bot-Api-Secret-Token")
	if h.secret == "" || subtle.ConstantTimeCompare([]byte(got), []byte(h.secret)) != 1 {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Неверный секрет вебхука"))
		return
	}
	var u Update
	if err := c.ShouldBindJSON(&u); err != nil {
		// Некорректное тело — отвечаем успехом, чтобы Telegram не ретраил бесконечно.
		httpx.OK(c, gin.H{"ok": true})
		return
	}
	if err := h.svc.HandleUpdate(c.Request.Context(), u); err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"ok": true})
}
