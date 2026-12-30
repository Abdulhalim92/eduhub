package acquiring

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/money"
)

// Handler обслуживает маршруты эквайринга.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик эквайринга.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// RegisterPublic подключает публичный вебхук (без токена; аутентификация — подпись).
func (h *Handler) RegisterPublic(r gin.IRouter) {
	r.POST("/acquiring/webhooks/:conn", h.webhook)
}

// RegisterProtected подключает управление подключениями (владелец центра или SuperAdmin).
func (h *Handler) RegisterProtected(r gin.IRouter) {
	ownerOnly := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner)
	r.POST("/centers/:id/acquiring/connections", ownerOnly, h.createConnection)
	r.GET("/centers/:id/acquiring/connections", ownerOnly, h.listConnections)
	r.GET("/centers/:id/acquiring/unmatched", ownerOnly, h.listUnmatched)

	// Онлайн-оплата начисления родителем (CTR-FIN-060); ученик онлайн не платит (BR-036).
	parent := auth.RequireRole(auth.RoleParent)
	r.POST("/me/children/:sid/charges/:cid/pay-online", parent, h.payOnline)
	r.GET("/me/children/:sid/payment-intents/:iid", parent, h.intent)
}

// maxWebhookBody — предел размера тела вебхука (защита от DoS по памяти на публичном эндпоинте).
const maxWebhookBody = 64 << 10 // 64 КБ

func (h *Handler) webhook(c *gin.Context) {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxWebhookBody)
	body, err := c.GetRawData()
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Не удалось прочитать тело запроса"))
		return
	}
	res, err := h.svc.HandleWebhook(c.Request.Context(), c.Param("conn"), body, c.GetHeader("X-Signature"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) createConnection(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var cfg ConnectionConfig
	if !httpx.BindOptionalJSON(c, &cfg) {
		return
	}
	res, err := h.svc.CreateConnectionConfig(c.Request.Context(), auth.ActorFrom(c), id, cfg)
	httpx.Reply(c, res, err)
}

func parentChild(c *gin.Context, second string) (acc, sid, other int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return 0, 0, 0, false
	}
	sid, err := strconv.ParseInt(c.Param("sid"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, 0, 0, false
	}
	other, err = strconv.ParseInt(c.Param(second), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, 0, 0, false
	}
	return *p.AccountID, sid, other, true
}

func (h *Handler) payOnline(c *gin.Context) {
	acc, sid, cid, ok := parentChild(c, "cid")
	if !ok {
		return
	}
	var req struct {
		Amount *money.Somoni `json:"amount"` // необязательно: часть долга; без суммы — весь остаток
	}
	if !httpx.BindOptionalJSON(c, &req) {
		return
	}
	res, err := h.svc.CreatePayIntentAmount(c.Request.Context(), auth.ActorFrom(c), acc, sid, cid, req.Amount, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) intent(c *gin.Context) {
	acc, sid, iid, ok := parentChild(c, "iid")
	if !ok {
		return
	}
	res, err := h.svc.GetIntent(c.Request.Context(), acc, sid, iid)
	httpx.Reply(c, res, err)
}

func (h *Handler) listConnections(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListConnections(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) listUnmatched(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListUnmatched(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}
