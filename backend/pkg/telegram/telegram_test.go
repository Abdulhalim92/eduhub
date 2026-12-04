package telegram_test

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/pkg/telegram"
)

func TestSendMessage(t *testing.T) {
	var path string
	var got map[string]any
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		path = r.URL.Path
		b, _ := io.ReadAll(r.Body)
		_ = json.Unmarshal(b, &got)
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()

	c := telegram.New("TOKEN123")
	c.BaseURL = srv.URL
	if err := c.SendMessage(context.Background(), 42, "привет"); err != nil {
		t.Fatalf("отправка: %v", err)
	}
	if !strings.Contains(path, "/botTOKEN123/sendMessage") {
		t.Fatalf("неверный путь Bot API: %s", path)
	}
	if int64(got["chat_id"].(float64)) != 42 || got["text"] != "привет" {
		t.Fatalf("неверное тело: %+v", got)
	}
}

func TestSendMessageNon2xx(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusForbidden)
	}))
	defer srv.Close()
	c := telegram.New("T")
	c.BaseURL = srv.URL
	if err := c.SendMessage(context.Background(), 1, "x"); err == nil {
		t.Fatal("ответ 403 должен давать ошибку")
	}
}
