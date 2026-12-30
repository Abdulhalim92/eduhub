package inventory

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты инвентаря.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик инвентаря.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (владелец центра или SuperAdmin в режиме поддержки).
func (h *Handler) Register(r gin.IRouter) {
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.POST("/centers/:id/assets", ownerAdmin, h.createAsset)
	r.GET("/centers/:id/assets", ownerAdmin, h.listAssets)
	r.POST("/centers/:id/assets/:aid/issue", ownerAdmin, h.issue)
	r.POST("/centers/:id/asset-issues/:iid/return", ownerAdmin, h.returnIssue)
	r.GET("/centers/:id/asset-issues", ownerAdmin, h.outstanding)
}

func (h *Handler) createAsset(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateAssetRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateAsset(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) listAssets(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListAssets(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) issue(c *gin.Context) {
	id, aid, ok := centerAndParam(c, "aid")
	if !ok {
		return
	}
	var req IssueRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Issue(c.Request.Context(), auth.ActorFrom(c), id, aid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) returnIssue(c *gin.Context) {
	id, iid, ok := centerAndParam(c, "iid")
	if !ok {
		return
	}
	res, err := h.svc.Return(c.Request.Context(), auth.ActorFrom(c), id, iid)
	httpx.Reply(c, res, err)
}

func (h *Handler) outstanding(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.Outstanding(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func centerAndParam(c *gin.Context, name string) (int64, int64, bool) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return 0, 0, false
	}
	v, err := strconv.ParseInt(c.Param(name), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, 0, false
	}
	return id, v, true
}
