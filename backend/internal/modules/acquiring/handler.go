package acquiring

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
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
	both := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin)
	r.POST("/centers/:id/acquiring/connections", both, h.createConnection)
	r.GET("/centers/:id/acquiring/connections", both, h.listConnections)
	r.GET("/centers/:id/acquiring/unmatched", both, h.listUnmatched)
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
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.CreateConnection(c.Request.Context(), auth.ActorFrom(c), id)
	reply(c, res, err)
}

func (h *Handler) listConnections(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListConnections(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) listUnmatched(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListUnmatched(c.Request.Context(), id)
	reply(c, res, err)
}

// centerCtx читает id центра и проверяет доступ (свой центр или SuperAdmin).
func centerCtx(c *gin.Context) (int64, bool) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	p, authed := auth.Principal(c)
	if !authed {
		httpx.Fail(c, apierr.New(apierr.CodeUnauthorized, "Требуется авторизация"))
		return 0, false
	}
	if p.Role == auth.RoleSuperAdmin {
		return id, true
	}
	if p.Role == auth.RoleCenterAdmin && p.TenantID != nil && *p.TenantID == id {
		return id, true
	}
	httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Нет доступа к этому центру"))
	return 0, false
}

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}
