// Package smsgw — generic HTTP-клиент SMS-шлюза (Q-032). Провайдер Таджикистана не выбран, поэтому
// запрос максимально нейтрален: POST JSON {login, password, phone, text}, успех — любой 2xx. Под
// реального провайдера меняется только тело/парсинг ответа в этом файле.
package smsgw

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"time"
)

// Client шлёт SMS через настроенный шлюз.
type Client struct {
	url      string
	login    string
	password string
	http     *http.Client
}

// New создаёт клиента SMS-шлюза.
func New(url, login, password string) *Client {
	return &Client{url: url, login: login, password: password, http: &http.Client{Timeout: 10 * time.Second}}
}

type payload struct {
	Login    string `json:"login"`
	Password string `json:"password"`
	Phone    string `json:"phone"`
	Text     string `json:"text"`
}

// Send отправляет текст на номер. Логин/пароль берутся из конфига (не из аргументов, не логируются).
func (c *Client) Send(ctx context.Context, phone, text string) error {
	body, err := json.Marshal(payload{Login: c.login, Password: c.password, Phone: phone, Text: text})
	if err != nil {
		return fmt.Errorf("smsgw: marshal: %w", err)
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.url, bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("smsgw: request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return fmt.Errorf("smsgw: send: %w", err)
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("smsgw: статус шлюза %d", resp.StatusCode)
	}
	return nil
}
