package notify

import "time"

// Статусы уведомления.
const (
	StatusPending = "pending"
	StatusSent    = "sent"
	StatusFailed  = "failed"
)

// Notification — уведомление получателю (INT-NTF-010).
type Notification struct {
	ID          int64      `gorm:"column:id;primaryKey"`
	AccountID   int64      `gorm:"column:account_id"`
	CenterID    *int64     `gorm:"column:center_id"`
	EventKey    string     `gorm:"column:event_key"`
	Channel     string     `gorm:"column:channel"`
	TemplateKey string     `gorm:"column:template_key"`
	Lang        string     `gorm:"column:lang"`
	Body        string     `gorm:"column:body"`
	Status      string     `gorm:"column:status"`
	Attempts    int        `gorm:"column:attempts"`
	CreatedAt   time.Time  `gorm:"column:created_at"`
	SentAt      *time.Time `gorm:"column:sent_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Notification) TableName() string { return "notifications" }
