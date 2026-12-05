package integrations

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает управление тумблерами интеграций центра (только SuperAdmin, PLT-CTR-040).
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (платформа управляет интеграциями любого центра).
func (h *Handler) Register(r gin.IRouter) {
	admin := auth.RequireRole(auth.RoleSuperAdmin)
	r.GET("/centers/:id/integrations", admin, h.list)
	r.PUT("/centers/:id/integrations/:kind", admin, h.set)
}

func (h *Handler) list(c *gin.Context) {
	id, ok := centerID(c)
	if !ok {
		return
	}
	res, err := h.svc.List(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) set(c *gin.Context) {
	id, ok := centerID(c)
	if !ok {
		return
	}
	var req SetRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.Set(c.Request.Context(), auth.ActorFrom(c), id, c.Param("kind"), req.Enabled)
	reply(c, res, err)
}

func centerID(c *gin.Context) (int64, bool) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	return id, true
}

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}
