package acquiring

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// ConnectionDTO — подключение эквайринга. Secret заполняется только при создании (показывается один раз).
type ConnectionDTO struct {
	ID       int64  `json:"id"`
	Token    string `json:"token"`
	Secret   string `json:"secret,omitempty"`
	Provider string `json:"provider"`
	Active   bool   `json:"active"`
}

func connectionToDTO(c *Connection) ConnectionDTO {
	return ConnectionDTO{ID: c.ID, Token: c.ConnToken, Provider: c.Provider, Active: c.Active}
}

// UnmatchedDTO — неразобранный платёж эквайринга.
type UnmatchedDTO struct {
	ID         int64        `json:"id"`
	EventID    string       `json:"eventId"`
	Amount     money.Somoni `json:"amount"`
	StudentRef string       `json:"studentRef"`
	Resolved   bool         `json:"resolved"`
	CreatedAt  time.Time    `json:"createdAt"`
}

func unmatchedToDTO(u *Unmatched) UnmatchedDTO {
	return UnmatchedDTO{
		ID: u.ID, EventID: u.EventID, Amount: u.AmountDiram, StudentRef: u.StudentRef,
		Resolved: u.Resolved, CreatedAt: u.CreatedAt,
	}
}

// WebhookResult — итог обработки вебхука.
type WebhookResult struct {
	Matched   bool  `json:"matched"`
	PaymentID int64 `json:"paymentId,omitempty"`
}
