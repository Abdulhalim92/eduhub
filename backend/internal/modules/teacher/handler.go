// Package teacher — кабинет преподавателя (Web, LRN-TCH-010/020): тонкий transport поверх journal.
// Центр берётся только из TenantID токена, сотрудник — из StaffID; владение проверяет сервис журнала.
package teacher

import (
	"context"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает /me/teacher/*.
type Handler struct {
	svc    *journal.Service
	salary SalaryReader
}

// SalaryReader — чтение собственных доходов преподавателя (реализует cashier.Service).
type SalaryReader interface {
	TeacherSalary(ctx context.Context, centerID, teacherID int64, period string) (cashier.TeacherSalaryDTO, error)
	TeacherPayouts(ctx context.Context, centerID, teacherID int64) ([]cashier.SalaryPayoutDTO, error)
}

// NewHandler создаёт обработчик кабинета преподавателя.
func NewHandler(svc *journal.Service, salary SalaryReader) *Handler {
	return &Handler{svc: svc, salary: salary}
}

// Register подключает маршруты (роль teacher).
func (h *Handler) Register(r gin.IRouter) {
	t := auth.RequireRole(auth.RoleTeacher)
	r.GET("/me/teacher/schedule", t, h.schedule)
	r.GET("/me/teacher/groups", t, h.groups)
	r.GET("/me/teacher/groups/:id", t, h.group)
	r.GET("/me/teacher/groups/:id/lessons", t, h.groupLessons)
	r.GET("/me/teacher/lessons/:id", t, h.lesson)
	r.POST("/me/teacher/lessons/:id/start", t, h.start)
	r.POST("/me/teacher/lessons/:id/finish", t, h.finish)
	r.PUT("/me/teacher/lessons/:id/attendance", t, h.attendance)
	r.GET("/me/teacher/groups/:id/point-budget", t, h.pointBudget)
	r.POST("/me/teacher/groups/:id/points", t, h.grantPoints)
	r.POST("/me/teacher/tests", t, h.createTest)
	r.GET("/me/teacher/tests/:id", t, h.getTest)
	r.GET("/me/teacher/salary/accruals", t, h.salaryAccruals)
	r.GET("/me/teacher/salary/payouts", t, h.salaryPayouts)
}

func (h *Handler) salaryAccruals(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherSalary(c.Request.Context(), cid, sid, c.Query("period"))
	reply(c, res, err)
}

func (h *Handler) salaryPayouts(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherPayouts(c.Request.Context(), cid, sid)
	reply(c, res, err)
}

// selfCtx извлекает центр и сотрудника из токена; без StaffID/TenantID — FORBIDDEN.
func selfCtx(c *gin.Context) (centerID, staffID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleTeacher || p.StaffID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя"))
		return 0, 0, false
	}
	return *p.TenantID, *p.StaffID, true
}

func idParam(c *gin.Context) (int64, bool) {
	v, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	return v, true
}

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}

func (h *Handler) schedule(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherSchedule(c.Request.Context(), cid, sid, c.Query("from"), c.Query("to"))
	reply(c, res, err)
}

func (h *Handler) groups(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGroups(c.Request.Context(), cid, sid)
	reply(c, res, err)
}

func (h *Handler) group(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGroup(c.Request.Context(), cid, sid, id)
	reply(c, res, err)
}

func (h *Handler) groupLessons(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGroupLessons(c.Request.Context(), cid, sid, id, c.Query("from"), c.Query("to"))
	reply(c, res, err)
}

func (h *Handler) lesson(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherLesson(c.Request.Context(), cid, sid, id)
	reply(c, res, err)
}

func (h *Handler) start(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.StartLesson(c.Request.Context(), cid, sid, id)
	reply(c, res, err)
}

func (h *Handler) finish(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.FinishLesson(c.Request.Context(), auth.ActorFrom(c), cid, sid, id)
	reply(c, res, err)
}

func (h *Handler) attendance(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req struct {
		Entries []journal.AttendanceEntry `json:"entries"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.TeacherSetAttendance(c.Request.Context(), cid, sid, id, req.Entries)
	reply(c, res, err)
}

func (h *Handler) pointBudget(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherPointBudget(c.Request.Context(), cid, sid, id)
	reply(c, res, err)
}

func (h *Handler) grantPoints(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req journal.GrantPointsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.TeacherGrantPoints(c.Request.Context(), auth.ActorFrom(c), cid, sid, id, req, c.GetHeader("Idempotency-Key"))
	reply(c, res, err)
}

func (h *Handler) createTest(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	var req journal.CreateTestRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.TeacherCreateTest(c.Request.Context(), cid, sid, req)
	reply(c, res, err)
}

func (h *Handler) getTest(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGetTest(c.Request.Context(), cid, sid, id)
	reply(c, res, err)
}
