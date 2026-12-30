package acquiring

import (
	"net/url"
	"strings"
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

// ConnectionConfig — настройка подключения: страница оплаты и формат вебхука провайдера.
type ConnectionConfig struct {
	PaymentURL    string            `json:"paymentUrl"`
	WebhookFormat map[string]string `json:"webhookFormat"`
}

// IntentDTO — намерение оплаты в ответах.
type IntentDTO struct {
	ID          int64        `json:"id"`
	ChargeID    int64        `json:"chargeId"`
	Amount      money.Somoni `json:"amount"`
	OrderRef    string       `json:"orderRef"`
	Status      string       `json:"status"`
	RedirectURL string       `json:"redirectUrl"` // страница оплаты провайдера; пусто — провайдер без страницы (разработка)
	PaymentID   *int64       `json:"paymentId"`
	CreatedAt   time.Time    `json:"createdAt"`
	PaidAt      *time.Time   `json:"paidAt"`
	ExpiresAt   *time.Time   `json:"expiresAt"`
}

func intentToDTO(in Intent, paymentURL string) IntentDTO {
	redirect := ""
	if paymentURL != "" {
		q := url.Values{"order": {in.OrderRef}, "amount": {in.Amount.String()}}
		sep := "?"
		if strings.Contains(paymentURL, "?") {
			sep = "&"
		}
		redirect = paymentURL + sep + q.Encode()
	}
	return IntentDTO{ID: in.ID, ChargeID: in.ChargeID, Amount: in.Amount, OrderRef: in.OrderRef, Status: in.Status,
		RedirectURL: redirect, PaymentID: in.PaymentID, CreatedAt: in.CreatedAt, PaidAt: in.PaidAt, ExpiresAt: in.ExpiresAt}
}
