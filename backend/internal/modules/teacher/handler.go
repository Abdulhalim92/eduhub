// Package teacher — кабинет преподавателя (Web, LRN-TCH-010/020): тонкий transport поверх journal.
// Центр берётся только из TenantID токена, сотрудник — из StaffID; владение проверяет сервис журнала.
package teacher

import (
	"context"
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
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
	SetPayoutMethod(ctx context.Context, actor audit.Actor, centerID, staffID int64, req cashier.PayoutMethodRequest) (cashier.PayoutMethodDTO, error)
	MyPayoutMethod(ctx context.Context, centerID, staffID int64) (cashier.PayoutMethodDTO, error)
	TeacherSalaryMonths(ctx context.Context, centerID, staffID int64, from, to string) ([]cashier.SalaryMonthDTO, error)
	IncomeCertificate(ctx context.Context, centerID, staffID int64, from, to string) (cashier.IncomeCertificateDTO, error)
	TeacherSchemes(ctx context.Context, centerID, teacherID int64) ([]cashier.TeacherSchemeDTO, error)
	TeacherForecast(ctx context.Context, centerID, teacherID int64) (cashier.ForecastDTO, error)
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
	r.POST("/me/teacher/groups/:id/lessons/start", t, h.startSlot)
	r.POST("/me/teacher/lessons/:id/start", t, h.start)
	r.POST("/me/teacher/lessons/:id/finish", t, h.finish)
	r.PUT("/me/teacher/lessons/:id/attendance", t, h.attendance)
	r.PUT("/me/teacher/lessons/:id/topic", t, h.topic)
	r.GET("/me/teacher/groups/:id/point-budget", t, h.pointBudget)
	r.GET("/me/teacher/groups/:id/point-grants", t, h.pointGrants)
	r.GET("/me/teacher/groups/:id/students/:sid", t, h.studentCard)
	r.POST("/me/teacher/groups/:id/points", t, h.grantPoints)
	r.POST("/me/teacher/tests", t, h.createTest)
	r.GET("/me/teacher/tests/:id", t, h.getTest)
	r.GET("/me/teacher/groups/:id/tests", t, h.groupTests)
	r.GET("/me/teacher/tests/:id/results", t, h.testResults)
	r.PATCH("/me/teacher/tests/:id/settings", t, h.testSettings)
	r.POST("/me/teacher/groups/:id/tests/from-course", t, h.issueCourseTest)
	r.GET("/me/teacher/salary/accruals", t, h.salaryAccruals)
	r.GET("/me/teacher/salary/payouts", t, h.salaryPayouts)
	r.GET("/me/teacher/salary/months", t, h.salaryMonths)
	r.GET("/me/teacher/salary/schemes", t, h.salarySchemes)
	r.GET("/me/teacher/salary/forecast", t, h.salaryForecast)
	r.GET("/me/teacher/income-certificate", t, h.incomeCertificate)
	r.GET("/me/teacher/payout-method", t, h.payoutMethod)
	r.PUT("/me/teacher/payout-method", t, h.setPayoutMethod)
}

func (h *Handler) salaryAccruals(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherSalary(c.Request.Context(), cid, sid, c.Query("period"))
	httpx.Reply(c, res, err)
}

// salarySchemes — свои схемы выплат в центре, только просмотр (CTR-PAY-010).
func (h *Handler) salarySchemes(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherSchemes(c.Request.Context(), cid, sid)
	httpx.Reply(c, gin.H{"items": res}, err)
}

// salaryForecast — прогноз дохода за текущий месяц, оценка, не гарантия (BR-064).
func (h *Handler) salaryForecast(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherForecast(c.Request.Context(), cid, sid)
	httpx.Reply(c, res, err)
}

// salaryMonths — статусы месяцев зарплаты за период ?from=&to= (CTR-PAY-040).
func (h *Handler) salaryMonths(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherSalaryMonths(c.Request.Context(), cid, sid, c.Query("from"), c.Query("to"))
	httpx.Reply(c, gin.H{"items": res}, err)
}

// incomeCertificate — справка о доходе за период ?from=&to= (данные справки; справка о выплатах в PDF — documents, BR-061).
func (h *Handler) incomeCertificate(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.IncomeCertificate(c.Request.Context(), cid, sid, c.Query("from"), c.Query("to"))
	httpx.Reply(c, res, err)
}

// payoutMethod — свой способ получения зарплаты (маска реквизитов, BR-054).
func (h *Handler) payoutMethod(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.MyPayoutMethod(c.Request.Context(), cid, sid)
	httpx.Reply(c, res, err)
}

// setPayoutMethod — указать способ получения и реквизиты.
func (h *Handler) setPayoutMethod(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	var req cashier.PayoutMethodRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.salary.SetPayoutMethod(c.Request.Context(), auth.ActorFrom(c), cid, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) salaryPayouts(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.salary.TeacherPayouts(c.Request.Context(), cid, sid)
	httpx.Reply(c, res, err)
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

func (h *Handler) schedule(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherSchedule(c.Request.Context(), cid, sid, c.Query("from"), c.Query("to"))
	httpx.Reply(c, res, err)
}

func (h *Handler) groups(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGroups(c.Request.Context(), cid, sid)
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
}

// startSlotRequest — тело POST /me/teacher/groups/:id/lessons/start.
type startSlotRequest struct {
	Date string `json:"date"` // обязательность и формат проверяет сервис (ответ с fields.date)
}

// startSlot — «Начать урок» по слоту расписания своей группы на сегодня (LRN-TCH-010): занятие создаётся,
// если центр его не создал, и сразу начинается.
func (h *Handler) startSlot(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req startSlotRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.StartSlot(c.Request.Context(), cid, sid, id, req.Date)
	httpx.Reply(c, res, err)
}

// groupTests — тесты своей группы со сводкой сдач (BR-048).
func (h *Handler) groupTests(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherGroupTests(c.Request.Context(), cid, sid, id)
	httpx.Reply(c, gin.H{"items": res}, err)
}

// testResults — результаты учеников группы по тесту.
func (h *Handler) testResults(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherTestResults(c.Request.Context(), cid, sid, id)
	httpx.Reply(c, gin.H{"items": res}, err)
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
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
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
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherSetAttendance(c.Request.Context(), cid, sid, id, req.Entries)
	httpx.Reply(c, res, err)
}

// topic — тема своего занятия (LRN-TCH-010, BR-059).
func (h *Handler) topic(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req journal.TopicRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherSetTopic(c.Request.Context(), cid, sid, id, req)
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
}

// pointGrants — история бюджета баллов своей группы (LRN-TCH-070).
func (h *Handler) pointGrants(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	res, err := h.svc.TeacherPointGrants(c.Request.Context(), cid, sid, id, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

// studentCard — карточка ученика своей группы (LRN-TCH-070, BR-062).
func (h *Handler) studentCard(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	studentID, err := strconv.ParseInt(c.Param("sid"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	res, err := h.svc.TeacherStudentCard(c.Request.Context(), cid, sid, id, studentID)
	httpx.Reply(c, res, err)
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
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherGrantPoints(c.Request.Context(), auth.ActorFrom(c), cid, sid, id, req, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) createTest(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	var req journal.CreateTestRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherCreateTest(c.Request.Context(), cid, sid, req)
	httpx.Reply(c, res, err)
}

// testSettings — настройки выдачи теста своей группы (BR-048).
func (h *Handler) testSettings(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req journal.TestSettingsPatch
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherUpdateTestSettings(c.Request.Context(), cid, sid, id, req)
	httpx.Reply(c, res, err)
}

// issueCourseTest — выдача теста курса своей группе (BR-066).
func (h *Handler) issueCourseTest(c *gin.Context) {
	cid, sid, ok := selfCtx(c)
	if !ok {
		return
	}
	id, ok := idParam(c)
	if !ok {
		return
	}
	var req journal.IssueCourseTestRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.TeacherIssueCourseTest(c.Request.Context(), auth.ActorFrom(c), cid, sid, id, req)
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
}
