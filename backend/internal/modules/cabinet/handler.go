package cabinet

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты кабинета центра.
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик кабинета.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (администратор своего центра или SuperAdmin в режиме поддержки).
func (h *Handler) Register(r gin.IRouter) {
	ownerOnly := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner)
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	allStaff := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin, auth.RoleCashier)
	r.GET("/cabinet/centers", allStaff, h.profileCenters)
	r.GET("/centers/:id/profile", allStaff, h.profile)
	r.GET("/centers/:id/people", ownerAdmin, h.people)
	r.GET("/centers/:id/dashboard", ownerAdmin, h.dashboard)
	r.GET("/centers/:id/schedule", ownerAdmin, h.schedule)

	r.GET("/centers/:id/staff", ownerAdmin, h.staffList)
	r.POST("/centers/:id/staff", ownerAdmin, h.staffAdd)
	r.DELETE("/centers/:id/staff/:sid", ownerAdmin, h.staffRemove)

	r.GET("/centers/:id/users", ownerAdmin, h.usersList)
	r.POST("/centers/:id/students", ownerAdmin, h.studentAdd)
	r.PATCH("/centers/:id/students/:sid/status", ownerAdmin, h.studentStatus)

	r.GET("/centers/:id/groups", ownerAdmin, h.groupsList)
	r.GET("/centers/:id/groups/:gid", ownerAdmin, h.groupGet)
	r.POST("/centers/:id/groups", ownerAdmin, h.groupCreate)
	r.PATCH("/centers/:id/groups/:gid", ownerAdmin, h.groupUpdate)
	r.POST("/centers/:id/groups/:gid/students", ownerAdmin, h.groupAddStudent)
	r.DELETE("/centers/:id/groups/:gid/students/:sid", ownerAdmin, h.groupRemoveStudent)

	r.POST("/centers/:id/access", ownerAdmin, h.accessReset)

	r.GET("/centers/:id/rewards", ownerAdmin, h.rewardsList)
	r.POST("/centers/:id/rewards", ownerOnly, h.rewardCreate)
	r.PATCH("/centers/:id/rewards/:rid", ownerOnly, h.rewardUpdate)

	r.GET("/centers/:id/coin-rules", ownerAdmin, h.coinRulesList)
	r.POST("/centers/:id/coin-rules", ownerOnly, h.coinRuleCreate)
	r.PATCH("/centers/:id/coin-rules/:crid", ownerOnly, h.coinRuleUpdate)

	r.GET("/centers/:id/analytics", ownerOnly, h.analytics)
	r.POST("/centers/:id/students/:sid/coin", ownerOnly, h.grantCoin)
}

func (h *Handler) rewardsList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.RewardsList(c.Request.Context(), id, c.Query("status"), optIntQuery(c, "priceFrom"), optIntQuery(c, "priceTo"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) rewardCreate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req RewardRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateReward(c.Request.Context(), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) rewardUpdate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	rid, ok := httpx.IDParam(c, "rid")
	if !ok {
		return
	}
	var req RewardRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateReward(c.Request.Context(), id, rid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) coinRulesList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.CoinRulesList(c.Request.Context(), id, c.Query("scope"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) coinRuleCreate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CoinRuleRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateCoinRule(c.Request.Context(), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) coinRuleUpdate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	crid, ok := httpx.IDParam(c, "crid")
	if !ok {
		return
	}
	var req CoinRuleRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateCoinRule(c.Request.Context(), id, crid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) analytics(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.Analytics(c.Request.Context(), id, optInt(c, "groupId"), optIntQuery(c, "coinFrom"), optIntQuery(c, "coinTo"), c.Query("q"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) grantCoin(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	var req struct {
		Amount int    `json:"amount"`
		Reason string `json:"reason"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.GrantCoin(c.Request.Context(), auth.ActorFrom(c), id, sid, req.Amount, req.Reason)
	httpx.Reply(c, res, err)
}

func (h *Handler) profileCenters(c *gin.Context) {
	p, ok := auth.Principal(c)
	if !ok {
		httpx.Fail(c, apierr.New(apierr.CodeUnauthorized, "Требуется авторизация"))
		return
	}
	// SuperAdmin видит все центры (режим поддержки), сотрудник центра — только свой (BR-022).
	all := p.Role == auth.RoleSuperAdmin
	res, err := h.svc.ProfileCenters(c.Request.Context(), all, p.TenantID)
	httpx.Reply(c, res, err)
}

func (h *Handler) profile(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.Profile(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) people(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.People(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) dashboard(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.Dashboard(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) schedule(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.Schedule(c.Request.Context(), id, c.Query("branch"), optInt(c, "teacherId"))
	httpx.Reply(c, res, err)
}

func (h *Handler) staffList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.StaffList(c.Request.Context(), id, c.Query("role"), c.Query("q"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) staffAdd(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req AddStaffRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AddStaff(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) staffRemove(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.RemoveStaff(c.Request.Context(), auth.ActorFrom(c), id, sid, req.Reason)
	httpx.Reply(c, res, err)
}

func (h *Handler) usersList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.UsersList(c.Request.Context(), id, c.Query("branch"), c.Query("q"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) studentAdd(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req AddStudentRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AddStudent(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) studentStatus(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	var req struct {
		Status string `json:"status"`
		Reason string `json:"reason"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.SetStudentStatus(c.Request.Context(), auth.ActorFrom(c), id, sid, req.Status, req.Reason)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupsList(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	p := httpx.ParsePage(c)
	res, err := h.svc.GroupsList(c.Request.Context(), id, c.Query("course"), c.Query("branch"), optInt(c, "teacherId"), c.Query("status"), p.Page, p.PageSize)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupGet(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "gid")
	if !ok {
		return
	}
	res, err := h.svc.GroupGet(c.Request.Context(), id, gid)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupCreate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var in GroupInput
	if !httpx.BindJSON(c, &in) {
		return
	}
	res, err := h.svc.GroupCreate(c.Request.Context(), id, in)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupUpdate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "gid")
	if !ok {
		return
	}
	var in GroupInput
	if !httpx.BindJSON(c, &in) {
		return
	}
	res, err := h.svc.GroupUpdate(c.Request.Context(), id, gid, in)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupAddStudent(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "gid")
	if !ok {
		return
	}
	var req struct {
		StudentID int64 `json:"studentId"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AddStudentToGroup(c.Request.Context(), id, gid, req.StudentID)
	httpx.Reply(c, res, err)
}

func (h *Handler) groupRemoveStudent(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	gid, ok := httpx.IDParam(c, "gid")
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.RemoveStudentFromGroup(c.Request.Context(), id, gid, sid)
	httpx.Reply(c, res, err)
}

func (h *Handler) accessReset(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req AccessResetRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AccessReset(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func optInt(c *gin.Context, name string) *int64 {
	s := c.Query(name)
	if s == "" {
		return nil
	}
	v, err := strconv.ParseInt(s, 10, 64)
	if err != nil {
		return nil
	}
	return &v
}

func optIntQuery(c *gin.Context, name string) *int {
	s := c.Query(name)
	if s == "" {
		return nil
	}
	v, err := strconv.Atoi(s)
	if err != nil {
		return nil
	}
	return &v
}
