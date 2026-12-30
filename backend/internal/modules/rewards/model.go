// Package rewards — заказы наград каталога центра (CTR-CIN-020, BR-055): обмен баллов учеником или родителем,
// выдача и отмена администратором. Каталог (CRUD) ведёт владелец в модуле cabinet.
package rewards

import (
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
)

// Статусы заказа (85-states «Заказ награды»).
const (
	StatusPending   = "pending"
	StatusIssued    = "issued"
	StatusCancelled = "cancelled"
)

// Order — строка reward_orders.
type Order struct {
	ID                 int64              `gorm:"column:id;primaryKey"`
	CenterID           int64              `gorm:"column:center_id"`
	RewardID           int64              `gorm:"column:reward_id"`
	StudentID          int64              `gorm:"column:student_id"`
	Points             int                `gorm:"column:points"`
	Status             string             `gorm:"column:status"`
	Spends             []cashier.LotSpend `gorm:"column:spends;type:jsonb;serializer:json"`
	OrderedByAccountID *int64             `gorm:"column:ordered_by_account_id"`
	OrderedByRole      string             `gorm:"column:ordered_by_role"`
	IssuedBy           *int64             `gorm:"column:issued_by"`
	IssuedAt           *time.Time         `gorm:"column:issued_at"`
	CancelReason       string             `gorm:"column:cancel_reason"`
	CancelledBy        *int64             `gorm:"column:cancelled_by"`
	CancelledAt        *time.Time         `gorm:"column:cancelled_at"`
	CreatedAt          time.Time          `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы.
func (Order) TableName() string { return "reward_orders" }

// rewardRow — награда каталога.
type rewardRow struct {
	ID          int64  `gorm:"column:id"`
	Name        string `gorm:"column:name"`
	Category    string `gorm:"column:category"`
	Description string `gorm:"column:description"`
	ImageFileID *int64 `gorm:"column:image_file_id"`
	Price       int    `gorm:"column:price"`
	Status      string `gorm:"column:status"`
	Remaining   *int   `gorm:"column:remaining"`
}

// orderRow — заказ с названием награды и именем ученика.
type orderRow struct {
	Order
	RewardName  string `gorm:"column:reward_name"`
	StudentName string `gorm:"column:student_name"`
}
