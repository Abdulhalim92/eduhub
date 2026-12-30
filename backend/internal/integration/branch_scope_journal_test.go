package integration_test

import (
	"net/http"
	"strings"
	"testing"
)

func TestBR038_AdminLessonsOtherBranch404(t *testing.T) {
	h := newRolesHarness(t)
	ta, tb := h.teacher("Учитель А"), h.teacher("Учитель Бб")
	ga := h.group("Группа А", h.branchA, ta)
	gb := h.group("Группа Б", h.branchB, tb)
	var la, lb int64
	for g, dst := range map[int64]*int64{ga: &la, gb: &lb} {
		if err := h.db.Raw(`INSERT INTO lessons (center_id, group_id, date, status) VALUES (?, ?, '2026-03-02', 'planned') RETURNING id`, h.center, g).Row().Scan(dst); err != nil {
			t.Fatal(err)
		}
	}
	if code, b := h.do(h.adminA, http.MethodGet, h.base()+"/lessons/"+id(la), ""); code != http.StatusOK {
		t.Fatalf("занятие своего филиала: %d %s", code, b)
	}
	if code, _ := h.do(h.adminA, http.MethodGet, h.base()+"/lessons/"+id(lb), ""); code != http.StatusNotFound {
		t.Fatalf("занятие чужого филиала — 404, got %d", code)
	}
	if code, _ := h.do(h.adminA, http.MethodPut, h.base()+"/lessons/"+id(lb)+"/attendance", `{"marks":[]}`); code != http.StatusNotFound {
		t.Fatalf("отметки в чужом филиале — 404, got %d", code)
	}
	if code, _ := h.do(h.adminA, http.MethodGet, h.base()+"/groups/"+id(gb)+"/lessons?from=2026-03-01&to=2026-03-31", ""); code != http.StatusNotFound {
		t.Fatalf("занятия чужой группы — 404, got %d", code)
	}
	if code, b := h.do(h.owner, http.MethodGet, h.base()+"/lessons/"+id(lb), ""); code != http.StatusOK {
		t.Fatalf("владелец видит любое занятие: %d %s", code, b)
	}
}

func TestBR038_AdminLeadsOwnBranch(t *testing.T) {
	h := newRolesHarness(t)
	ta, tb := h.teacher("Учитель А"), h.teacher("Учитель Бб")
	ga := h.group("Группа А", h.branchA, ta)
	gb := h.group("Группа Б", h.branchB, tb)
	ins := func(name string, g *int64) int64 {
		var lid int64
		if err := h.db.Raw(`INSERT INTO catalog_leads (tenant_id, group_id, name, phone) VALUES (?, ?, ?, '+992900000999') RETURNING id`, h.center, g, name).Row().Scan(&lid); err != nil {
			t.Fatal(err)
		}
		return lid
	}
	la, lb, lNone := ins("Лид А", &ga), ins("Лид Б", &gb), ins("Лид без филиала", nil)
	code, body := h.do(h.adminA, http.MethodGet, h.base()+"/leads", "")
	if code != http.StatusOK {
		t.Fatalf("leads: %d %s", code, body)
	}
	var arr []struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, body, &arr)
	var l idList
	for _, a := range arr {
		l.Items = append(l.Items, struct {
			ID int64 `json:"id"`
		}{a.ID})
	}
	if !l.has(la) || l.has(lb) || !l.has(lNone) {
		t.Fatalf("админ А: лиды своего филиала и без филиала: %+v", l)
	}
	if code, _ := h.do(h.adminA, http.MethodPost, h.base()+"/leads/"+id(lb)+"/decline", `{"reason":"Тест"}`); code != http.StatusNotFound {
		t.Fatalf("лид чужого филиала — 404, got %d", code)
	}
}

func TestBR038_AdminBranchCardOwnOnly(t *testing.T) {
	h := newRolesHarness(t)
	for _, b := range []int64{h.branchA, h.branchB} {
		if err := h.db.Exec(`INSERT INTO branch_submissions (center_id, branch_id, city, address, gps_lat, gps_lng, geo_lat, geo_lng, status)
			VALUES (?, ?, 'Душанбе', 'ул. Рудаки 1', 38.5, 68.7, 38.5, 68.7, 'returned')`, h.center, b).Error; err != nil {
			t.Fatal(err)
		}
	}
	var subB int64
	if err := h.db.Raw(`SELECT id FROM branch_submissions WHERE branch_id = ?`, h.branchB).Row().Scan(&subB); err != nil {
		t.Fatal(err)
	}
	_, body := h.do(h.adminA, http.MethodGet, h.base()+"/branches", "")
	if !strings.Contains(string(body), "Филиал А") || strings.Contains(string(body), "Филиал Б") {
		t.Fatalf("админ А видит только карточку своего филиала: %s", body)
	}
	put := `{"branch":"Филиал Б","city":"Душанбе","address":"ул. Рудаки 2","lat":38.5,"lng":68.7}`
	if code, _ := h.do(h.adminA, http.MethodPut, h.base()+"/branches/"+id(subB), put); code != http.StatusNotFound {
		t.Fatalf("правка карточки чужого филиала — 404, got %d", code)
	}
	if code, _ := h.do(h.adminA, http.MethodPost, h.base()+"/branches", put); code != http.StatusForbidden {
		t.Fatalf("создание филиала — только владелец, got %d", code)
	}
}
