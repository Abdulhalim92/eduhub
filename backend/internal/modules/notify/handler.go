package notify

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты уведомлений.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик уведомлений.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты: получатель читает свои уведомления, SuperAdmin запускает повтор.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/me/notifications", h.mine)
	r.POST("/notifications/retry", auth.RequireRole(auth.RoleSuperAdmin), h.retry)
}

func (h *Handler) mine(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Нет аккаунта получателя"))
		return
	}
	res, err := h.svc.List(c.Request.Context(), *p.AccountID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) retry(c *gin.Context) {
	sent, err := h.svc.RetryFailed(c.Request.Context())
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"sent": sent})
}
