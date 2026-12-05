package smsgw_test

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/line/eduhub-backend/pkg/smsgw"
)

func TestSendSuccess(t *testing.T) {
	var got map[string]string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		_ = json.Unmarshal(b, &got)
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()

	c := smsgw.New(srv.URL, "user", "pass")
	if err := c.Send(context.Background(), "+992900000000", "код 1234"); err != nil {
		t.Fatalf("отправка: %v", err)
	}
	if got["login"] != "user" || got["password"] != "pass" || got["phone"] != "+992900000000" || got["text"] != "код 1234" {
		t.Fatalf("шлюз получил неверное тело: %+v", got)
	}
}

func TestSendNon2xxIsError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusBadGateway)
	}))
	defer srv.Close()
	if err := smsgw.New(srv.URL, "u", "p").Send(context.Background(), "+992", "x"); err == nil {
		t.Fatal("ответ 502 должен давать ошибку")
	}
}
