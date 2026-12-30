package feedback

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты оценок ученика, родителя, кабинета центра и преподавателя.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик оценок.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	st := auth.RequireRole(auth.RoleStudent)
	r.POST("/me/ratings", st, h.studentRate)
	r.GET("/me/ratings", st, h.studentMine)
	p := auth.RequireRole(auth.RoleParent)
	r.POST("/me/children/:sid/ratings", p, h.parentRate)
	r.GET("/me/children/:sid/ratings", p, h.parentMine)
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/ratings", ownerAdmin, h.center)
	r.GET("/me/teacher/ratings", auth.RequireRole(auth.RoleTeacher), h.teacher)
}

// author — автор оценки из токена: роль, аккаунт, центр (для ученика) и ученик.
type author struct {
	role                           string
	accountID, tenantID, studentID int64
}

func (h *Handler) rate(c *gin.Context, a author) {
	var req RateRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Rate(c.Request.Context(), a.role, a.accountID, a.tenantID, a.studentID, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) mine(c *gin.Context, a author) {
	res, err := h.svc.MyRatings(c.Request.Context(), a.role, a.accountID, a.tenantID, a.studentID)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) studentRate(c *gin.Context) {
	if a, ok := studentCtx(c); ok {
		h.rate(c, a)
	}
}

func (h *Handler) parentRate(c *gin.Context) {
	if a, ok := parentCtx(c); ok {
		h.rate(c, a)
	}
}

func (h *Handler) studentMine(c *gin.Context) {
	if a, ok := studentCtx(c); ok {
		h.mine(c, a)
	}
}

func (h *Handler) parentMine(c *gin.Context) {
	if a, ok := parentCtx(c); ok {
		h.mine(c, a)
	}
}

func (h *Handler) center(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	kind := c.Query("objectKind")
	if kind != "" && kind != ObjectLesson && kind != ObjectCourse && kind != ObjectCenter {
		httpx.Fail(c, apierr.Field("Тип объекта: lesson, course или center", "objectKind", "lesson | course | center"))
		return
	}
	res, err := h.svc.CenterRatings(c.Request.Context(), id, RatingsQuery{ObjectKind: kind, LowOnly: c.Query("low") == "1"}, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) teacher(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return
	}
	res, err := h.svc.TeacherSummary(c.Request.Context(), *p.TenantID, *p.StaffID)
	httpx.Reply(c, res, err)
}

func studentCtx(c *gin.Context) (author, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.StudentID == nil || p.TenantID == nil || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Оценивает ученик со своим входом"))
		return author{}, false
	}
	return author{role: auth.RoleStudent, accountID: *p.AccountID, tenantID: *p.TenantID, studentID: *p.StudentID}, true
}

func parentCtx(c *gin.Context) (author, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return author{}, false
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return author{}, false
	}
	return author{role: auth.RoleParent, accountID: *p.AccountID, studentID: sid}, true
}
