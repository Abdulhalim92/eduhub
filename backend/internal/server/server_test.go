package server

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

// Неизвестный маршрут отдаёт JSON с кодом NOT_FOUND, а не текст gin по умолчанию.
func TestNotFoundReturnsJSON(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.NoRoute(notFound)

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/no-such-route", nil)
	r.ServeHTTP(w, req)

	if w.Code != http.StatusNotFound {
		t.Fatalf("ожидался 404, got %d", w.Code)
	}
	var body struct {
		Code    string `json:"code"`
		Message string `json:"message"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("тело должно быть JSON: %v (%s)", err, w.Body.String())
	}
	if body.Code != "NOT_FOUND" {
		t.Fatalf("ожидался код NOT_FOUND, got %q", body.Code)
	}
}
