package achievements

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты достижений ученика, родителя и преподавателя группы.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/me/achievements", auth.RequireRole(auth.RoleStudent), h.mine)
	r.GET("/me/children/:sid/achievements", auth.RequireRole(auth.RoleParent), h.child)
	r.GET("/me/teacher/groups/:id/achievements", auth.RequireRole(auth.RoleTeacher), h.group)
}

func (h *Handler) mine(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return
	}
	res, err := h.svc.StudentAchievements(c.Request.Context(), *p.TenantID, *p.StudentID)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) child(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ChildAchievements(c.Request.Context(), *p.AccountID, sid)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) group(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return
	}
	gid, ok := httpx.IDParam(c, "id")
	if !ok {
		return
	}
	res, err := h.svc.GroupAchievements(c.Request.Context(), *p.TenantID, *p.StaffID, gid, c.Query("period"))
	httpx.Reply(c, gin.H{"items": res}, err)
}
