package marketplace

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Маршруты личных курсов преподавателя, разрешений и курса группы (LRN-TCH-030, BR-042, BR-043).
func (h *Handler) registerTeacherCourses(r gin.IRouter) {
	teacher := auth.RequireRole(auth.RoleTeacher)
	r.GET("/me/teacher/courses", teacher, h.teacherCourses)
	r.POST("/me/teacher/courses", teacher, h.createTeacherCourse)
	r.POST("/me/teacher/courses/:id/transfer", teacher, h.transferTeacherCourse)
	r.GET("/me/teacher/catalog", teacher, h.teacherCatalog)
	r.PUT("/me/teacher/groups/:id/course", teacher, h.teacherAttachCourse)
	r.DELETE("/me/teacher/groups/:id/course", teacher, h.teacherDetachCourse)

	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/courses/:cid/permissions", ownerAdmin, h.coursePermissions)
	r.POST("/centers/:id/courses/:cid/permissions", ownerAdmin, h.grantCoursePermission)
	r.DELETE("/centers/:id/courses/:cid/permissions/:sid", ownerAdmin, h.revokeCoursePermission)
	r.PUT("/centers/:id/groups/:gid/course", ownerAdmin, h.centerAttachCourse)
	r.DELETE("/centers/:id/groups/:gid/course", ownerAdmin, h.centerDetachCourse)
}

// teacherSelf — центр и преподаватель из токена; другим ролям — 403.
func teacherSelf(c *gin.Context) (Caller, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.Role != auth.RoleTeacher || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return Caller{}, false
	}
	return Caller{CenterID: p.TenantID, StaffID: p.StaffID}, true
}

func (h *Handler) teacherCourses(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	res, err := h.svc.ListTeacherCourses(c.Request.Context(), *cl.CenterID, *cl.StaffID)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) createTeacherCourse(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	var req struct {
		Title       string `json:"title"`
		Direction   string `json:"direction"`
		Description string `json:"description"`
	}
	if !bind(c, &req) {
		return
	}
	res, err := h.svc.CreateTeacherCourse(c.Request.Context(), auth.ActorFrom(c), *cl.CenterID, *cl.StaffID, req.Title, req.Direction, req.Description)
	httpx.Reply(c, res, err)
}

func (h *Handler) transferTeacherCourse(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	id, err := int64Param(c, "id")
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	res, err := h.svc.TransferTeacherCourse(c.Request.Context(), auth.ActorFrom(c), *cl.CenterID, *cl.StaffID, id)
	httpx.Reply(c, res, err)
}

func (h *Handler) teacherCatalog(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherCatalog(c.Request.Context(), *cl.CenterID, *cl.StaffID)
	httpx.Reply(c, gin.H{"items": res}, err)
}

type attachCourseRequest struct {
	CourseID     int64 `json:"courseId"`
	CopyHomework bool  `json:"copyHomework"` // скопировать ДЗ курса в группу (BR-042)
}

func (h *Handler) teacherAttachCourse(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	gid, err := int64Param(c, "id")
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req attachCourseRequest
	if !bind(c, &req) {
		return
	}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.AttachGroupCourse(c.Request.Context(), auth.ActorFrom(c), cl, gid, req.CourseID, req.CopyHomework))
}

func (h *Handler) teacherDetachCourse(c *gin.Context) {
	cl, ok := teacherSelf(c)
	if !ok {
		return
	}
	gid, err := int64Param(c, "id")
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.DetachGroupCourse(c.Request.Context(), auth.ActorFrom(c), cl, gid))
}

// centerIDs — центр из пути (с проверкой доступа к центру) и второй параметр пути.
func centerIDs(c *gin.Context, second string) (int64, int64, bool) {
	id, err := centerCtx(c)
	if err != nil {
		httpx.Fail(c, err)
		return 0, 0, false
	}
	v, err := int64Param(c, second)
	if err != nil {
		httpx.Fail(c, err)
		return 0, 0, false
	}
	return id, v, true
}

func (h *Handler) coursePermissions(c *gin.Context) {
	center, cid, ok := centerIDs(c, "cid")
	if !ok {
		return
	}
	res, err := h.svc.CoursePermissions(c.Request.Context(), center, cid)
	httpx.Reply(c, gin.H{"staffIds": res}, err)
}

func (h *Handler) grantCoursePermission(c *gin.Context) {
	center, cid, ok := centerIDs(c, "cid")
	if !ok {
		return
	}
	var req struct {
		StaffID int64 `json:"staffId"`
	}
	if !bind(c, &req) {
		return
	}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.GrantCoursePermission(c.Request.Context(), auth.ActorFrom(c), center, cid, req.StaffID))
}

func (h *Handler) revokeCoursePermission(c *gin.Context) {
	center, cid, ok := centerIDs(c, "cid")
	if !ok {
		return
	}
	sid, err := int64Param(c, "sid")
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.RevokeCoursePermission(c.Request.Context(), auth.ActorFrom(c), center, cid, sid))
}

func (h *Handler) centerAttachCourse(c *gin.Context) {
	center, gid, ok := centerIDs(c, "gid")
	if !ok {
		return
	}
	var req attachCourseRequest
	if !bind(c, &req) {
		return
	}
	cl := Caller{CenterID: &center}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.AttachGroupCourse(c.Request.Context(), auth.ActorFrom(c), cl, gid, req.CourseID, req.CopyHomework))
}

func (h *Handler) centerDetachCourse(c *gin.Context) {
	center, gid, ok := centerIDs(c, "gid")
	if !ok {
		return
	}
	cl := Caller{CenterID: &center}
	httpx.Reply(c, gin.H{"ok": true}, h.svc.DetachGroupCourse(c.Request.Context(), auth.ActorFrom(c), cl, gid))
}
