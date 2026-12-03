package notify

import "time"

// Request — запрос на отправку уведомления.
type Request struct {
	EventKey  string            // ключ дедупликации события
	AccountID int64             // получатель
	CenterID  *int64            // центр-источник (опционально)
	Channel   string            // имя канала
	Template  string            // ключ шаблона
	Data      map[string]string // подстановки шаблона
}

// NotificationDTO — уведомление для ответа.
type NotificationDTO struct {
	ID        int64      `json:"id"`
	Channel   string     `json:"channel"`
	Template  string     `json:"template"`
	Lang      string     `json:"lang"`
	Body      string     `json:"body"`
	Status    string     `json:"status"`
	EventKey  string     `json:"eventKey"`
	CreatedAt time.Time  `json:"createdAt"`
	SentAt    *time.Time `json:"sentAt,omitempty"`
}

func toDTO(n *Notification) NotificationDTO {
	return NotificationDTO{
		ID: n.ID, Channel: n.Channel, Template: n.TemplateKey, Lang: n.Lang, Body: n.Body,
		Status: n.Status, EventKey: n.EventKey, CreatedAt: n.CreatedAt, SentAt: n.SentAt,
	}
}
