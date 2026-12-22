package nps

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает оценку качества: отправка учеником/родителем и просмотр директором.
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик NPS.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты NPS.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/me/nps", auth.RequireRole(auth.RoleStudent), h.statusSelf)
	r.GET("/me/children/:sid/nps", auth.RequireRole(auth.RoleParent), h.statusChild)
	r.POST("/me/nps", auth.RequireRole(auth.RoleStudent), h.submitSelf)
	r.POST("/me/children/:sid/nps", auth.RequireRole(auth.RoleParent), h.submitChild)
	r.GET("/centers/:id/nps", auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin), h.list)
}

func (h *Handler) submitSelf(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleStudent || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return
	}
	var req SubmitRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.SubmitSelf(c.Request.Context(), *p.StudentID, *p.TenantID, req)
	reply(c, res, err)
}

func (h *Handler) statusSelf(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleStudent || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return
	}
	res, err := h.svc.Status(c.Request.Context(), *p.StudentID, *p.TenantID)
	reply(c, res, err)
}

func (h *Handler) statusChild(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleParent || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return
	}
	sid, ok := idParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ChildStatus(c.Request.Context(), *p.AccountID, sid)
	reply(c, res, err)
}

func (h *Handler) submitChild(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleParent || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return
	}
	sid, ok := idParam(c, "sid")
	if !ok {
		return
	}
	var req SubmitRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.SubmitChild(c.Request.Context(), *p.AccountID, sid, req)
	reply(c, res, err)
}

func (h *Handler) list(c *gin.Context) {
	centerID, ok := centerAccess(c)
	if !ok {
		return
	}
	pg := httpx.ParsePage(c)
	res, err := h.svc.List(c.Request.Context(), centerID, c.Query("kind"), c.Query("period"),
		c.Query("alertOnly") == "true", pg.Page, pg.PageSize)
	reply(c, res, err)
}

// centerAccess разрешает доступ администратору своего центра или SuperAdmin (режим поддержки).
func centerAccess(c *gin.Context) (int64, bool) {
	id, ok := idParam(c, "id")
	if !ok {
		return 0, false
	}
	if err := auth.AuthorizeCenter(c, id); err != nil {
		httpx.Fail(c, err)
		return 0, false
	}
	return id, true
}

func idParam(c *gin.Context, name string) (int64, bool) {
	id, err := strconv.ParseInt(c.Param(name), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	return id, true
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
