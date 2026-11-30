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
	both := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin)
	r.POST("/centers/:id/assets", both, h.createAsset)
	r.GET("/centers/:id/assets", both, h.listAssets)
	r.POST("/centers/:id/assets/:aid/issue", both, h.issue)
	r.POST("/centers/:id/asset-issues/:iid/return", both, h.returnIssue)
	r.GET("/centers/:id/asset-issues", both, h.outstanding)
}

func (h *Handler) createAsset(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req CreateAssetRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateAsset(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listAssets(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListAssets(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) issue(c *gin.Context) {
	id, aid, ok := centerAndParam(c, "aid")
	if !ok {
		return
	}
	var req IssueRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.Issue(c.Request.Context(), auth.ActorFrom(c), id, aid, req)
	reply(c, res, err)
}

func (h *Handler) returnIssue(c *gin.Context) {
	id, iid, ok := centerAndParam(c, "iid")
	if !ok {
		return
	}
	res, err := h.svc.Return(c.Request.Context(), auth.ActorFrom(c), id, iid)
	reply(c, res, err)
}

func (h *Handler) outstanding(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.Outstanding(c.Request.Context(), id)
	reply(c, res, err)
}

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

func centerAndParam(c *gin.Context, name string) (int64, int64, bool) {
	id, ok := centerCtx(c)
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

func bindJSON(c *gin.Context, dst any) bool {
	if err := c.ShouldBindJSON(dst); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return false
	}
	return true
}

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}
