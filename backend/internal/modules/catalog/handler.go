package catalog

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает публичный каталог и заявки.
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик каталога.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// RegisterPublic подключает публичные маршруты каталога (без токена).
func (h *Handler) RegisterPublic(r gin.IRoutes) {
	r.GET("/catalog/branches", h.branches)
	r.GET("/catalog/filters", h.filters)
	r.POST("/catalog/leads", h.createLead)
}

// RegisterProtected подключает управление заявками для центра (center_admin/superadmin).
func (h *Handler) RegisterProtected(r gin.IRouter) {
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/leads", ownerAdmin, h.leads)
	r.POST("/centers/:id/leads", ownerAdmin, h.createManual)
	r.POST("/centers/:id/leads/:lid/:action", ownerAdmin, h.transition)
	// Заявка родителя из Web-приложения и её статус (LRN-CAT-010); любой вход по номеру телефона.
	r.GET("/me/trial-requests", h.myRequests)
	r.POST("/me/trial-requests", h.createAppRequest)
}

func accountOf(c *gin.Context) (int64, bool) {
	p, has := auth.Principal(c)
	if !has || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Заявки доступны при входе по номеру телефона"))
		return 0, false
	}
	return *p.AccountID, true
}

func (h *Handler) myRequests(c *gin.Context) {
	acc, ok := accountOf(c)
	if !ok {
		return
	}
	res, err := h.svc.MyRequests(c.Request.Context(), acc)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"items": res})
}

func (h *Handler) createAppRequest(c *gin.Context) {
	acc, ok := accountOf(c)
	if !ok {
		return
	}
	var req AppRequestInput
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.CreateAppRequest(c.Request.Context(), acc, req)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) createManual(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req ManualLeadInput
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.CreateManualLead(c.Request.Context(), auth.ActorFrom(c), id, req)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) branches(c *gin.Context) {
	f := BranchFilter{Direction: c.Query("direction"), City: c.Query("city"), Query: c.Query("q")}
	lat := parseFloat(c.Query("lat"))
	lng := parseFloat(c.Query("lng"))
	if (lat == nil) != (lng == nil) { // нужны обе координаты или ни одной
		lat, lng = nil, nil
	}
	res, err := h.svc.Branches(c.Request.Context(), lat, lng, f)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) filters(c *gin.Context) {
	res, err := h.svc.Filters(c.Request.Context())
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) createLead(c *gin.Context) {
	var req CreateLeadInput
	if err := httpx.ShouldBindJSON(c, &req); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return
	}
	res, err := h.svc.CreateLead(c.Request.Context(), req)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) leads(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.Leads(c.Request.Context(), id, c.Query("status"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) transition(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	lid, err := strconv.ParseInt(c.Param("lid"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	// Тело необязательно: группа и дата для «trial», причина для «decline».
	var in LeadActionInput
	if c.Request.ContentLength != 0 {
		if err := httpx.ShouldBindJSON(c, &in); err != nil {
			httpx.Fail(c, httpx.BindError(err))
			return
		}
	}
	res, err := h.svc.Transition(c.Request.Context(), auth.ActorFrom(c), id, lid, c.Param("action"), in)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func parseFloat(s string) *float64 {
	if s == "" {
		return nil
	}
	v, err := strconv.ParseFloat(s, 64)
	if err != nil {
		return nil
	}
	return &v
}
