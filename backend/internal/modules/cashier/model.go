package cashier

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// Способы оплаты, статусы чека/смены и типы схем зарплаты (CTR-FIN/CTR-PAY).
const (
	MethodCash      = "cash"
	MethodPOS       = "pos"
	MethodCard      = "card"
	MethodP2P       = "p2p"    // перевод на кошелёк/карту сотрудника (CTR-FIN-060)
	MethodAcquiring = "acq"    // эквайринг центра: платёж из подписанного вебхука (INT-ACQ-010)
	MethodPoints    = "points" // оплата месяца баллами (CTR-FIN-030)

	PayPaid     = "paid"
	PayRefunded = "refunded"

	ShiftOpen   = "open"
	ShiftClosed = "closed"

	SchemeFixed    = "fixed"
	SchemePerHead  = "perhead"
	SchemeRevShare = "revshare"

	ExpenseActive   = "active"
	ExpenseReversed = "reversed"

	ChargeMonthly = "monthly"
	ChargeManual  = "manual"
)

// baseExpenseCategories — базовые категории расходов (CTR-FIN-080); центр может вводить свои.
var baseExpenseCategories = []string{"rent", "salary", "utilities", "ads", "inventory", "tax", "other"}

var payMethods = map[string]bool{MethodCash: true, MethodPOS: true, MethodCard: true, MethodP2P: true, MethodAcquiring: true}

// CashSettings — настройки кассы центра (курс баллов, потолок скидки, срок жизни баллов).
type CashSettings struct {
	CenterID       int64        `gorm:"column:center_id;primaryKey"`
	CoinRate       int          `gorm:"column:coin_rate"`             // баллов за 1 сомони
	MaxDiscountPct int          `gorm:"column:max_discount_pct"`      // потолок скидки, %
	CoinTTLDays    int          `gorm:"column:coin_ttl_days"`         // срок жизни новых лотов баллов, дней
	LargeReversal  money.Somoni `gorm:"column:large_reversal_somoni"` // порог крупного сторно для сигнала, сомони (0 — выкл)
	CreatedAt      time.Time    `gorm:"column:created_at"`
	UpdatedAt      time.Time    `gorm:"column:updated_at"`
}

// PointLot — лот баллов ученика со сроком (CTR-FIN-030). Списание — FIFO по expires_at; остаток
// истёкшего лота сгорает.
type PointLot struct {
	ID        int64      `gorm:"column:id;primaryKey"`
	CenterID  int64      `gorm:"column:center_id"`
	StudentID int64      `gorm:"column:student_id"`
	Amount    int        `gorm:"column:amount"`
	Remaining int        `gorm:"column:remaining"`
	Burned    int        `gorm:"column:burned"` // сколько сгорело по сроку (для аналитики, CTR-COI-010)
	GrantedAt time.Time  `gorm:"column:granted_at"`
	ExpiresAt *time.Time `gorm:"column:expires_at"`
	Source    string     `gorm:"column:source"`
	Note      string     `gorm:"column:note"`
	CreatedAt time.Time  `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (PointLot) TableName() string { return "point_lots" }

// TableName задаёт имя таблицы для GORM.
func (CashSettings) TableName() string { return "cash_settings" }

// ShiftOwner — чья открытая смена ищется: Restricted — кассир или администратор филиала (смена его филиала,
// открытая им; BranchID — значение access.BranchFilter); иначе — общая смена центра без филиала.
type ShiftOwner struct {
	Restricted bool
	BranchID   *int64
	AccountID  *int64
}

// CashShift — кассовая смена.
type CashShift struct {
	ID          int64      `gorm:"column:id;primaryKey"`
	CenterID    int64      `gorm:"column:center_id"`
	CashierName string     `gorm:"column:cashier_name"`
	BranchID    *int64     `gorm:"column:branch_id"`
	OpenedBy    *int64     `gorm:"column:opened_by"`
	OpenedAt    time.Time  `gorm:"column:opened_at"`
	ClosedAt    *time.Time `gorm:"column:closed_at"`
	Status      string     `gorm:"column:status"`
}

// TableName задаёт имя таблицы для GORM.
func (CashShift) TableName() string { return "cash_shifts" }

// Payment — оплата/чек.
type Payment struct {
	ID            int64        `gorm:"column:id;primaryKey"`
	CenterID      int64        `gorm:"column:center_id"`
	StudentID     int64        `gorm:"column:student_id"`
	GroupID       *int64       `gorm:"column:group_id"`
	Purpose       string       `gorm:"column:purpose"`
	AmountDiram   money.Somoni `gorm:"column:amount_somoni"`
	DiscountCoin  int          `gorm:"column:discount_coin"`
	DiscountDiram money.Somoni `gorm:"column:discount_somoni"`
	FinalDiram    money.Somoni `gorm:"column:final_somoni"`
	Method        string       `gorm:"column:method"`
	Lessons       int          `gorm:"column:lessons"`
	ShiftID       *int64       `gorm:"column:shift_id"`
	Status        string       `gorm:"column:status"`
	RefundReason  string       `gorm:"column:refund_reason"`
	ReceiptNo     string       `gorm:"column:receipt_no"`
	CashierName   string       `gorm:"column:cashier_name"`
	RefundedAt    *time.Time   `gorm:"column:refunded_at"`
	CreatedAt     time.Time    `gorm:"column:created_at"`
	// p2p-реквизиты (CTR-FIN-060). Храним только маску (last4), не полный номер карты.
	TxNo      string     `gorm:"column:tx_no"`
	CardLast4 string     `gorm:"column:card_last4"`
	PaidAt    *time.Time `gorm:"column:paid_at"`
	// Сверка платежа (CTR-FIN-070, BR-040). RecordedBy — автор платежа (uid), для правила самосверки.
	RecordedBy     *int64     `gorm:"column:recorded_by"`
	ReconciledAt   *time.Time `gorm:"column:reconciled_at"`
	ReconciledBy   *int64     `gorm:"column:reconciled_by"`
	SelfReconciled bool       `gorm:"column:self_reconciled"`
	// Привязка к начислению месяца (CTR-FIN-020): сколько ушло в переплату — для корректного сторно.
	ChargeID     *int64       `gorm:"column:charge_id"`
	OverpayDiram money.Somoni `gorm:"column:overpay_somoni"`
}

// TableName задаёт имя таблицы для GORM.
func (Payment) TableName() string { return "payments" }

// LessonBalance — оплаченные, не проведённые уроки на (ученик, группа).
type LessonBalance struct {
	StudentID int64     `gorm:"column:student_id;primaryKey"`
	GroupID   int64     `gorm:"column:group_id;primaryKey"`
	Paid      int       `gorm:"column:paid"`
	UpdatedAt time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (LessonBalance) TableName() string { return "lesson_balances" }

// RecurringExpense — шаблон повторяющегося расхода (CTR-FIN-080). Материализуется в expenses за период.
type RecurringExpense struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	Category    string       `gorm:"column:category"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	Note        string       `gorm:"column:note"`
	Active      bool         `gorm:"column:active"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
	DisabledAt  *time.Time   `gorm:"column:disabled_at"`
}

// TableName задаёт имя таблицы для GORM.
func (RecurringExpense) TableName() string { return "recurring_expenses" }

// Expense — расход центра. recurring_id/period заполнены только у материализованных из шаблона.
// Отмена — сторно (status='reversed') с причиной, запись не удаляется (BR-031).
type Expense struct {
	ID             int64        `gorm:"column:id;primaryKey"`
	CenterID       int64        `gorm:"column:center_id"`
	Category       string       `gorm:"column:category"`
	AmountDiram    money.Somoni `gorm:"column:amount_somoni"`
	Note           string       `gorm:"column:note"`
	SpentOn        time.Time    `gorm:"column:spent_on"`
	Period         *time.Time   `gorm:"column:period"`
	RecurringID    *int64       `gorm:"column:recurring_id"`
	Status         string       `gorm:"column:status"`
	ReversalReason string       `gorm:"column:reversal_reason"`
	ReversedAt     *time.Time   `gorm:"column:reversed_at"`
	RecordedBy     *int64       `gorm:"column:recorded_by"`
	BranchID       *int64       `gorm:"column:branch_id"`
	CreatedAt      time.Time    `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Expense) TableName() string { return "expenses" }

// Charge — начисление ученику за месяц на связку «ученик + группа» (CTR-FIN-050). base — цена группы
// на момент создания; total — сумма после корректировок; paid заполняет привязка платежей (3.6).
type Charge struct {
	ID            int64        `gorm:"column:id;primaryKey"`
	CenterID      int64        `gorm:"column:center_id"`
	StudentID     int64        `gorm:"column:student_id"`
	GroupID       int64        `gorm:"column:group_id"`
	Period        time.Time    `gorm:"column:period"`
	BaseDiram     money.Somoni `gorm:"column:base_somoni"`
	DiscountDiram money.Somoni `gorm:"column:discount_somoni"` // снимок ручных скидок (CTR-FIN-100); total = base − discount
	TotalDiram    money.Somoni `gorm:"column:total_somoni"`
	PaidDiram     money.Somoni `gorm:"column:paid_somoni"`
	Source        string       `gorm:"column:source"`
	Note          string       `gorm:"column:note"`
	CreatedAt     time.Time    `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Charge) TableName() string { return "charges" }

// SalaryScheme — схема расчёта зарплаты преподавателя (CTR-PAY-010).
type SalaryScheme struct {
	ID               int64        `gorm:"column:id;primaryKey"`
	CenterID         int64        `gorm:"column:center_id"`
	TeacherID        int64        `gorm:"column:teacher_id"`
	GroupID          *int64       `gorm:"column:group_id"`
	Type             string       `gorm:"column:type"`
	RateDiram        money.Somoni `gorm:"column:rate_somoni"`
	Percent          int          `gorm:"column:percent"`
	LessonPriceDiram money.Somoni `gorm:"column:lesson_price_somoni"`
	CreatedAt        time.Time    `gorm:"column:created_at"`
	UpdatedAt        time.Time    `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (SalaryScheme) TableName() string { return "salary_schemes" }

// SalaryAccrual — начисление зарплаты за проведённое занятие.
type SalaryAccrual struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	TeacherID   int64        `gorm:"column:teacher_id"`
	LessonID    int64        `gorm:"column:lesson_id"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	SchemeType  string       `gorm:"column:scheme_type"`
	Detail      string       `gorm:"column:detail"`
	At          time.Time    `gorm:"column:at"`
}

// TableName задаёт имя таблицы для GORM.
func (SalaryAccrual) TableName() string { return "salary_accruals" }

// Виды ручных записей зарплаты (CTR-PAY-030): аванс и штраф уменьшают выплату, премия увеличивает.
const (
	SalaryAdvance = "advance"
	SalaryFine    = "fine"
	SalaryBonus   = "bonus"
)

var salaryEntryKinds = map[string]bool{SalaryAdvance: true, SalaryFine: true, SalaryBonus: true}

// SalaryEntry — ручная запись зарплаты (аванс/штраф/премия) с обязательной причиной (CTR-PAY-030).
type SalaryEntry struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	TeacherID   int64        `gorm:"column:teacher_id"`
	Kind        string       `gorm:"column:kind"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	Reason      string       `gorm:"column:reason"`
	Period      time.Time    `gorm:"column:period"`
	CreatedBy   string       `gorm:"column:created_by"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (SalaryEntry) TableName() string { return "salary_entries" }

// SalaryPayout — отметка выплаты зарплаты преподавателю за период (ведомость закрыта, CTR-PAY-030).
type SalaryPayout struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	TeacherID   int64        `gorm:"column:teacher_id"`
	Period      time.Time    `gorm:"column:period"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	PaidBy      string       `gorm:"column:paid_by"`
	PaidAt      time.Time    `gorm:"column:paid_at"`
	// Подтверждение выплаты (CTR-PAY-040, BR-054): способ, номер транзакции (безнал) или расписка (наличные).
	Method      string `gorm:"column:method"`
	TxNo        string `gorm:"column:tx_no"`
	ReceiptNote string `gorm:"column:receipt_note"`
	ProofFileID *int64 `gorm:"column:proof_file_id"`
}

// TableName задаёт имя таблицы для GORM.
func (SalaryPayout) TableName() string { return "salary_payouts" }

// Способы получения и выплаты зарплаты (CTR-PAY-040).
const (
	PayoutCard   = "card"   // банковская карта
	PayoutWallet = "wallet" // электронный кошелёк
	PayoutBank   = "bank"   // банковский перевод
	PayoutCash   = "cash"   // наличные в центре
)

var payoutMethods = map[string]bool{PayoutCard: true, PayoutWallet: true, PayoutBank: true, PayoutCash: true}

// Статусы месяца зарплаты для преподавателя: «Начислено» (месяц идёт), «К выплате», «Частично», «Выплачено».
const (
	MonthAccrued = "accrued"
	MonthToPay   = "to_pay"
	MonthPartial = "partial"
	MonthPaid    = "paid"
)

// PayoutMethod — строка staff_payout_methods.
type PayoutMethod struct {
	CenterID       int64     `gorm:"column:center_id;primaryKey"`
	StaffID        int64     `gorm:"column:staff_id;primaryKey"`
	Method         string    `gorm:"column:method"`
	RequisitesEnc  []byte    `gorm:"column:requisites_enc"`
	RequisitesMask string    `gorm:"column:requisites_mask"`
	UpdatedAt      time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы.
func (PayoutMethod) TableName() string { return "staff_payout_methods" }

// lastPayout — способ и время последней выплаты за месяц.
type lastPayout struct {
	Method string     `gorm:"column:method"`
	PaidAt *time.Time `gorm:"column:paid_at"`
}
