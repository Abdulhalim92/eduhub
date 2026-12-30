package documents

import (
	"net/http"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — HTTP-обработчики документов (BR-061).
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик документов.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты документов.
func (h *Handler) Register(r gin.IRouter) {
	ownerOnly := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner)
	allStaff := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin, auth.RoleCashier)
	r.GET("/centers/:id/payments/:pid/receipt.pdf", allStaff, h.centerReceipt)
	r.GET("/centers/:id/invoices/:invId/invoice.pdf", ownerOnly, h.centerInvoice)
	r.GET("/centers/:id/invoices/:invId/act.pdf", ownerOnly, h.centerAct)
	r.GET("/centers/:id/salary/teachers/:sid/statement.pdf", ownerOnly, h.centerStatement)
	r.GET("/centers/:id/contract-template", ownerOnly, h.getTemplate)
	r.PUT("/centers/:id/contract-template", ownerOnly, h.setTemplate)

	admin := auth.RequireRole(auth.RoleSuperAdmin)
	r.GET("/billing/invoices/:id/invoice.pdf", admin, h.platformInvoice)
	r.GET("/billing/invoices/:id/act.pdf", admin, h.platformAct)

	r.GET("/me/payments/:pid/receipt.pdf", auth.RequireRole(auth.RoleStudent), h.studentReceipt)
	parent := auth.RequireRole(auth.RoleParent)
	r.GET("/me/children/:sid/payments/:pid/receipt.pdf", parent, h.parentReceipt)
	r.GET("/me/children/:sid/contract.pdf", parent, h.parentContract)
	r.GET("/me/teacher/salary/statement.pdf", auth.RequireRole(auth.RoleTeacher), h.teacherStatement)
}

// sendPDF отдаёт документ вложением; кэширование запрещено (персональные данные).
func sendPDF(c *gin.Context, name string, b []byte, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Header("Content-Disposition", `attachment; filename="`+name+`.pdf"`)
	c.Header("Cache-Control", "no-store")
	c.Data(http.StatusOK, "application/pdf", b)
}

func forbidden(c *gin.Context, msg string) {
	httpx.Fail(c, apierr.New(apierr.CodeForbidden, msg))
}

func (h *Handler) centerReceipt(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	pid, ok := httpx.IDParam(c, "pid")
	if !ok {
		return
	}
	b, err := h.svc.CenterReceipt(c.Request.Context(), id, pid)
	sendPDF(c, "receipt-"+c.Param("pid"), b, err)
}

func (h *Handler) centerInvoice(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	b, err := h.svc.Invoice(c.Request.Context(), &id, c.Param("invId"))
	sendPDF(c, "invoice", b, err)
}

func (h *Handler) centerAct(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	b, err := h.svc.Act(c.Request.Context(), &id, c.Param("invId"))
	sendPDF(c, "act", b, err)
}

func (h *Handler) centerStatement(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	b, err := h.svc.CenterStatement(c.Request.Context(), id, sid, Period{From: c.Query("from"), To: c.Query("to")})
	sendPDF(c, "payouts", b, err)
}

func (h *Handler) getTemplate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ContractTemplate(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) setTemplate(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req ContractTemplateRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.SetContractTemplate(c.Request.Context(), auth.ActorFrom(c), id, req.Text)
	httpx.Reply(c, res, err)
}

func (h *Handler) platformInvoice(c *gin.Context) {
	b, err := h.svc.Invoice(c.Request.Context(), nil, c.Param("id"))
	sendPDF(c, "invoice", b, err)
}

func (h *Handler) platformAct(c *gin.Context) {
	b, err := h.svc.Act(c.Request.Context(), nil, c.Param("id"))
	sendPDF(c, "act", b, err)
}

func (h *Handler) studentReceipt(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.StudentID == nil || p.TenantID == nil {
		forbidden(c, "Доступ только для ученика")
		return
	}
	pid, ok := httpx.IDParam(c, "pid")
	if !ok {
		return
	}
	b, err := h.svc.StudentReceipt(c.Request.Context(), *p.TenantID, *p.StudentID, pid)
	sendPDF(c, "receipt-"+c.Param("pid"), b, err)
}

func parentCtx(c *gin.Context) (accountID, studentID int64, ok bool) {
	p, authed := auth.Principal(c)
	if !authed || p.AccountID == nil {
		forbidden(c, "Доступ только для родителя")
		return 0, 0, false
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return 0, 0, false
	}
	return *p.AccountID, sid, true
}

func (h *Handler) parentReceipt(c *gin.Context) {
	acc, sid, ok := parentCtx(c)
	if !ok {
		return
	}
	pid, ok := httpx.IDParam(c, "pid")
	if !ok {
		return
	}
	b, err := h.svc.ParentReceipt(c.Request.Context(), acc, sid, pid)
	sendPDF(c, "receipt-"+c.Param("pid"), b, err)
}

func (h *Handler) parentContract(c *gin.Context) {
	acc, sid, ok := parentCtx(c)
	if !ok {
		return
	}
	b, err := h.svc.ParentContract(c.Request.Context(), acc, sid)
	sendPDF(c, "contract", b, err)
}

func (h *Handler) teacherStatement(c *gin.Context) {
	p, authed := auth.Principal(c)
	if !authed || p.StaffID == nil || p.TenantID == nil {
		forbidden(c, "Доступ только для преподавателя")
		return
	}
	b, err := h.svc.TeacherStatement(c.Request.Context(), *p.TenantID, *p.StaffID, Period{From: c.Query("from"), To: c.Query("to")})
	sendPDF(c, "payouts", b, err)
}
