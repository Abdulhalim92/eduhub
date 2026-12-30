package journal

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты журнала.
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик журнала.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (администратор своего центра или SuperAdmin в режиме поддержки).
func (h *Handler) Register(r gin.IRouter) {
	ownerOnly := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner)
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/groups/:gid/lessons", ownerAdmin, h.lessonsRange)
	r.POST("/centers/:id/groups/:gid/lessons", ownerAdmin, h.openLesson)
	r.GET("/centers/:id/lessons/:lid", ownerAdmin, h.getLesson)
	r.POST("/centers/:id/lessons/:lid/substitute", ownerAdmin, h.substitute)

	r.GET("/centers/:id/groups/:gid/point-budget", ownerAdmin, h.getBudget)
	r.PUT("/centers/:id/groups/:gid/point-budget", ownerAdmin, h.setBudget)
	r.POST("/centers/:id/groups/:gid/points", ownerOnly, h.grantPoints)

	r.GET("/centers/:id/grade-scale", ownerAdmin, h.getGradeScale)
	r.PUT("/centers/:id/grade-scale", ownerOnly, h.setGradeScale)

	r.POST("/centers/:id/tests", ownerAdmin, h.createTest)
	r.GET("/centers/:id/tests/:tid", ownerAdmin, h.getTest)
	r.POST("/centers/:id/tests/:tid/submit", ownerAdmin, h.submitTest)
}

func (h *Handler) lessonsRange(c *gin.Context) {
	id, gid, ok := centerAndParam(c, "gid")
	if !ok {
		return
	}
	res, err := h.svc.LessonsRange(c.Request.Context(), id, gid, c.Query("from"), c.Query("to"))
	httpx.Reply(c, res, err)
}

func (h *Handler) openLesson(c *gin.Context) {
	id, gid, ok := centerAndParam(c, "gid")
	if !ok {
		return
	}
	var req OpenLessonRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.OpenLesson(c.Request.Context(), id, gid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) getLesson(c *gin.Context) {
	id, lid, ok := centerAndParam(c, "lid")
	if !ok {
		return
	}
	res, err := h.svc.GetLesson(c.Request.Context(), id, lid)
	httpx.Reply(c, res, err)
}

func (h *Handler) substitute(c *gin.Context) {
	id, lid, ok := centerAndParam(c, "lid")
	if !ok {
		return
	}
	var req struct {
		TeacherID int64 `json:"teacherId"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Substitute(c.Request.Context(), auth.ActorFrom(c), id, lid, req.TeacherID)
	httpx.Reply(c, res, err)
}

func (h *Handler) getBudget(c *gin.Context) {
	id, gid, ok := centerAndParam(c, "gid")
	if !ok {
		return
	}
	res, err := h.svc.GetBudget(c.Request.Context(), id, gid)
	httpx.Reply(c, res, err)
}

func (h *Handler) setBudget(c *gin.Context) {
	id, gid, ok := centerAndParam(c, "gid")
	if !ok {
		return
	}
	var req BudgetRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.SetBudget(c.Request.Context(), id, gid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) grantPoints(c *gin.Context) {
	id, gid, ok := centerAndParam(c, "gid")
	if !ok {
		return
	}
	var req GrantPointsRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.GrantPoints(c.Request.Context(), auth.ActorFrom(c), id, gid, req, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) createTest(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateTestRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateTest(c.Request.Context(), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) getTest(c *gin.Context) {
	id, tid, ok := centerAndParam(c, "tid")
	if !ok {
		return
	}
	res, err := h.svc.GetTest(c.Request.Context(), id, tid)
	httpx.Reply(c, res, err)
}

func (h *Handler) submitTest(c *gin.Context) {
	id, tid, ok := centerAndParam(c, "tid")
	if !ok {
		return
	}
	var req SubmitRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.SubmitTest(c.Request.Context(), id, tid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) getGradeScale(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.GradeScale(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) setGradeScale(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req GradeScaleRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.SetGradeScale(c.Request.Context(), auth.ActorFrom(c), id, req.Scale)
	httpx.Reply(c, res, err)
}

func centerAndParam(c *gin.Context, name string) (int64, int64, bool) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return 0, 0, false
	}
	v, ok := httpx.IDParam(c, name)
	if !ok {
		return 0, 0, false
	}
	return id, v, true
}
