package inventory

import "time"

// Статусы актива и выдачи, виды держателя (CTR-AST-010).
const (
	AssetAvailable = "available"
	AssetIssued    = "issued"

	IssueActive   = "issued"
	IssueReturned = "returned"

	HolderStudent = "student"
	HolderStaff   = "staff"
)

// Asset — единичный материальный актив центра.
type Asset struct {
	ID        int64     `gorm:"column:id;primaryKey"`
	CenterID  int64     `gorm:"column:center_id"`
	Name      string    `gorm:"column:name"`
	Category  string    `gorm:"column:category"`
	Status    string    `gorm:"column:status"`
	CreatedAt time.Time `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Asset) TableName() string { return "assets" }

// AssetIssue — выдача актива держателю (ученику или сотруднику) с контролем возврата.
type AssetIssue struct {
	ID         int64      `gorm:"column:id;primaryKey"`
	CenterID   int64      `gorm:"column:center_id"`
	AssetID    int64      `gorm:"column:asset_id"`
	HolderKind string     `gorm:"column:holder_kind"`
	HolderID   int64      `gorm:"column:holder_id"`
	Note       string     `gorm:"column:note"`
	Status     string     `gorm:"column:status"`
	IssuedAt   time.Time  `gorm:"column:issued_at"`
	ReturnedAt *time.Time `gorm:"column:returned_at"`
}

// TableName задаёт имя таблицы для GORM.
func (AssetIssue) TableName() string { return "asset_issues" }
