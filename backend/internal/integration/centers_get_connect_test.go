package integration_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strconv"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/server"
	"github.com/line/eduhub-backend/pkg/apierr"
)

func TestGetCenterByID(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	id := makeCenter(t, db, "pro", 0, 0, 3)

	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	engine := server.New(cfg, db)
	tokens := auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	super, _, err := tokens.Issue(auth.User{ID: 1, Login: "root", Role: auth.RoleSuperAdmin, Name: "Root", Active: true})
	if err != nil {
		t.Fatal(err)
	}
	tid := id
	owner, _, err := tokens.Issue(auth.User{ID: 2, Login: "owner", Role: auth.RoleCenterAdmin, Name: "Owner", TenantID: &tid, Active: true})
	if err != nil {
		t.Fatal(err)
	}
	do := func(token, path string) (int, []byte) {
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodGet, path, nil)
		r.Header.Set("Authorization", "Bearer "+token)
		engine.ServeHTTP(w, r)
		return w.Code, w.Body.Bytes()
	}
	errCode := func(body []byte) string {
		var e apierr.Error
		_ = json.Unmarshal(body, &e)
		return e.Code
	}

	code, body := do(super, "/centers/"+strconv.FormatInt(id, 10))
	if code != http.StatusOK {
		t.Fatalf("GET /centers/{id}: want 200, got %d: %s", code, body)
	}
	var got map[string]any
	if err := json.Unmarshal(body, &got); err != nil {
		t.Fatal(err)
	}
	code, body = do(super, "/centers?pageSize=100")
	if code != http.StatusOK {
		t.Fatalf("GET /centers: %d", code)
	}
	var list struct {
		Items []map[string]any `json:"items"`
	}
	if err := json.Unmarshal(body, &list); err != nil {
		t.Fatal(err)
	}
	var want map[string]any
	for _, it := range list.Items {
		if int64(it["id"].(float64)) == id {
			want = it
		}
	}
	if want == nil || !reflect.DeepEqual(got, want) {
		t.Fatalf("DTO должен совпадать с элементом списка:\n got  %v\n want %v", got, want)
	}
	if _, ok := got["riskScore"]; !ok {
		t.Fatalf("в DTO нет riskScore: %v", got)
	}

	if code, body := do(super, "/centers/999999"); code != http.StatusNotFound || errCode(body) != apierr.CodeNotFound {
		t.Fatalf("несуществующий: want 404 NOT_FOUND, got %d %s", code, body)
	}
	if code, body := do(super, "/centers/abc"); code != http.StatusBadRequest || errCode(body) != apierr.CodeValidation {
		t.Fatalf("нечисловой: want 400 VALIDATION, got %d %s", code, body)
	}
	if code, _ := do(owner, "/centers/"+strconv.FormatInt(id, 10)); code != http.StatusForbidden {
		t.Fatalf("center_admin: want 403, got %d", code)
	}
	for _, p := range []string{"/centers/churn", "/centers/expiring", "/centers/name-available?name=Zzz+Test"} {
		if code, body := do(super, p); code != http.StatusOK {
			t.Fatalf("%s: want 200, got %d %s", p, code, body)
		}
	}
}

func TestConnectErrorFields(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	c := centers.NewService(centers.NewRepository(db), audit.New())
	c.SetAdminProvisioner(newAuth(db))
	ctx := context.Background()
	if _, err := c.Connect(ctx, actor(), centers.ConnectInput{Name: "Первый Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 01", AdminLogin: "firstadm"}); err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		name  string
		in    centers.ConnectInput
		field string
	}{
		{"занятое название", centers.ConnectInput{Name: "Первый Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 02", AdminLogin: "secondadm"}, "name"},
		{"некорректный логин", centers.ConnectInput{Name: "Второй Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 03", AdminLogin: "ab"}, "adminLogin"},
		{"занятый логин", centers.ConnectInput{Name: "Третий Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 04", AdminLogin: "firstadm"}, "adminLogin"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := c.Connect(ctx, actor(), tc.in)
			ae := asAPIError(t, err)
			if ae.Code != apierr.CodeValidation || ae.Fields[tc.field] == "" {
				t.Fatalf("want VALIDATION с fields.%s, got %+v", tc.field, ae)
			}
			if _, bad := ae.Fields["login"]; bad {
				t.Fatalf("ключ login не должен возвращаться: %+v", ae.Fields)
			}
		})
	}
}

func TestConnectNormalizesPhone(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	c := centers.NewService(centers.NewRepository(db), audit.New())
	c.SetAdminProvisioner(newAuth(db))
	ctx := context.Background()

	res, err := c.Connect(ctx, actor(), centers.ConnectInput{Name: "Центр Телефон", City: "Д", Owner: "И", Phone: "90 123 45 67", AdminLogin: "phoneadm"})
	if err != nil {
		t.Fatal(err)
	}
	var stored string
	if err := db.Raw("SELECT phone FROM centers WHERE id = ?", res.Center.ID).Scan(&stored).Error; err != nil {
		t.Fatal(err)
	}
	if stored != "+992 90 123 45 67" {
		t.Fatalf("центр должен хранить отображаемый формат, got %q", stored)
	}

	_, err = c.Connect(ctx, actor(), centers.ConnectInput{Name: "Центр Плохой", City: "Д", Owner: "И", Phone: "12345", AdminLogin: "badphone"})
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["phone"] != "Телефон: +992 и 9 цифр" {
		t.Fatalf("want VALIDATION с fields.phone, got %+v", ae)
	}
}
