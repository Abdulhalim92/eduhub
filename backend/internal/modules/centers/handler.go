package centers

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает маршруты центров.
type Handler struct {
	svc *Service
}

// NewHandler создаёт HTTP-обработчик центров.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты центров (только SuperAdmin).
func (h *Handler) Register(r gin.IRouter) {
	admin := auth.RequireRole(auth.RoleSuperAdmin)
	r.GET("/centers", admin, h.list)
	r.GET("/centers/:id", admin, h.get)
	r.POST("/centers", admin, h.connect)
	r.POST("/centers/offers", admin, h.sendOffers)
	r.POST("/centers/remind", admin, h.remind)
	r.GET("/centers/name-available", admin, h.nameAvailable)
	r.GET("/centers/churn", admin, h.churn)
	r.GET("/centers/expiring", admin, h.expiring)
	r.GET("/plans/near-limit", admin, h.nearLimit)
	r.PUT("/centers/:id/manager", admin, h.setManager)
	r.POST("/centers/:id/contact", admin, h.markContacted)
	r.POST("/centers/:id/admin-access", admin, h.adminAccess)
	r.POST("/centers/:id/status", admin, h.setStatus)
	r.POST("/support/sessions", admin, h.enterSupport)
}

func (h *Handler) list(c *gin.Context) {
	page := httpx.ParsePage(c)
	res, err := h.svc.List(c.Request.Context(), ListQuery{
		Q:        c.Query("q"),
		Plan:     c.Query("plan"),
		City:     c.Query("city"),
		Filter:   c.Query("filter"),
		Page:     page.Page,
		PageSize: page.PageSize,
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) get(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	dto, err := h.svc.DTOByID(c.Request.Context(), id)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, dto)
}

func (h *Handler) churn(c *gin.Context) {
	res, err := h.svc.Churn(c.Request.Context(), c.Query("filter"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) expiring(c *gin.Context) {
	within, _ := strconv.Atoi(c.Query("withinDays"))
	res, err := h.svc.Expiring(c.Request.Context(), within)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) nearLimit(c *gin.Context) {
	threshold := nearLimitPct // порог по умолчанию (BR-021)
	if v, err := strconv.Atoi(c.Query("threshold")); err == nil && v >= 1 && v <= 100 {
		threshold = v
	}
	res, err := h.svc.NearLimit(c.Request.Context(), threshold)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) connect(c *gin.Context) {
	var req ConnectInput
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.Connect(c.Request.Context(), auth.ActorFrom(c), req)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) sendOffers(c *gin.Context) {
	var req SendOffersRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.SendOffers(c.Request.Context(), auth.ActorFrom(c), req.IDs, req.PlanID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) remind(c *gin.Context) {
	var req RemindRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.RemindCenters(c.Request.Context(), auth.ActorFrom(c), req.IDs)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) nameAvailable(c *gin.Context) {
	available, err := h.svc.NameAvailable(c.Request.Context(), c.Query("name"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"available": available})
}

func (h *Handler) setManager(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req SetManagerRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	dto, err := h.svc.SetManager(c.Request.Context(), auth.ActorFrom(c), id, req.Manager)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, dto)
}

func (h *Handler) markContacted(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	dto, err := h.svc.MarkContacted(c.Request.Context(), id)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, dto)
}

func (h *Handler) adminAccess(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req AdminAccessRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.ResetAdminAccess(c.Request.Context(), auth.ActorFrom(c), id, req.Reason)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) setStatus(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req StatusRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	dto, err := h.svc.SetStatus(c.Request.Context(), auth.ActorFrom(c), id, req.Status, req.Reason)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, dto)
}

func (h *Handler) enterSupport(c *gin.Context) {
	var req SupportRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.EnterSupport(c.Request.Context(), auth.ActorFrom(c), req.CenterID, req.Reason)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func idParam(c *gin.Context) (int64, error) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		return 0, apierr.New(apierr.CodeValidation, "Некорректный идентификатор центра")
	}
	return id, nil
}
