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
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.POST("/centers/:id/files", ownerAdmin, h.request)
	r.POST("/centers/:id/files/:fid/confirm", ownerAdmin, h.confirm)
	r.GET("/centers/:id/files/:fid/download", ownerAdmin, h.download)
	r.GET("/centers/:id/files", ownerAdmin, h.list)
	r.DELETE("/centers/:id/files/:fid", ownerAdmin, h.delete)

	// Файлы сдачи ДЗ учеником (BR-047).
	student := auth.RequireRole(auth.RoleStudent)
	r.POST("/me/files", student, h.requestOwn)
	r.POST("/me/files/:fid/confirm", student, h.confirmOwn)
	teacher := auth.RequireRole(auth.RoleTeacher)
	r.POST("/me/teacher/files", teacher, h.requestTeacher)
	r.POST("/me/teacher/files/:fid/confirm", teacher, h.confirmTeacher)
}

// studentCtx — ученик и его центр из токена.
func studentCtx(c *gin.Context) (studentID, centerID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return 0, 0, false
	}
	return *p.StudentID, *p.TenantID, true
}

func (h *Handler) requestOwn(c *gin.Context) {
	sid, cid, ok := studentCtx(c)
	if !ok {
		return
	}
	var req UploadRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.RequestStudentUpload(c.Request.Context(), auth.ActorFrom(c), cid, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) confirmOwn(c *gin.Context) {
	sid, cid, ok := studentCtx(c)
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmStudentUpload(c.Request.Context(), auth.ActorFrom(c), cid, sid, fid)
	httpx.Reply(c, res, err)
}

func (h *Handler) request(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req UploadRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.RequestUpload(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) confirm(c *gin.Context) {
	id, fid, ok := centerAndParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmUpload(c.Request.Context(), auth.ActorFrom(c), id, fid)
	httpx.Reply(c, res, err)
}

func (h *Handler) download(c *gin.Context) {
	id, fid, ok := centerAndParam(c, "fid")
	if !ok {
		return
	}
	url, err := h.svc.DownloadURL(c.Request.Context(), id, fid)
	httpx.Reply(c, gin.H{"url": url}, err)
}

func (h *Handler) delete(c *gin.Context) {
	id, fid, ok := centerAndParam(c, "fid")
	if !ok {
		return
	}
	err := h.svc.Delete(c.Request.Context(), auth.ActorFrom(c), id, fid)
	httpx.Reply(c, gin.H{"deleted": true}, err)
}

func (h *Handler) list(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.List(c.Request.Context(), id)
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

// teacherCtx — преподаватель и его центр из токена.
func teacherCtx(c *gin.Context) (staffID, centerID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return 0, 0, false
	}
	return *p.StaffID, *p.TenantID, true
}

func (h *Handler) requestTeacher(c *gin.Context) {
	sid, cid, ok := teacherCtx(c)
	if !ok {
		return
	}
	var req UploadRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.RequestTeacherUpload(c.Request.Context(), auth.ActorFrom(c), cid, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) confirmTeacher(c *gin.Context) {
	sid, cid, ok := teacherCtx(c)
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmTeacherUpload(c.Request.Context(), auth.ActorFrom(c), cid, sid, fid)
	httpx.Reply(c, res, err)
}
