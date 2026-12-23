package acquiring

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// Connection — подключение эквайринга центра. conn_token публичный (в маршруте вебхука), секрет подписи
// хранится зашифрованным (secret_enc, NFR-SEC-040).
type Connection struct {
	ID        int64     `gorm:"column:id;primaryKey"`
	CenterID  int64     `gorm:"column:center_id"`
	ConnToken string    `gorm:"column:conn_token"`
	SecretEnc []byte    `gorm:"column:secret_enc"`
	Provider  string    `gorm:"column:provider"`
	Active    bool      `gorm:"column:active"`
	CreatedAt time.Time `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Connection) TableName() string { return "acquiring_connections" }

// Unmatched — вебхук, который не удалось сопоставить с учеником центра; разбирает администратор.
type Unmatched struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	ConnToken   string       `gorm:"column:conn_token"`
	EventID     string       `gorm:"column:event_id"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	StudentRef  string       `gorm:"column:student_ref"`
	Payload     string       `gorm:"column:payload"`
	Resolved    bool         `gorm:"column:resolved"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Unmatched) TableName() string { return "acquiring_unmatched" }
