package documents

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// ContractMaxLen — предел длины шаблона договора в символах; совпадает с CHECK centers.contract_template.
const ContractMaxLen = 20000

// receiptRow — платёж ученика с реквизитами центра для квитанции.
type receiptRow struct {
	ID           int64        `gorm:"column:id"`
	ReceiptNo    string       `gorm:"column:receipt_no"`
	Purpose      string       `gorm:"column:purpose"`
	Method       string       `gorm:"column:method"`
	Status       string       `gorm:"column:status"`
	Lessons      int          `gorm:"column:lessons"`
	CashierName  string       `gorm:"column:cashier_name"`
	CreatedAt    time.Time    `gorm:"column:created_at"`
	RefundedAt   *time.Time   `gorm:"column:refunded_at"`
	RefundReason string       `gorm:"column:refund_reason"`
	CardLast4    string       `gorm:"column:card_last4"`
	TxNo         string       `gorm:"column:tx_no"`
	Amount       money.Somoni `gorm:"column:amount_somoni"`
	Discount     money.Somoni `gorm:"column:discount_somoni"`
	Final        money.Somoni `gorm:"column:final_somoni"`
	StudentName  string       `gorm:"column:student_name"`
	GroupName    string       `gorm:"column:group_name"`
	CenterName   string       `gorm:"column:center_name"`
	CenterCity   string       `gorm:"column:center_city"`
	CenterPhone  string       `gorm:"column:center_phone"`
}

// invoiceRow — счёт платформы центру.
type invoiceRow struct {
	ID          string       `gorm:"column:id"`
	CenterID    int64        `gorm:"column:center_id"`
	Purpose     string       `gorm:"column:purpose"`
	Status      string       `gorm:"column:status"`
	IssuedAt    time.Time    `gorm:"column:issued_at"`
	DueAt       *time.Time   `gorm:"column:due_at"`
	PaidAt      *time.Time   `gorm:"column:paid_at"`
	Amount      money.Somoni `gorm:"column:amount_somoni"`
	CenterName  string       `gorm:"column:center_name"`
	CenterCity  string       `gorm:"column:center_city"`
	CenterPhone string       `gorm:"column:center_phone"`
	CenterOwner string       `gorm:"column:center_owner"`
}

// teacherRow — преподаватель и его центр.
type teacherRow struct {
	Name       string `gorm:"column:name"`
	CenterName string `gorm:"column:center_name"`
}

// payoutRow — выплата преподавателю.
type payoutRow struct {
	Period time.Time    `gorm:"column:period"`
	PaidAt time.Time    `gorm:"column:paid_at"`
	PaidBy string       `gorm:"column:paid_by"`
	Method string       `gorm:"column:method"`
	Amount money.Somoni `gorm:"column:amount_somoni"`
}

// childRow — ребёнок, его группа и шаблон договора центра.
type childRow struct {
	Name       string        `gorm:"column:name"`
	GroupName  *string       `gorm:"column:group_name"`
	Price      *money.Somoni `gorm:"column:price_somoni"`
	CenterName string        `gorm:"column:center_name"`
	Template   string        `gorm:"column:contract_template"`
}
