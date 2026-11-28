package overview

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает дашборд платформы (только SuperAdmin).
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик дашборда.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршрут дашборда.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/dashboard", auth.RequireRole(auth.RoleSuperAdmin), h.dashboard)
}

func (h *Handler) dashboard(c *gin.Context) {
	res, err := h.svc.Dashboard(c.Request.Context())
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}
