package auditlog

import (
	"strconv"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler обслуживает чтение журнала аудита платформы (только SuperAdmin).
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик журнала.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршрут журнала.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/audit", auth.RequireRole(auth.RoleSuperAdmin), h.list)
	r.POST("/audit/verify", auth.RequireRole(auth.RoleSuperAdmin), h.verify)
	// Лента активности по центрам (GET /centers/activity) — журнал аудита, сужённый до событий центров.
	r.GET("/centers/activity", auth.RequireRole(auth.RoleSuperAdmin), h.centersActivity)
	// Журнал своего центра (BR-060): владелец и веб-админ центра; чужой центр закрывает гейт центра.
	r.GET("/centers/:id/audit", auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner), h.centerAudit)
}

func (h *Handler) centerAudit(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	pg := httpx.ParsePage(c)
	res, err := h.svc.CenterList(c.Request.Context(), id, CenterQuery{
		Action: c.Query("action"), Actor: c.Query("actor"), From: c.Query("from"), To: c.Query("to"),
		Page: pg.Page, PageSize: pg.PageSize,
	})
	httpx.Reply(c, res, err)
}

func (h *Handler) centersActivity(c *gin.Context) {
	pg := httpx.ParsePage(c)
	days, err := strconv.Atoi(c.Query("days"))
	if err != nil || days < 0 {
		days = 0
	}
	q := ListQuery{
		Q:          c.Query("q"),
		Action:     c.Query("action"),
		EntityType: "center", // лента по центрам: подключение, блокировка, смена тарифа, доступ, баланс
		Days:       days,
		Page:       pg.Page,
		PageSize:   pg.PageSize,
	}
	res, err := h.svc.List(c.Request.Context(), q)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) verify(c *gin.Context) {
	res, err := h.svc.Verify(c.Request.Context())
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) list(c *gin.Context) {
	pg := httpx.ParsePage(c)
	days, err := strconv.Atoi(c.Query("days"))
	if err != nil || days < 0 {
		days = 0
	}
	q := ListQuery{
		Q:          c.Query("q"),
		Action:     c.Query("action"),
		EntityType: c.Query("entityType"),
		Days:       days,
		Page:       pg.Page,
		PageSize:   pg.PageSize,
	}
	res, err := h.svc.List(c.Request.Context(), q)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}
