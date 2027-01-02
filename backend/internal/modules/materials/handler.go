package materials

import (
	"github.com/gin-gonic/gin"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты вкладки «Занятия» преподавателя (LRN-TCH-030).
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register регистрирует маршруты.
func (h *Handler) Register(r gin.IRouter) {
	t := auth.RequireRole(auth.RoleTeacher)
	r.GET("/me/teacher/groups/:id/materials", t, h.list)
	r.GET("/me/teacher/groups/:id/materials/:mid", t, h.get)
	r.PUT("/me/teacher/groups/:id/materials/:mid/visibility", t, h.visibility)
	r.POST("/me/teacher/groups/:id/materials/:mid/remind", t, h.remind)
}

// teacherCtx — центр и преподаватель из токена.
func teacherCtx(c *gin.Context) (centerID, staffID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleTeacher || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return 0, 0, false
	}
	return *p.TenantID, *p.StaffID, true
}

// ids — центр, преподаватель, группа и (если нужно) материал из запроса.
func ids(c *gin.Context, withMaterial bool) (cid, sid, gid, mid int64, ok bool) {
	if cid, sid, ok = teacherCtx(c); !ok {
		return
	}
	if gid, ok = httpx.IDParam(c, "id"); !ok || !withMaterial {
		return
	}
	mid, ok = httpx.IDParam(c, "mid")
	return
}

func (h *Handler) list(c *gin.Context) {
	cid, sid, gid, _, ok := ids(c, false)
	if !ok {
		return
	}
	res, err := h.svc.GroupMaterials(c.Request.Context(), cid, sid, gid)
	httpx.Reply(c, res, err)
}

func (h *Handler) get(c *gin.Context) {
	cid, sid, gid, mid, ok := ids(c, true)
	if !ok {
		return
	}
	res, err := h.svc.GroupMaterial(c.Request.Context(), cid, sid, gid, mid)
	httpx.Reply(c, res, err)
}

func (h *Handler) visibility(c *gin.Context) {
	cid, sid, gid, mid, ok := ids(c, true)
	if !ok {
		return
	}
	var req VisibilityRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.SetVisibility(c.Request.Context(), cid, sid, gid, mid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) remind(c *gin.Context) {
	cid, sid, gid, mid, ok := ids(c, true)
	if !ok {
		return
	}
	res, err := h.svc.Remind(c.Request.Context(), cid, sid, gid, mid)
	httpx.Reply(c, res, err)
}
