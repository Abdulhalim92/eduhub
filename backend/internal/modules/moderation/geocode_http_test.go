package moderation

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestHTTPGeocoderResolve(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(`{"lat":38.5,"lng":68.7}`))
	}))
	defer srv.Close()

	g := NewHTTPGeocoder(srv.URL, "key")
	if g.Source() != "http" {
		t.Fatalf("source = %s, ожидался http", g.Source())
	}
	p := g.Resolve("Душанбе", "ул. Рудаки, 10")
	if p.Lat != 38.5 || p.Lng != 68.7 {
		t.Fatalf("координаты из ответа неверны: %+v", p)
	}
}

func TestHTTPGeocoderFallbackToMock(t *testing.T) {
	// Недоступный адрес → ошибка → детерминированный мок (публикация не ломается).
	g := NewHTTPGeocoder("http://127.0.0.1:0/bad", "key")
	p := g.Resolve("Душанбе", "ул. Рудаки, 10")
	want := Geocode("Душанбе", "ул. Рудаки, 10")
	if p != want {
		t.Fatalf("ожидался мок-фолбэк %+v, got %+v", want, p)
	}
}
