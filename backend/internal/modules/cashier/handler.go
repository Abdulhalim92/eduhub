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
	ownerOnly := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner)
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	allStaff := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin, auth.RoleCashier)

	r.GET("/centers/:id/cash/settings", allStaff, h.getSettings)
	r.PUT("/centers/:id/cash/settings", ownerOnly, h.updateSettings)

	r.POST("/centers/:id/cash/shifts", allStaff, h.openShift)
	r.GET("/centers/:id/cash/shifts/current", allStaff, h.currentShift)
	r.POST("/centers/:id/cash/shifts/:sid/close", allStaff, h.closeShift)
	r.GET("/centers/:id/cash/shifts/:sid", allStaff, h.getShift)

	r.POST("/centers/:id/payments", allStaff, h.charge)
	r.GET("/centers/:id/payments", allStaff, h.listPayments)
	r.POST("/centers/:id/payments/:pid/refund", ownerAdmin, h.refund)
	r.POST("/centers/:id/payments/:pid/reconcile", ownerAdmin, h.reconcile)

	r.GET("/centers/:id/salary/schemes", ownerOnly, h.listSchemes)
	r.PUT("/centers/:id/salary/schemes", ownerOnly, h.upsertScheme)
	r.GET("/centers/:id/salary/accruals", ownerOnly, h.listAccruals)
	r.POST("/centers/:id/salary/entries", ownerOnly, h.createSalaryEntry)
	r.GET("/centers/:id/salary/entries", ownerOnly, h.listSalaryEntries)
	r.POST("/centers/:id/salary/payouts", ownerOnly, h.markSalaryPayout)
	r.GET("/centers/:id/salary/payouts", ownerOnly, h.listSalaryPayouts)
	r.GET("/centers/:id/salary/payout-methods/:sid", ownerOnly, h.payoutRequisites)

	r.POST("/centers/:id/expenses", ownerAdmin, h.addExpense)
	r.GET("/centers/:id/expenses", ownerAdmin, h.listExpenses)
	r.POST("/centers/:id/expenses/:eid/reverse", ownerAdmin, h.reverseExpense)
	r.GET("/centers/:id/expenses/recurring", ownerOnly, h.listRecurring)
	r.POST("/centers/:id/expenses/recurring", ownerOnly, h.createRecurring)
	r.POST("/centers/:id/expenses/recurring/:rid/disable", ownerOnly, h.disableRecurring)
	r.POST("/centers/:id/expenses/recurring/run", ownerOnly, h.runRecurring)

	r.GET("/centers/:id/reports/profit", ownerOnly, h.profitReport)
	r.GET("/centers/:id/reports/debtors", allStaff, h.debtors)

	r.POST("/centers/:id/charges", ownerAdmin, h.createCharge)
	r.GET("/centers/:id/charges", ownerAdmin, h.listCharges)
	r.PATCH("/centers/:id/charges/:cid", ownerAdmin, h.correctCharge)
	r.POST("/centers/:id/charges/generate", ownerAdmin, h.generateCharges)
	r.POST("/centers/:id/students/:sid/transfer-debt", ownerAdmin, h.transferDebt)
	r.POST("/centers/:id/points/pay", allStaff, h.payWithPoints)
	r.POST("/centers/:id/points/burn", ownerOnly, h.burnPoints)

	// Ручные скидки центра (CTR-FIN-100, BR-037): правила и назначения ученикам.
	r.GET("/centers/:id/discount-rules", ownerAdmin, h.listRules)
	r.POST("/centers/:id/discount-rules", ownerOnly, h.createRule)
	r.POST("/centers/:id/discount-rules/:rid/archive", ownerOnly, h.archiveRule)
	r.GET("/centers/:id/students/:sid/discounts", ownerAdmin, h.listStudentDiscounts)
	r.POST("/centers/:id/students/:sid/discounts", ownerAdmin, h.assignDiscount)
	r.POST("/centers/:id/students/:sid/family-discounts", ownerAdmin, h.assignFamilyDiscount)
	r.POST("/centers/:id/discount-assignments/:aid/revoke", ownerAdmin, h.revokeDiscount)
}

func (h *Handler) createSalaryEntry(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateSalaryEntryRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateSalaryEntry(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) listSalaryEntries(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSalaryEntries(c.Request.Context(), id, teacherID, c.Query("period"))
	httpx.Reply(c, res, err)
}

func (h *Handler) markSalaryPayout(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req PayoutRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.MarkSalaryPayout(c.Request.Context(), auth.ActorFrom(c), id, req, c.GetHeader("Idempotency-Key"))
	httpx.Reply(c, res, err)
}

// payoutRequisites — полные реквизиты преподавателя для выплаты; только владелец центра (BR-054).
func (h *Handler) payoutRequisites(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	sid, err := strconv.ParseInt(c.Param("sid"), 10, 64)
	if err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return
	}
	res, err := h.svc.OwnerPayoutRequisites(c.Request.Context(), auth.ActorFrom(c), id, sid)
	httpx.Reply(c, res, err)
}

func (h *Handler) listSalaryPayouts(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSalaryPayouts(c.Request.Context(), id, teacherID, c.Query("period"))
	httpx.Reply(c, res, err)
}

func (h *Handler) listRules(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListRules(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) createRule(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateRuleRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateRule(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) archiveRule(c *gin.Context) {
	id, rid, ok := centerAndParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.ArchiveRule(c.Request.Context(), auth.ActorFrom(c), id, rid)
	httpx.Reply(c, res, err)
}

func (h *Handler) listStudentDiscounts(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ListStudentDiscounts(c.Request.Context(), id, sid)
	httpx.Reply(c, res, err)
}

func (h *Handler) assignDiscount(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	var req AssignRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AssignDiscount(c.Request.Context(), auth.ActorFrom(c), id, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) assignFamilyDiscount(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	var req AssignRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AssignFamilyDiscount(c.Request.Context(), auth.ActorFrom(c), id, sid, req)
	httpx.Reply(c, res, err)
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
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.GetSettings(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) updateSettings(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req UpdateSettingsRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateSettings(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) openShift(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req OpenShiftRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.OpenShift(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
}

func (h *Handler) getShift(c *gin.Context) {
	id, sid, ok := centerAndParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.GetShift(c.Request.Context(), id, sid)
	httpx.Reply(c, res, err)
}

func (h *Handler) currentShift(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.CurrentShift(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) charge(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req ChargeRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Charge(c.Request.Context(), auth.ActorFrom(c), id, req, idemKey(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) listPayments(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListPayments(c.Request.Context(), id, c.Query("status"))
	httpx.Reply(c, res, err)
}

func (h *Handler) refund(c *gin.Context) {
	id, pid, ok := centerAndParam(c, "pid")
	if !ok {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.Refund(c.Request.Context(), auth.ActorFrom(c), id, pid, req.Reason)
	httpx.Reply(c, res, err)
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
	httpx.Reply(c, res, err)
}

func (h *Handler) addExpense(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req AddExpenseRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.AddExpense(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) listExpenses(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListExpenses(c.Request.Context(), id, c.Query("period"), c.Query("status"))
	httpx.Reply(c, res, err)
}

func (h *Handler) reverseExpense(c *gin.Context) {
	id, eid, ok := centerAndParam(c, "eid")
	if !ok {
		return
	}
	var req struct {
		Reason string `json:"reason"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.ReverseExpense(c.Request.Context(), auth.ActorFrom(c), id, eid, req.Reason)
	httpx.Reply(c, res, err)
}

func (h *Handler) listRecurring(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.ListRecurring(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) createRecurring(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateRecurringRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateRecurring(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) disableRecurring(c *gin.Context) {
	id, rid, ok := centerAndParam(c, "rid")
	if !ok {
		return
	}
	res, err := h.svc.DisableRecurring(c.Request.Context(), auth.ActorFrom(c), id, rid)
	httpx.Reply(c, res, err)
}

func (h *Handler) runRecurring(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req struct {
		Period string `json:"period"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	created, err := h.svc.MaterializeRecurring(c.Request.Context(), auth.ActorFrom(c), id, req.Period)
	httpx.Reply(c, gin.H{"created": created}, err)
}

func (h *Handler) createCharge(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req CreateChargeRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateCharge(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) listCharges(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	studentID, ok := optionalPositiveID(c, "studentId")
	if !ok {
		return
	}
	res, err := h.svc.ListCharges(c.Request.Context(), id, studentID, c.Query("period"))
	httpx.Reply(c, res, err)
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
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CorrectCharge(c.Request.Context(), auth.ActorFrom(c), id, cid, req.Amount, req.Reason)
	httpx.Reply(c, res, err)
}

func (h *Handler) generateCharges(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req struct {
		Period string `json:"period"`
	}
	if !httpx.BindJSON(c, &req) {
		return
	}
	created, err := h.svc.GenerateMonthlyCharges(c.Request.Context(), auth.ActorFrom(c), id, req.Period)
	httpx.Reply(c, gin.H{"created": created}, err)
}

func (h *Handler) payWithPoints(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req PayPointsRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.PayWithPoints(c.Request.Context(), auth.ActorFrom(c), id, req, idemKey(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) burnPoints(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	burned, err := h.svc.BurnExpiredPoints(c.Request.Context(), auth.ActorFrom(c), id)
	httpx.Reply(c, gin.H{"burned": burned}, err)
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
	if !httpx.BindJSON(c, &req) {
		return
	}
	n, err := h.svc.TransferDebt(c.Request.Context(), auth.ActorFrom(c), id, sid, req.FromGroupID, req.ToGroupID)
	httpx.Reply(c, gin.H{"transferred": n}, err)
}

func (h *Handler) debtors(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	res, err := h.svc.DebtorsSummary(c.Request.Context(), id)
	httpx.Reply(c, res, err)
}

func (h *Handler) profitReport(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	period := c.Query("period")
	if period == "" {
		period = time.Now().UTC().Format("2006-01")
	}
	res, err := h.svc.ProfitReport(c.Request.Context(), id, period)
	httpx.Reply(c, res, err)
}

func (h *Handler) listSchemes(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListSchemes(c.Request.Context(), id, teacherID)
	httpx.Reply(c, res, err)
}

func (h *Handler) upsertScheme(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	var req UpsertSchemeRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpsertScheme(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) listAccruals(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	teacherID, ok := optionalPositiveID(c, "teacherId")
	if !ok {
		return
	}
	res, err := h.svc.ListAccruals(c.Request.Context(), id, teacherID, c.Query("from"), c.Query("to"))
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
