package acquiring

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// Connection — подключение эквайринга центра. conn_token публичный (в маршруте вебхука), секрет подписи
// хранится зашифрованным (secret_enc, NFR-SEC-040).
type Connection struct {
	ID        int64  `gorm:"column:id;primaryKey"`
	CenterID  int64  `gorm:"column:center_id"`
	ConnToken string `gorm:"column:conn_token"`
	SecretEnc []byte `gorm:"column:secret_enc"`
	Provider  string `gorm:"column:provider"`
	Active    bool   `gorm:"column:active"`
	// PaymentURL — страница оплаты провайдера; WebhookFormat — пути полей JSON вебхука (CTR-FIN-060).
	PaymentURL    string            `gorm:"column:payment_url"`
	WebhookFormat map[string]string `gorm:"column:webhook_format;type:jsonb;serializer:json"`
	CreatedAt     time.Time         `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Connection) TableName() string { return "acquiring_connections" }

// Intent — намерение онлайн-оплаты начисления родителем.
type Intent struct {
	ID             int64        `gorm:"column:id;primaryKey"`
	CenterID       int64        `gorm:"column:center_id"`
	ConnectionID   int64        `gorm:"column:connection_id"`
	ChargeID       int64        `gorm:"column:charge_id"`
	StudentID      int64        `gorm:"column:student_id"`
	PayerAccountID int64        `gorm:"column:payer_account_id"`
	Amount         money.Somoni `gorm:"column:amount_somoni"`
	OrderRef       string       `gorm:"column:order_ref"`
	Status         string       `gorm:"column:status"`
	PaymentID      *int64       `gorm:"column:payment_id"`
	CreatedAt      time.Time    `gorm:"column:created_at"`
	PaidAt         *time.Time   `gorm:"column:paid_at"`
	ExpiresAt      *time.Time   `gorm:"column:expires_at"` // после срока неоплаченное намерение — «Истекло»
}

// TableName задаёт имя таблицы для GORM.
func (Intent) TableName() string { return "acquiring_intents" }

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

// Статусы намерения оплаты.
const (
	IntentCreated = "created"
	IntentPaid    = "paid"
	IntentFailed  = "failed"
	IntentExpired = "expired"

	// IntentTTL — срок жизни неоплаченного намерения (страница оплаты провайдера открыта ограниченное время).
	IntentTTL = 60 * time.Minute
)

// chargeDebt — сумма и оплачено по начислению.
type chargeDebt struct {
	Total money.Somoni `gorm:"column:total_somoni"`
	Paid  money.Somoni `gorm:"column:paid_somoni"`
}
