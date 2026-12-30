package rewards

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты каталога и заказов наград для ученика, родителя и кабинета центра.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты.
func (h *Handler) Register(r gin.IRouter) {
	st := auth.RequireRole(auth.RoleStudent)
	r.GET("/me/rewards", st, h.studentCatalog)
	r.POST("/me/rewards/:rid/redeem", st, h.studentRedeem)
	r.GET("/me/reward-orders", st, h.studentOrders)
	p := auth.RequireRole(auth.RoleParent)
	r.GET("/me/children/:sid/rewards", p, h.childCatalog)
	r.POST("/me/children/:sid/rewards/:rid/redeem", p, h.childRedeem)
	r.GET("/me/children/:sid/reward-orders", p, h.childOrders)
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/reward-orders", ownerAdmin, h.centerOrders)
	r.POST("/centers/:id/reward-orders/:oid/issue", ownerAdmin, h.issue)
	r.POST("/centers/:id/reward-orders/:oid/cancel", ownerAdmin, h.cancel)
}

// customer — заказчик из токена: роль, аккаунт, центр (для ученика) и ученик.
type customer struct {
	role                           string
	accountID, tenantID, studentID int64
}

func studentCtx(c *gin.Context) (customer, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.StudentID == nil || p.TenantID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для ученика"))
		return customer{}, false
	}
	var acc int64
	if p.AccountID != nil {
		acc = *p.AccountID
	}
	return customer{role: auth.RoleStudent, accountID: acc, tenantID: *p.TenantID, studentID: *p.StudentID}, true
}

func parentCtx(c *gin.Context) (customer, bool) {
	p, ok := auth.Principal(c)
	if !ok || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Доступ только для родителя"))
		return customer{}, false
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return customer{}, false
	}
	return customer{role: auth.RoleParent, accountID: *p.AccountID, studentID: sid}, true
}

func (h *Handler) catalog(c *gin.Context, a customer) {
	res, err := h.svc.Catalog(c.Request.Context(), a.role, a.accountID, a.tenantID, a.studentID)
	httpx.Reply(c, res, err)
}

func (h *Handler) redeem(c *gin.Context, a customer) {
	rid, ok := httpx.IDParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.Redeem(c.Request.Context(), auth.ActorFrom(c), a.role, a.accountID, a.tenantID, a.studentID, rid, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

func (h *Handler) orders(c *gin.Context, a customer) {
	res, err := h.svc.MyOrders(c.Request.Context(), a.role, a.accountID, a.tenantID, a.studentID)
	httpx.Reply(c, gin.H{"items": res}, err)
}

func (h *Handler) studentCatalog(c *gin.Context) {
	if a, ok := studentCtx(c); ok {
		h.catalog(c, a)
	}
}

func (h *Handler) studentRedeem(c *gin.Context) {
	if a, ok := studentCtx(c); ok {
		h.redeem(c, a)
	}
}

func (h *Handler) studentOrders(c *gin.Context) {
	if a, ok := studentCtx(c); ok {
		h.orders(c, a)
	}
}

func (h *Handler) childCatalog(c *gin.Context) {
	if a, ok := parentCtx(c); ok {
		h.catalog(c, a)
	}
}

func (h *Handler) childRedeem(c *gin.Context) {
	if a, ok := parentCtx(c); ok {
		h.redeem(c, a)
	}
}

func (h *Handler) childOrders(c *gin.Context) {
	if a, ok := parentCtx(c); ok {
		h.orders(c, a)
	}
}

func (h *Handler) centerOrders(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.CenterOrders(c.Request.Context(), id, c.Query("status"), httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) issue(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	oid, ok := httpx.IDParam(c, "oid")
	if !ok {
		return
	}
	res, err := h.svc.Issue(c.Request.Context(), auth.ActorFrom(c), id, oid)
	httpx.Reply(c, res, err)
}

func (h *Handler) cancel(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	oid, ok := httpx.IDParam(c, "oid")
	if !ok {
		return
	}
	var req CancelOrderRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Cancel(c.Request.Context(), auth.ActorFrom(c), id, oid, req.Reason)
	httpx.Reply(c, res, err)
}
