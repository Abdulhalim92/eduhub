package files

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты файлового хранилища.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик файлов.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (владелец центра или SuperAdmin в режиме поддержки).
func (h *Handler) Register(r gin.IRouter) {
	both := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin)
	r.POST("/centers/:id/files", both, h.request)
	r.POST("/centers/:id/files/:fid/confirm", both, h.confirm)
	r.GET("/centers/:id/files/:fid/download", both, h.download)
	r.GET("/centers/:id/files", both, h.list)
}

func (h *Handler) request(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req UploadRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.RequestUpload(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) confirm(c *gin.Context) {
	id, fid, ok := centerAndParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmUpload(c.Request.Context(), auth.ActorFrom(c), id, fid)
	reply(c, res, err)
}

func (h *Handler) download(c *gin.Context) {
	id, fid, ok := centerAndParam(c, "fid")
	if !ok {
		return
	}
	url, err := h.svc.DownloadURL(c.Request.Context(), id, fid)
	reply(c, gin.H{"url": url}, err)
}

func (h *Handler) list(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.List(c.Request.Context(), id)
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

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}
