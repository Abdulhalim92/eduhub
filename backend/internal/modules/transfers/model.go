// Package transfers — заявки родителей о переводе (CTR-FIN-065, BR-053): родитель сообщает о переводе на
// кошелёк сотрудника или счёт центра, кассир или администратор подтверждает (создаётся p2p-платёж «Принят»)
// или отклоняет с причиной. Заявка — не платёж; деньги поступают центру, платформа их не принимает (BR-026).
package transfers

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// Статусы заявки (85-states «Заявка о переводе»).
const (
	StatusPending   = "pending"
	StatusConfirmed = "confirmed"
	StatusRejected  = "rejected"
	StatusWithdrawn = "withdrawn"
)

// TransferRequest — строка transfer_requests.
type TransferRequest struct {
	ID               int64        `gorm:"column:id;primaryKey"`
	CenterID         int64        `gorm:"column:center_id"`
	StudentID        int64        `gorm:"column:student_id"`
	GroupID          int64        `gorm:"column:group_id"`
	Period           time.Time    `gorm:"column:period"`
	Amount           money.Somoni `gorm:"column:amount_somoni"`
	TxNo             string       `gorm:"column:tx_no"`
	CardLast4        string       `gorm:"column:card_last4"`
	TransferredOn    time.Time    `gorm:"column:transferred_on"`
	ScreenshotFileID *int64       `gorm:"column:screenshot_file_id"`
	Status           string       `gorm:"column:status"`
	Reason           string       `gorm:"column:reason"`
	DecidedBy        *int64       `gorm:"column:decided_by"`
	DecidedAt        *time.Time   `gorm:"column:decided_at"`
	PaymentID        *int64       `gorm:"column:payment_id"`
	ParentAccountID  int64        `gorm:"column:parent_account_id"`
	CreatedAt        time.Time    `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы.
func (TransferRequest) TableName() string { return "transfer_requests" }

// requestRow — заявка с именами ученика и группы для списков.
type requestRow struct {
	TransferRequest
	StudentName string `gorm:"column:student_name"`
	GroupName   string `gorm:"column:group_name"`
}
