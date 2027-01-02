package student

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает кабинет ученика (/me/*, role=student).
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик кабинета ученика.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты кабинета ученика (нужна роль student).
func (h *Handler) Register(r gin.IRouter) {
	s := auth.RequireRole(auth.RoleStudent)
	r.GET("/me/schedule", s, h.schedule)
	r.GET("/me/materials", s, h.materials)
	r.GET("/me/materials/:mid", s, h.material)
	r.GET("/me/tests", s, h.tests)
	r.GET("/me/tests/:tid", s, h.testDetail)
	r.POST("/me/tests/:tid/submit", s, h.submitTest)
	r.POST("/me/tests/:tid/attempts", s, h.startAttempt)
	r.GET("/me/points", s, h.points)
	r.GET("/me/finance", s, h.finance)
	r.GET("/me/charges", s, h.charges)
	r.POST("/me/charges/pay-points", s, h.payPoints)
}

func (h *Handler) charges(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ChargesFor(c.Request.Context(), sid, tid)
	httpx.Reply(c, res, err)
}

func (h *Handler) payPoints(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	var req PayPointsRequest
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.PayWithPoints(c.Request.Context(), auth.ActorFrom(c), sid, tid, req, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

// selfCtx извлекает ученика и центр из токена (role=student).
func selfCtx(c *gin.Context) (studentID, tenantID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.Role != auth.RoleStudent || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return 0, 0, false
	}
	return *p.StudentID, *p.TenantID, true
}

func (h *Handler) schedule(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ScheduleFor(c.Request.Context(), sid, tid, c.Query("from"), c.Query("to"))
	httpx.Reply(c, res, err)
}

func (h *Handler) materials(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.Materials(c.Request.Context(), sid, tid)
	httpx.Reply(c, res, err)
}

func (h *Handler) material(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	mid, ok := httpx.IDParam(c, "mid")
	if !ok {
		return
	}
	res, err := h.svc.Material(c.Request.Context(), sid, tid, mid)
	httpx.Reply(c, res, err)
}

func (h *Handler) tests(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.Tests(c.Request.Context(), sid, tid)
	httpx.Reply(c, res, err)
}

func (h *Handler) testDetail(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	testID, perr := strconv.ParseInt(c.Param("tid"), 10, 64)
	if perr != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	res, err := h.svc.TestDetail(c.Request.Context(), sid, tid, testID)
	httpx.Reply(c, res, err)
}

func (h *Handler) startAttempt(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	testID, perr := strconv.ParseInt(c.Param("tid"), 10, 64)
	if perr != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	res, err := h.svc.StartAttempt(c.Request.Context(), sid, tid, testID)
	httpx.Reply(c, res, err)
}

func (h *Handler) submitTest(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	testID, perr := strconv.ParseInt(c.Param("tid"), 10, 64)
	if perr != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	var req struct {
		AttemptID *int64           `json:"attemptId"`
		Answers   []journal.Answer `json:"answers"` // число, массив чисел, строка или null по каждому вопросу попытки
	}
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.SubmitTest(c.Request.Context(), sid, tid, testID, req.AttemptID, req.Answers)
	httpx.Reply(c, res, err)
}

func (h *Handler) points(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.Points(c.Request.Context(), sid, tid)
	httpx.Reply(c, res, err)
}

func (h *Handler) finance(c *gin.Context) {
	sid, tid, ok := selfCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.Finance(c.Request.Context(), sid, tid)
	httpx.Reply(c, res, err)
}
