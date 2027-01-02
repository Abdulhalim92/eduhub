package cashier

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// SettingsDTO — настройки кассы центра.
type SettingsDTO struct {
	CoinRate            int          `json:"coinRate"`
	MaxDiscountPct      int          `json:"maxDiscountPct"`
	CoinTTLDays         int          `json:"coinTtlDays"`
	LargeReversalSomoni money.Somoni `json:"largeReversalSomoni"`
}

func settingsToDTO(s *CashSettings) SettingsDTO {
	return SettingsDTO{CoinRate: s.CoinRate, MaxDiscountPct: s.MaxDiscountPct, CoinTTLDays: s.CoinTTLDays, LargeReversalSomoni: s.LargeReversal}
}

// PaymentDTO — чек/оплата.
type PaymentDTO struct {
	ID           int64        `json:"id"`
	ReceiptNo    string       `json:"receiptNo"`
	StudentID    int64        `json:"studentId"`
	StudentName  string       `json:"studentName,omitempty"`
	GroupID      *int64       `json:"groupId,omitempty"`
	GroupName    string       `json:"groupName,omitempty"`
	Purpose      string       `json:"purpose"`
	Amount       money.Somoni `json:"amount"`
	DiscountCoin int          `json:"discountCoin"`
	Discount     money.Somoni `json:"discount"`
	Final        money.Somoni `json:"final"`
	Method       string       `json:"method"`
	Lessons      int          `json:"lessons"`
	ShiftID      *int64       `json:"shiftId,omitempty"`
	Status       string       `json:"status"`
	RefundReason string       `json:"refundReason,omitempty"`
	CashierName  string       `json:"cashierName"`
	CreatedAt    time.Time    `json:"createdAt"`
	RefundedAt   *time.Time   `json:"refundedAt,omitempty"`
	// Сверка платежа (CTR-FIN-070, BR-040).
	ReconciledAt   *time.Time `json:"reconciledAt,omitempty"`
	SelfReconciled bool       `json:"selfReconciled"`
	// p2p-реквизиты (CTR-FIN-060): номер транзакции, маска карты (last4), дата перевода.
	TxNo      string     `json:"txNo,omitempty"`
	CardLast4 string     `json:"cardLast4,omitempty"`
	PaidAt    *time.Time `json:"paidAt,omitempty"`
	// Переплата сверх долга месяца (CTR-FIN-020), ушедшая в лишний остаток ученика.
	Overpay money.Somoni `json:"overpay,omitempty"`
}

func paymentToDTO(p *Payment) PaymentDTO {
	return PaymentDTO{
		ID: p.ID, ReceiptNo: p.ReceiptNo, StudentID: p.StudentID, GroupID: p.GroupID, Purpose: p.Purpose,
		Amount: p.AmountDiram, DiscountCoin: p.DiscountCoin, Discount: p.DiscountDiram, Final: p.FinalDiram,
		Method: p.Method, Lessons: p.Lessons, ShiftID: p.ShiftID, Status: p.Status, RefundReason: p.RefundReason,
		CashierName: p.CashierName, CreatedAt: p.CreatedAt, RefundedAt: p.RefundedAt,
		ReconciledAt: p.ReconciledAt, SelfReconciled: p.SelfReconciled,
		TxNo: p.TxNo, CardLast4: p.CardLast4, PaidAt: p.PaidAt, Overpay: p.OverpayDiram,
	}
}

// ExpenseDTO — расход центра (CTR-FIN-080).
type ExpenseDTO struct {
	ID             int64        `json:"id"`
	Category       string       `json:"category"`
	Amount         money.Somoni `json:"amount"`
	Note           string       `json:"note"`
	SpentOn        time.Time    `json:"spentOn"`
	Period         *time.Time   `json:"period,omitempty"`
	RecurringID    *int64       `json:"recurringId,omitempty"`
	Status         string       `json:"status"`
	ReversalReason string       `json:"reversalReason,omitempty"`
	ReversedAt     *time.Time   `json:"reversedAt,omitempty"`
	CreatedAt      time.Time    `json:"createdAt"`
}

func expenseToDTO(e *Expense) ExpenseDTO {
	return ExpenseDTO{
		ID: e.ID, Category: e.Category, Amount: e.AmountDiram, Note: e.Note, SpentOn: e.SpentOn,
		Period: e.Period, RecurringID: e.RecurringID, Status: e.Status,
		ReversalReason: e.ReversalReason, ReversedAt: e.ReversedAt, CreatedAt: e.CreatedAt,
	}
}

// ExpenseListDTO — список расходов и доступные базовые категории.
type ExpenseListDTO struct {
	Items      []ExpenseDTO `json:"items"`
	Categories []string     `json:"categories"`
}

// RecurringDTO — шаблон повторяющегося расхода.
type RecurringDTO struct {
	ID       int64        `json:"id"`
	Category string       `json:"category"`
	Amount   money.Somoni `json:"amount"`
	Note     string       `json:"note"`
	Active   bool         `json:"active"`
}

func recurringToDTO(r *RecurringExpense) RecurringDTO {
	return RecurringDTO{ID: r.ID, Category: r.Category, Amount: r.AmountDiram, Note: r.Note, Active: r.Active}
}

// ProfitReportDTO — отчёт о прибыли владельцу за период (CTR-FIN-080, CTR-FIN-070).
// Деньги и баллы раздельно; расходы (прямые) и зарплата раздельно; прибыль считается по деньгам.
type ProfitReportDTO struct {
	Period         string                  `json:"period"`
	MoneyReceived  money.Somoni            `json:"moneyReceived"`
	PointsUsed     money.Somoni            `json:"pointsUsed"` // баллы как скидка на кассовый платёж
	PointsPaid     money.Somoni            `json:"pointsPaid"` // оплата месяца баллами (CTR-FIN-030)
	Discounts      money.Somoni            `json:"discounts"`  // ручные скидки начислений периода (CTR-FIN-100)
	ByMethod       map[string]money.Somoni `json:"byMethod"`
	ExpensesDirect money.Somoni            `json:"expensesDirect"`
	Salary         money.Somoni            `json:"salary"`
	ExpensesTotal  money.Somoni            `json:"expensesTotal"`
	Profit         money.Somoni            `json:"profit"`
	Unreconciled   money.Somoni            `json:"unreconciled"`
	SelfReconciled money.Somoni            `json:"selfReconciled"`
	Reversals      []ReversalLineDTO       `json:"reversals"`
}

// ReversalLineDTO — строка списка сторнированных платежей.
type ReversalLineDTO struct {
	PaymentID  int64        `json:"paymentId"`
	ReceiptNo  string       `json:"receiptNo"`
	Amount     money.Somoni `json:"amount"`
	Reason     string       `json:"reason"`
	ReversedAt *time.Time   `json:"reversedAt,omitempty"`
}

// ChargeDTO — начисление ученику (CTR-FIN-050). Суммы — целые сомони; долг и просрочка вычисляются.
type ChargeDTO struct {
	ID          int64        `json:"id"`
	StudentID   int64        `json:"studentId"`
	StudentName string       `json:"studentName,omitempty"`
	GroupID     int64        `json:"groupId"`
	GroupName   string       `json:"groupName,omitempty"`
	Period      string       `json:"period"` // YYYY-MM
	Base        money.Somoni `json:"base"`
	Discount    money.Somoni `json:"discount"` // ручные скидки отдельной строкой (CTR-FIN-100)
	Total       money.Somoni `json:"total"`
	Paid        money.Somoni `json:"paid"`
	Outstanding money.Somoni `json:"outstanding"`
	Overdue     bool         `json:"overdue"`
	Source      string       `json:"source"`
	Note        string       `json:"note"`
	// Заполняются только в выдаче ученика/родителя: курс обмена и максимум баллов к применению сейчас.
	CoinRate  int  `json:"coinRate,omitempty"`
	MaxPoints *int `json:"maxPoints,omitempty"`
}

func chargeToDTO(c *Charge, overdue bool) ChargeDTO {
	outstanding := c.TotalDiram - c.PaidDiram
	if outstanding < 0 {
		outstanding = 0
	}
	return ChargeDTO{
		ID: c.ID, StudentID: c.StudentID, GroupID: c.GroupID, Period: c.Period.Format("2006-01"),
		Base: c.BaseDiram, Discount: c.DiscountDiram, Total: c.TotalDiram, Paid: c.PaidDiram, Outstanding: outstanding,
		Overdue: overdue, Source: c.Source, Note: c.Note,
	}
}

// DebtorDTO — строка свода должников (CTR-ANL-010): суммарный остаток и просроченная часть ученика.
type DebtorDTO struct {
	StudentID   int64        `json:"studentId"`
	StudentName string       `json:"studentName,omitempty"`
	Outstanding money.Somoni `json:"outstanding"`
	Overdue     money.Somoni `json:"overdue"`
	Charges     int          `json:"charges"`
}

// ShiftDTO — кассовая смена.
type ShiftDTO struct {
	ID          int64      `json:"id"`
	CenterID    int64      `json:"centerId"`
	CashierName string     `json:"cashierName"`
	OpenedAt    time.Time  `json:"openedAt"`
	ClosedAt    *time.Time `json:"closedAt,omitempty"`
	Status      string     `json:"status"`
}

func shiftToDTO(s *CashShift) ShiftDTO {
	return ShiftDTO{
		ID: s.ID, CenterID: s.CenterID, CashierName: s.CashierName,
		OpenedAt: s.OpenedAt, ClosedAt: s.ClosedAt, Status: s.Status,
	}
}

// ZReport — Z-отчёт смены: разбивка выручки по способам, возвраты, итог.
type ZReport struct {
	Shift    ShiftDTO     `json:"shift"`
	Cash     money.Somoni `json:"cash"`
	POS      money.Somoni `json:"pos"`
	Card     money.Somoni `json:"card"`
	Gross    money.Somoni `json:"gross"`
	Refunds  money.Somoni `json:"refunds"`
	Net      money.Somoni `json:"net"`
	Payments int          `json:"payments"`
	Refunded int          `json:"refunded"`
}

// SchemeDTO — схема расчёта зарплаты преподавателя.
type SchemeDTO struct {
	ID          int64        `json:"id"`
	TeacherID   int64        `json:"teacherId"`
	GroupID     *int64       `json:"groupId,omitempty"`
	Type        string       `json:"type"`
	Rate        money.Somoni `json:"rate"`
	Percent     int          `json:"percent"`
	LessonPrice money.Somoni `json:"lessonPrice"`
}

func schemeToDTO(s *SalaryScheme) SchemeDTO {
	return SchemeDTO{
		ID: s.ID, TeacherID: s.TeacherID, GroupID: s.GroupID, Type: s.Type,
		Rate: s.RateDiram, Percent: s.Percent, LessonPrice: s.LessonPriceDiram,
	}
}

// AccrualDTO — начисление зарплаты за занятие.
type AccrualDTO struct {
	ID         int64        `json:"id"`
	TeacherID  int64        `json:"teacherId"`
	LessonID   int64        `json:"lessonId"`
	Amount     money.Somoni `json:"amount"`
	SchemeType string       `json:"schemeType"`
	Detail     string       `json:"detail"`
	At         time.Time    `json:"at"`
	// Занятие начисления (CTR-PAY-010): группа, курс, филиал ("" — не задан), дата; Substitution — занятие вёл
	// не основной преподаватель группы (CTR-PAY-020).
	GroupID      int64  `json:"groupId"`
	GroupName    string `json:"groupName"`
	Course       string `json:"course"`
	Branch       string `json:"branch"`
	LessonDate   string `json:"lessonDate"`
	Substitution bool   `json:"substitution"`
}

func accrualToDTO(a *SalaryAccrual) AccrualDTO {
	return AccrualDTO{
		ID: a.ID, TeacherID: a.TeacherID, LessonID: a.LessonID, Amount: a.AmountDiram,
		SchemeType: a.SchemeType, Detail: a.Detail, At: a.At,
	}
}

// SalaryEntryDTO — ручная запись зарплаты (аванс/штраф/премия).
type SalaryEntryDTO struct {
	ID        int64        `json:"id"`
	TeacherID int64        `json:"teacherId"`
	Kind      string       `json:"kind"`
	Amount    money.Somoni `json:"amount"`
	Reason    string       `json:"reason"`
	Period    string       `json:"period"` // YYYY-MM
	CreatedAt time.Time    `json:"createdAt"`
}

func salaryEntryToDTO(e *SalaryEntry) SalaryEntryDTO {
	return SalaryEntryDTO{
		ID: e.ID, TeacherID: e.TeacherID, Kind: e.Kind, Amount: e.AmountDiram,
		Reason: e.Reason, Period: e.Period.Format("2006-01"), CreatedAt: e.CreatedAt,
	}
}

// SalaryPayoutDTO — отметка выплаты зарплаты преподавателю за период.
type SalaryPayoutDTO struct {
	ID          int64        `json:"id"`
	TeacherID   int64        `json:"teacherId"`
	Period      string       `json:"period"` // YYYY-MM
	Amount      money.Somoni `json:"amount"`
	PaidAt      time.Time    `json:"paidAt"`
	Method      string       `json:"method"`
	TxNo        string       `json:"txNo"`
	ReceiptNote string       `json:"receiptNote"`
	ProofFileID *int64       `json:"proofFileId"`
}

func salaryPayoutToDTO(p *SalaryPayout) SalaryPayoutDTO {
	return SalaryPayoutDTO{
		ID: p.ID, TeacherID: p.TeacherID, Period: p.Period.Format("2006-01"),
		Amount: p.AmountDiram, PaidAt: p.PaidAt, Method: p.Method, TxNo: p.TxNo, ReceiptNote: p.ReceiptNote, ProofFileID: p.ProofFileID,
	}
}

// PayoutMethodRequest — способ получения и реквизиты (для наличных реквизиты не нужны).
type PayoutMethodRequest struct {
	Method     string `json:"method"`
	Requisites string `json:"requisites"`
}

// PayoutMethodDTO — способ получения с маской реквизитов (полный номер не отдаётся, BR-054).
type PayoutMethodDTO struct {
	Method    string     `json:"method"` // пусто — способ не указан
	Mask      string     `json:"mask"`
	UpdatedAt *time.Time `json:"updatedAt"`
}

// PayoutRequisitesDTO — полные реквизиты для владельца центра при выплате.
type PayoutRequisitesDTO struct {
	Method     string `json:"method"`
	Requisites string `json:"requisites"`
	Mask       string `json:"mask"`
}

// PayoutRequest — отметка выплаты за месяц: сумма (nil — весь остаток), способ и подтверждение.
type PayoutRequest struct {
	TeacherID   int64         `json:"teacherId"`
	Period      string        `json:"period"` // ГГГГ-ММ
	Amount      *money.Somoni `json:"amount"`
	Method      string        `json:"method"`
	TxNo        string        `json:"txNo"`        // обязателен для безналичной выплаты
	ReceiptNote string        `json:"receiptNote"` // обязателен для наличных (номер или описание расписки)
	ProofFileID *int64        `json:"proofFileId"` // необязательный файл подтверждения
}

// SalaryMonthDTO — месяц зарплаты преподавателя: начислено, выплачено, статус, последний способ и дата.
type SalaryMonthDTO struct {
	Period     string       `json:"period"`
	Net        money.Somoni `json:"net"`
	Paid       money.Somoni `json:"paid"`
	Status     string       `json:"status"`
	Method     string       `json:"method"`
	LastPaidAt *time.Time   `json:"lastPaidAt"`
}

// IncomeCertificateDTO — справка о доходе за период (данные; справка о выплатах в PDF — documents, BR-061).
type IncomeCertificateDTO struct {
	CenterName   string           `json:"centerName"`
	TeacherName  string           `json:"teacherName"`
	From         string           `json:"from"`
	To           string           `json:"to"`
	Months       []SalaryMonthDTO `json:"months"`
	TotalAccrued money.Somoni     `json:"totalAccrued"`
	TotalPaid    money.Somoni     `json:"totalPaid"`
	IssuedAt     time.Time        `json:"issuedAt"`
}
