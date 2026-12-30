package invites

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты приглашений: центр приглашает и отзывает, приглашённый принимает или отклоняет.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты. Права центра — как у добавления сотрудника (владелец; администратор филиала —
// только преподавателей); входящие — любой роли со своим аккаунтом.
func (h *Handler) Register(r gin.IRouter) {
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.POST("/centers/:id/staff/invites", ownerAdmin, h.create)
	r.GET("/centers/:id/staff/invites", ownerAdmin, h.list)
	r.POST("/centers/:id/staff/invites/:iid/revoke", ownerAdmin, h.revoke)
	r.GET("/me/invites", h.mine)
	r.POST("/me/invites/:iid/accept", h.accept)
	r.POST("/me/invites/:iid/decline", h.decline)
}

func accountCtx(c *gin.Context) (int64, bool) {
	p, has := auth.Principal(c)
	if !has || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Приглашения доступны при входе по номеру телефона"))
		return 0, false
	}
	return *p.AccountID, true
}

func (h *Handler) create(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Create(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) list(c *gin.Context) {
	if id, ok := auth.CenterParam(c); ok {
		res, err := h.svc.List(c.Request.Context(), id, c.Query("status"))
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) revoke(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	iid, ok := httpx.IDParam(c, "iid")
	if !ok {
		return
	}
	res, err := h.svc.Revoke(c.Request.Context(), auth.ActorFrom(c), id, iid)
	httpx.Reply(c, res, err)
}

func (h *Handler) mine(c *gin.Context) {
	if acc, ok := accountCtx(c); ok {
		res, err := h.svc.Mine(c.Request.Context(), acc)
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) accept(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	iid, ok := httpx.IDParam(c, "iid")
	if !ok {
		return
	}
	res, err := h.svc.Accept(c.Request.Context(), auth.ActorFrom(c), acc, iid)
	httpx.Reply(c, res, err)
}

func (h *Handler) decline(c *gin.Context) {
	acc, ok := accountCtx(c)
	if !ok {
		return
	}
	iid, ok := httpx.IDParam(c, "iid")
	if !ok {
		return
	}
	httpx.Reply(c, gin.H{"status": StatusDeclined}, h.svc.Decline(c.Request.Context(), auth.ActorFrom(c), acc, iid))
}
