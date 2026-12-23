package cashier

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/money"
)

// Handler обслуживает маршруты кассы и зарплат.
type Handler struct {
	svc *Service
}

// NewHandler создаёт обработчик кассы.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (администратор своего центра или SuperAdmin в режиме поддержки).
func (h *Handler) Register(r gin.IRouter) {
	both := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin)

	r.GET("/centers/:id/cash/settings", both, h.getSettings)
	r.PUT("/centers/:id/cash/settings", both, h.updateSettings)

	r.POST("/centers/:id/cash/shifts", both, h.openShift)
	r.GET("/centers/:id/cash/shifts/current", both, h.currentShift)
	r.POST("/centers/:id/cash/shifts/:sid/close", both, h.closeShift)
	r.GET("/centers/:id/cash/shifts/:sid", both, h.getShift)

	r.POST("/centers/:id/payments", both, h.charge)
	r.GET("/centers/:id/payments", both, h.listPayments)
	r.POST("/centers/:id/payments/:pid/refund", both, h.refund)
	r.POST("/centers/:id/payments/:pid/reconcile", both, h.reconcile)

	r.GET("/centers/:id/salary/schemes", both, h.listSchemes)
	r.PUT("/centers/:id/salary/schemes", both, h.upsertScheme)
	r.GET("/centers/:id/salary/accruals", both, h.listAccruals)
	r.POST("/centers/:id/salary/entries", both, h.createSalaryEntry)
	r.GET("/centers/:id/salary/entries", both, h.listSalaryEntries)
	r.POST("/centers/:id/salary/payouts", both, h.markSalaryPayout)
	r.GET("/centers/:id/salary/payouts", both, h.listSalaryPayouts)

	r.POST("/centers/:id/expenses", both, h.addExpense)
	r.GET("/centers/:id/expenses", both, h.listExpenses)
	r.POST("/centers/:id/expenses/:eid/reverse", both, h.reverseExpense)
	r.GET("/centers/:id/expenses/recurring", both, h.listRecurring)
	r.POST("/centers/:id/expenses/recurring", both, h.createRecurring)
	r.POST("/centers/:id/expenses/recurring/:rid/disable", both, h.disableRecurring)
	r.POST("/centers/:id/expenses/recurring/run", both, h.runRecurring)

	r.GET("/centers/:id/reports/profit", both, h.profitReport)
	r.GET("/centers/:id/reports/debtors", both, h.debtors)

	r.POST("/centers/:id/charges", both, h.createCharge)
	r.GET("/centers/:id/charges", both, h.listCharges)
	r.PATCH("/centers/:id/charges/:cid", both, h.correctCharge)
	r.POST("/centers/:id/charges/generate", both, h.generateCharges)
	r.POST("/centers/:id/students/:sid/transfer-debt", both, h.transferDebt)
	r.POST("/centers/:id/points/pay", both, h.payWithPoints)
	r.POST("/centers/:id/points/burn", both, h.burnPoints)

	// Ручные скидки центра (CTR-FIN-100, BR-037): правила и назначения ученикам.
	r.GET("/centers/:id/discount-rules", both, h.listRules)
	r.POST("/centers/:id/discount-rules", both, h.createRule)
	r.POST("/centers/:id/discount-rules/:rid/archive", both, h.archiveRule)
	r.GET("/centers/:id/students/:sid/discounts", both, h.listStudentDiscounts)
	r.POST("/centers/:id/students/:sid/discounts", both, h.assignDiscount)
	r.POST("/centers/:id/students/:sid/family-discounts", both, h.assignFamilyDiscount)
	r.POST("/centers/:id/discount-assignments/:aid/revoke", both, h.revokeDiscount)
}

func (h *Handler) createSalaryEntry(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req CreateSalaryEntryRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateSalaryEntry(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listSalaryEntries(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSalaryEntries(c.Request.Context(), id, teacherID, c.Query("period"))
	reply(c, res, err)
}

func (h *Handler) markSalaryPayout(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req PayoutRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.MarkSalaryPayout(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listSalaryPayouts(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSalaryPayouts(c.Request.Context(), id, teacherID, c.Query("period"))
	reply(c, res, err)
}

func (h *Handler) listRules(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListRules(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) createRule(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req CreateRuleRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateRule(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) archiveRule(c *gin.Context) {
	id, rid, ok := centerAndParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.ArchiveRule(c.Request.Context(), auth.ActorFrom(c), id, rid)
	reply(c, res, err)
}

func (h *Handler) listStudentDiscounts(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ListStudentDiscounts(c.Request.Context(), id, sid)
	reply(c, res, err)
}

func (h *Handler) assignDiscount(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	var req AssignRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.AssignDiscount(c.Request.Context(), auth.ActorFrom(c), id, sid, req)
	reply(c, res, err)
}

func (h *Handler) assignFamilyDiscount(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	var req AssignRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.AssignFamilyDiscount(c.Request.Context(), auth.ActorFrom(c), id, sid, req)
	reply(c, res, err)
}

func (h *Handler) revokeDiscount(c *gin.Context) {
	id, aid, ok := centerAndParam(c, "aid")
	if !ok {
		return
	}
	if err := h.svc.RevokeDiscount(c.Request.Context(), auth.ActorFrom(c), id, aid); err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"status": "revoked"})
}

func idemKey(c *gin.Context) string { return c.GetHeader("Idempotency-Key") }

func (h *Handler) getSettings(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.GetSettings(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) updateSettings(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req UpdateSettingsRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateSettings(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) openShift(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req OpenShiftRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.OpenShift(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) closeShift(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	// Необязательный пересчёт наличности: {countedCash} — при расхождении поднимается сигнал.
	var req struct {
		CountedCash *money.Somoni `json:"countedCash"`
	}
	if !httpx.BindOptionalJSON(c, &req) {
		return
	}
	res, err := h.svc.CloseShift(c.Request.Context(), auth.ActorFrom(c), id, sid, req.CountedCash)
	reply(c, res, err)
}

func (h *Handler) getShift(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.GetShift(c.Request.Context(), id, sid)
	reply(c, res, err)
}

func (h *Handler) currentShift(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.CurrentShift(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) charge(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req ChargeRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.Charge(c.Request.Context(), auth.ActorFrom(c), id, req, idemKey(c))
	reply(c, res, err)
}

func (h *Handler) listPayments(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListPayments(c.Request.Context(), id, c.Query("status"))
	reply(c, res, err)
}

func (h *Handler) refund(c *gin.Context) {
	id, pid, ok := centerAndParam(c, "pid")
	if !ok {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.Refund(c.Request.Context(), auth.ActorFrom(c), id, pid, req.Reason)
	reply(c, res, err)
}

func (h *Handler) reconcile(c *gin.Context) {
	id, pid, ok := centerAndParam(c, "pid")
	if !ok {
		return
	}
	var req struct {
		SelfConfirm bool `json:"selfConfirm"`
	}
	// Тело необязательно: отсутствие selfConfirm равнозначно false; некорректное тело — 400.
	if !httpx.BindOptionalJSON(c, &req) {
		return
	}
	res, err := h.svc.Reconcile(c.Request.Context(), auth.ActorFrom(c), id, pid, req.SelfConfirm)
	reply(c, res, err)
}

func (h *Handler) addExpense(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req AddExpenseRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.AddExpense(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listExpenses(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListExpenses(c.Request.Context(), id, c.Query("period"), c.Query("status"))
	reply(c, res, err)
}

func (h *Handler) reverseExpense(c *gin.Context) {
	id, eid, ok := centerAndParam(c, "eid")
	if !ok {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.ReverseExpense(c.Request.Context(), auth.ActorFrom(c), id, eid, req.Reason)
	reply(c, res, err)
}

func (h *Handler) listRecurring(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.ListRecurring(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) createRecurring(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req CreateRecurringRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateRecurring(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) disableRecurring(c *gin.Context) {
	id, rid, ok := centerAndParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.DisableRecurring(c.Request.Context(), auth.ActorFrom(c), id, rid)
	reply(c, res, err)
}

func (h *Handler) runRecurring(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req struct {
		Period string `json:"period"`
	}
	if !bindJSON(c, &req) {
		return
	}
	created, err := h.svc.MaterializeRecurring(c.Request.Context(), auth.ActorFrom(c), id, req.Period)
	reply(c, gin.H{"created": created}, err)
}

func (h *Handler) createCharge(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req CreateChargeRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateCharge(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listCharges(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	studentID, ok := optionalPositiveID(c, "studentId")
	if !ok {
		return
	}
	res, err := h.svc.ListCharges(c.Request.Context(), id, studentID, c.Query("period"))
	reply(c, res, err)
}

func (h *Handler) correctCharge(c *gin.Context) {
	id, cid, ok := centerAndParam(c, "cid")
	if !ok {
		return
	}
	var req struct {
		Amount money.Somoni `json:"amount"`
		Reason string       `json:"reason"`
	}
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.CorrectCharge(c.Request.Context(), auth.ActorFrom(c), id, cid, req.Amount, req.Reason)
	reply(c, res, err)
}

func (h *Handler) generateCharges(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req struct {
		Period string `json:"period"`
	}
	if !bindJSON(c, &req) {
		return
	}
	created, err := h.svc.GenerateMonthlyCharges(c.Request.Context(), auth.ActorFrom(c), id, req.Period)
	reply(c, gin.H{"created": created}, err)
}

func (h *Handler) payWithPoints(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req PayPointsRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.PayWithPoints(c.Request.Context(), auth.ActorFrom(c), id, req, idemKey(c))
	reply(c, res, err)
}

func (h *Handler) burnPoints(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	burned, err := h.svc.BurnExpiredPoints(c.Request.Context(), auth.ActorFrom(c), id)
	reply(c, gin.H{"burned": burned}, err)
}

func (h *Handler) transferDebt(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	var req struct {
		FromGroupID int64 `json:"fromGroupId"`
		ToGroupID   int64 `json:"toGroupId"`
	}
	if !bindJSON(c, &req) {
		return
	}
	n, err := h.svc.TransferDebt(c.Request.Context(), auth.ActorFrom(c), id, sid, req.FromGroupID, req.ToGroupID)
	reply(c, gin.H{"transferred": n}, err)
}

func (h *Handler) debtors(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.DebtorsSummary(c.Request.Context(), id)
	reply(c, res, err)
}

func (h *Handler) profitReport(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	period := c.Query("period")
	if period == "" {
		period = time.Now().UTC().Format("2006-01")
	}
	res, err := h.svc.ProfitReport(c.Request.Context(), id, period)
	reply(c, res, err)
}

func (h *Handler) listSchemes(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSchemes(c.Request.Context(), id, teacherID)
	reply(c, res, err)
}

func (h *Handler) upsertScheme(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	var req UpsertSchemeRequest
	if !bindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpsertScheme(c.Request.Context(), auth.ActorFrom(c), id, req)
	reply(c, res, err)
}

func (h *Handler) listAccruals(c *gin.Context) {
	id, ok := centerCtx(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListAccruals(c.Request.Context(), id, teacherID, c.Query("from"), c.Query("to"))
	reply(c, res, err)
}

// centerCtx читает id центра и проверяет доступ (свой центр или SuperAdmin). При ошибке сам пишет ответ.
func centerCtx(c *gin.Context) (int64, bool) {
	id, ok := idParam(c, "id")
	if !ok {
		return 0, false
	}
	if err := auth.AuthorizeCenter(c, id); err != nil {
		httpx.Fail(c, err)
		return 0, false
	}
	return id, true
}

func centerAndParam(c *gin.Context, name string) (int64, int64, bool) {
	id, ok := centerCtx(c)
	if !ok {
		return 0, 0, false
	}
	v, ok := idParam(c, name)
	if !ok {
		return 0, 0, false
	}
	return id, v, true
}

// optionalPositiveID читает необязательный query-параметр-фильтр: пусто — 0 («все»); задан, но не целое > 0 — 400.
func optionalPositiveID(c *gin.Context, name string) (int64, bool) {
	raw := c.Query(name)
	if raw == "" {
		return 0, true
	}
	v, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || v <= 0 {
		httpx.Fail(c, apierr.Field("Некорректный идентификатор в фильтре", name, "Положительное целое число"))
		return 0, false
	}
	return v, true
}

func idParam(c *gin.Context, name string) (int64, bool) {
	v, err := strconv.ParseInt(c.Param(name), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	return v, true
}

func bindJSON(c *gin.Context, dst any) bool {
	if err := httpx.ShouldBindJSON(c, dst); err != nil {
		httpx.Fail(c, httpx.BindError(err))
		return false
	}
	return true
}

func reply(c *gin.Context, body any, err error) {
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, body)
}
