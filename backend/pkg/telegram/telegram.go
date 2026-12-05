// Package telegram — минимальный клиент Telegram Bot API (INT-NTF-010): отправка сообщения в чат.
// Протокол публичный и стабильный, поэтому реализован конкретно (в отличие от generic SMS-шлюза).
package telegram

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"time"
)

// Client шлёт сообщения через бота.
type Client struct {
	token string
	// BaseURL — базовый адрес Bot API (по умолчанию официальный; переопределяется в тестах).
	BaseURL string
	http    *http.Client
}

// New создаёт клиента Bot API.
func New(token string) *Client {
	return &Client{token: token, BaseURL: "https://api.telegram.org", http: &http.Client{Timeout: 10 * time.Second}}
}

type sendMessage struct {
	ChatID int64  `json:"chat_id"`
	Text   string `json:"text"`
}

// SendMessage отправляет текст в чат chatID.
func (c *Client) SendMessage(ctx context.Context, chatID int64, text string) error {
	body, err := json.Marshal(sendMessage{ChatID: chatID, Text: text})
	if err != nil {
		return fmt.Errorf("telegram: marshal: %w", err)
	}
	url := c.BaseURL + "/bot" + c.token + "/sendMessage"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("telegram: request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return fmt.Errorf("telegram: send: %w", err)
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("telegram: статус API %d", resp.StatusCode)
	}
	return nil
}
