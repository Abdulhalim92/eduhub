package moderation

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/url"
	"time"
)

// HTTPGeocoder — generic HTTP-геокодер (INT-GEO-010, Q-006). Провайдер Таджикистана не выбран, запрос
// нейтрален: GET url?key=<key>&q=<город, адрес>, ответ ожидается в виде {"lat":..,"lng":..}. Под
// конкретного провайдера меняется разбор ответа здесь. При любой ошибке — детерминированный мок, чтобы
// не ломать публикацию филиала.
type HTTPGeocoder struct {
	url    string
	key    string
	client *http.Client
	mock   mockGeocoder
}

// NewHTTPGeocoder создаёт HTTP-геокодер.
func NewHTTPGeocoder(endpoint, key string) *HTTPGeocoder {
	return &HTTPGeocoder{url: endpoint, key: key, client: &http.Client{Timeout: 5 * time.Second}}
}

// Source сообщает источник координат.
func (g *HTTPGeocoder) Source() string { return "http" }

// Resolve запрашивает координаты у внешнего сервиса; при ошибке возвращает мок-координаты.
func (g *HTTPGeocoder) Resolve(city, address string) Point {
	p, err := g.resolve(city, address)
	if err != nil {
		slog.Warn("geocoder fallback to mock", "error", err)
		return g.mock.Resolve(city, address)
	}
	return p
}

func (g *HTTPGeocoder) resolve(city, address string) (Point, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	q := url.Values{}
	q.Set("key", g.key)
	q.Set("q", city+", "+address)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, g.url+"?"+q.Encode(), nil)
	if err != nil {
		return Point{}, err
	}
	resp, err := g.client.Do(req)
	if err != nil {
		return Point{}, err
	}
	defer func() { _ = resp.Body.Close() }()
	var out Point
	if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
		return Point{}, err
	}
	return out, nil
}
