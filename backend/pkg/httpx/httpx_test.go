package httpx_test

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

func newContext(method, body string) (*gin.Context, *httptest.ResponseRecorder) {
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(method, "/", strings.NewReader(body))
	c.Request.Header.Set("Content-Type", "application/json")
	return c, w
}

func TestIDParam(t *testing.T) {
	cases := []struct {
		raw    string
		want   int64
		wantOK bool
	}{
		{"42", 42, true},
		{"1", 1, true},
		{"0", 0, false},
		{"-5", 0, false},
		{"abc", 0, false},
		{"", 0, false},
	}
	for _, tc := range cases {
		c, w := newContext(http.MethodGet, "")
		c.Params = gin.Params{{Key: "id", Value: tc.raw}}
		got, ok := httpx.IDParam(c, "id")
		if got != tc.want || ok != tc.wantOK {
			t.Errorf("IDParam(%q) = %d, %v; want %d, %v", tc.raw, got, ok, tc.want, tc.wantOK)
		}
		if !tc.wantOK && w.Code != http.StatusBadRequest {
			t.Errorf("IDParam(%q): статус %d, want 400", tc.raw, w.Code)
		}
	}
}

func TestBindJSON(t *testing.T) {
	var dst struct {
		Name string `json:"name" binding:"required"`
	}
	c, _ := newContext(http.MethodPost, `{"name":"Аудитория"}`)
	if !httpx.BindJSON(c, &dst) || dst.Name != "Аудитория" {
		t.Fatalf("корректное тело: %+v", dst)
	}
	c, w := newContext(http.MethodPost, `{`)
	if httpx.BindJSON(c, &dst) || w.Code != http.StatusBadRequest {
		t.Fatalf("битое тело — false и 400, статус %d", w.Code)
	}
}

func TestReply(t *testing.T) {
	c, w := newContext(http.MethodGet, "")
	httpx.Reply(c, map[string]int{"n": 1}, nil)
	if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), `"n":1`) {
		t.Fatalf("успех: %d %s", w.Code, w.Body.String())
	}
	c, w = newContext(http.MethodGet, "")
	httpx.Reply(c, nil, apierr.NotFound("Нет"))
	if w.Code != http.StatusNotFound {
		t.Fatalf("доменная ошибка — 404, статус %d", w.Code)
	}
	c, w = newContext(http.MethodGet, "")
	httpx.Reply(c, nil, errors.New("db down"))
	if w.Code != http.StatusInternalServerError || strings.Contains(w.Body.String(), "db down") {
		t.Fatalf("внутренняя ошибка — 500 без деталей: %d %s", w.Code, w.Body.String())
	}
}
