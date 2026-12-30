package transfers

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — заявки о переводе: родитель и очередь подтверждения кабинета центра.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	p := auth.RequireRole(auth.RoleParent)
	r.POST("/me/children/:sid/transfer-requests", p, h.create)
	r.GET("/me/children/:sid/transfer-requests", p, h.childList)
	r.POST("/me/children/:sid/transfer-requests/:rid/withdraw", p, h.withdraw)
	allStaff := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin, auth.RoleCashier)
	r.GET("/centers/:id/transfer-requests", allStaff, h.centerList)
	r.POST("/centers/:id/transfer-requests/:rid/confirm", allStaff, h.confirm)
	r.POST("/centers/:id/transfer-requests/:rid/reject", allStaff, h.reject)
}

func parentCtx(c *gin.Context) (int64, int64, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return 0, 0, false
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return 0, 0, false
	}
	return *p.AccountID, sid, true
}

func (h *Handler) create(c *gin.Context) {
	acc, sid, ok := parentCtx(c)
	if !ok {
		return
	}
	var req CreateRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Create(c.Request.Context(), acc, sid, req, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) childList(c *gin.Context) {
	acc, sid, ok := parentCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ChildRequests(c.Request.Context(), acc, sid, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) withdraw(c *gin.Context) {
	acc, sid, ok := parentCtx(c)
	if !ok {
		return
	}
	rid, ok := httpx.IDParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.Withdraw(c.Request.Context(), acc, sid, rid)
	httpx.Reply(c, res, err)
}

func (h *Handler) centerList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.CenterRequests(c.Request.Context(), id, c.Query("status"), httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) confirm(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	rid, ok := httpx.IDParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.Confirm(c.Request.Context(), auth.ActorFrom(c), id, rid)
	httpx.Reply(c, res, err)
}

func (h *Handler) reject(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	rid, ok := httpx.IDParam(c, "rid")
	if !ok {
		return
	}
	var req RejectRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Reject(c.Request.Context(), auth.ActorFrom(c), id, rid, req.Reason)
	httpx.Reply(c, res, err)
}
