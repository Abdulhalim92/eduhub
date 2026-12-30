package messaging

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты личных сообщений. Только для пользователя со своим аккаунтом; маршрутов кабинета центра,
// платформы и режима поддержки нет (BR-049).
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/me/contacts", h.contacts)
	r.GET("/me/chats", h.dialogs)
	r.GET("/me/chats/unread", h.unread)
	r.POST("/me/chats", h.open)
	r.GET("/me/chats/:did/messages", h.messages)
	r.POST("/me/chats/:did/messages", h.send)
	r.POST("/me/chats/:did/read", h.read)
}

func accountCtx(c *gin.Context) (int64, bool) {
	p, has := auth.Principal(c)
	if !has || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Чат доступен при входе по номеру телефона"))
		return 0, false
	}
	return *p.AccountID, true
}

func (h *Handler) contacts(c *gin.Context) {
	if acc, ok := accountCtx(c); ok {
		res, err := h.svc.Contacts(c.Request.Context(), acc)
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) dialogs(c *gin.Context) {
	if acc, ok := accountCtx(c); ok {
		res, err := h.svc.Dialogs(c.Request.Context(), acc)
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) unread(c *gin.Context) {
	if acc, ok := accountCtx(c); ok {
		n, err := h.svc.UnreadTotal(c.Request.Context(), acc)
		httpx.Reply(c, gin.H{"total": n}, err)
	}
}

func (h *Handler) open(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	var req OpenDialogRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Open(c.Request.Context(), acc, req.AccountID)
	httpx.Reply(c, res, err)
}

func (h *Handler) messages(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	did, ok := httpx.IDParam(c, "did")
	if !ok {
		return
	}
	q := MessagesQuery{}
	q.Before, _ = strconv.ParseInt(c.Query("before"), 10, 64)
	q.After, _ = strconv.ParseInt(c.Query("after"), 10, 64)
	q.Limit, _ = strconv.Atoi(c.Query("limit"))
	res, err := h.svc.Messages(c.Request.Context(), acc, did, q)
	httpx.Reply(c, res, err)
}

// send принимает только текст: прочие поля тела (в том числе вложения) не поддерживаются и игнорируются.
func (h *Handler) send(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	did, ok := httpx.IDParam(c, "did")
	if !ok {
		return
	}
	var req SendRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Send(c.Request.Context(), acc, did, req.Text, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) read(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	did, ok := httpx.IDParam(c, "did")
	if !ok {
		return
	}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.MarkRead(c.Request.Context(), acc, did))
}
