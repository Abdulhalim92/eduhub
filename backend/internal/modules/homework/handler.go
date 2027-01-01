package homework

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты домашних заданий преподавателя, ученика и родителя.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	t := auth.RequireRole(auth.RoleTeacher)
	r.POST("/me/teacher/groups/:id/homeworks", t, h.create)
	r.GET("/me/teacher/groups/:id/homeworks", t, h.groupList)
	r.GET("/me/teacher/homeworks/:hid/submissions", t, h.submissions)
	r.POST("/me/teacher/homeworks/:hid/submissions/:sid/review", t, h.review)
	r.GET("/me/teacher/homeworks/:hid/files/:fid", t, h.submissionFile)

	st := auth.RequireRole(auth.RoleStudent)
	r.GET("/me/homeworks", st, h.studentList)
	r.POST("/me/homeworks/:hid/submit", st, h.submit)
	r.GET("/me/homeworks/:hid/files/:fid", st, h.studentFile)

	p := auth.RequireRole(auth.RoleParent)
	r.GET("/me/children/:sid/homeworks", p, h.childList)
}

func teacherCtx(c *gin.Context) (centerID, staffID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleTeacher || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return 0, 0, false
	}
	return *p.TenantID, *p.StaffID, true
}

func (h *Handler) create(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "id")
	if !ok {
		return
	}
	var req CreateRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Create(c.Request.Context(), cid, sid, gid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupList(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "id")
	if !ok {
		return
	}
	res, err := h.svc.ListGroup(c.Request.Context(), cid, sid, gid, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) submissions(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	hid, ok := httpx.IDParam(c, "hid")
	if !ok {
		return
	}
	res, err := h.svc.Submissions(c.Request.Context(), cid, sid, hid)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) review(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	hid, ok := httpx.IDParam(c, "hid")
	if !ok {
		return
	}
	student, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	var req ReviewRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Review(c.Request.Context(), cid, sid, hid, student, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) submissionFile(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	hid, ok := httpx.IDParam(c, "hid")
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	url, err := h.svc.TeacherFileURL(c.Request.Context(), cid, sid, hid, fid)
	httpx.Reply(c, gin.H{"url": url}, err)
}

func studentCtx(c *gin.Context) (studentID, tenantID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleStudent || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return 0, 0, false
	}
	return *p.StudentID, *p.TenantID, true
}

func (h *Handler) studentList(c *gin.Context) {
	sid, tid, ok := studentCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.StudentList(c.Request.Context(), tid, sid, httpx.ParsePage(c), c.Query("show"))
	httpx.Reply(c, res, err)
}

func (h *Handler) submit(c *gin.Context) {
	sid, tid, ok := studentCtx(c)
	if !ok {
		return
	}
	hid, ok := httpx.IDParam(c, "hid")
	if !ok {
		return
	}
	var req SubmitRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Submit(c.Request.Context(), tid, sid, hid, req)
	httpx.Reply(c, res, err)
}

// studentFile — ссылка на файл своей сдачи (BR-058).
func (h *Handler) studentFile(c *gin.Context) {
	sid, tid, ok := studentCtx(c)
	if !ok {
		return
	}
	hid, ok := httpx.IDParam(c, "hid")
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	url, err := h.svc.StudentFileURL(c.Request.Context(), tid, sid, hid, fid)
	httpx.Reply(c, gin.H{"url": url}, err)
}

func (h *Handler) childList(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleParent || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return
	}
	student, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ChildList(c.Request.Context(), *p.AccountID, student, httpx.ParsePage(c), c.Query("show"))
	httpx.Reply(c, res, err)
}
