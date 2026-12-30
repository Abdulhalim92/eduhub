package integration_test

import (
	"net/http"
	"net/url"
	"strconv"
	"testing"
)

func (h *rolesHarness) teacher(name string) int64 {
	h.t.Helper()
	var id int64
	if err := h.db.Raw(`INSERT INTO staff (center_id, name, role, phone, status) VALUES (?, ?, 'teacher', ?, 'active') RETURNING id`,
		h.center, name, "+99290"+strconv.Itoa(len(name))+"1234567").Row().Scan(&id); err != nil {
		h.t.Fatalf("teacher: %v", err)
	}
	return id
}

func (h *rolesHarness) group(name string, branchID int64, teacher int64) int64 {
	h.t.Helper()
	var id int64
	if err := h.db.Raw(`INSERT INTO groups (center_id, name, course, branch_id, teacher_id, status, days, start_time, duration_min, starts_at, ends_at)
		VALUES (?, ?, 'Курс', ?, ?, 'active', '0,2', '10:00', 60, '2026-01-01', '2026-12-31') RETURNING id`,
		h.center, name, branchID, teacher).Row().Scan(&id); err != nil {
		h.t.Fatalf("group: %v", err)
	}
	return id
}

func (h *rolesHarness) student(name string, groupID *int64, branchID *int64) int64 {
	h.t.Helper()
	var id int64
	if err := h.db.Raw(`INSERT INTO students (center_id, name, phone, status, group_id, branch_id) VALUES (?, ?, ?, 'active', ?, ?) RETURNING id`,
		h.center, name, "+99291"+strconv.Itoa(len(name))+"000000", groupID, branchID).Row().Scan(&id); err != nil {
		h.t.Fatalf("student: %v", err)
	}
	return id
}

type idList struct {
	Items []struct {
		ID int64 `json:"id"`
	} `json:"items"`
}

func (l idList) has(id int64) bool {
	for _, it := range l.Items {
		if it.ID == id {
			return true
		}
	}
	return false
}

func TestBR038_AdminSeesOnlyOwnBranch(t *testing.T) {
	h := newRolesHarness(t)
	ta, tb := h.teacher("Учитель А"), h.teacher("Учитель Бб")
	ga := h.group("Группа А", h.branchA, ta)
	gb := h.group("Группа Б", h.branchB, tb)
	sa := h.student("Ученик А", &ga, nil)
	sb := h.student("Ученик Бб", &gb, nil)
	sNone := h.student("Ученик без филиала", nil, nil)

	var groups idList
	code, body := h.do(h.adminA, http.MethodGet, h.base()+"/groups", "")
	if code != http.StatusOK {
		t.Fatalf("groups: %d %s", code, body)
	}
	decodeBody(t, body, &groups)
	if !groups.has(ga) || groups.has(gb) {
		t.Fatalf("админ А должен видеть только группу А: %+v", groups)
	}
	var users idList
	code, body = h.do(h.adminA, http.MethodGet, h.base()+"/users", "")
	if code != http.StatusOK {
		t.Fatalf("users: %d %s", code, body)
	}
	decodeBody(t, body, &users)
	if !users.has(sa) || users.has(sb) || users.has(sNone) {
		t.Fatalf("админ А должен видеть только учеников филиала А: %+v", users)
	}
	if code, _ := h.do(h.adminA, http.MethodGet, h.base()+"/groups/"+strconv.FormatInt(gb, 10), ""); code != http.StatusNotFound {
		t.Fatalf("чужая группа — 404, got %d", code)
	}
	// Владелец видит всё, включая ученика без филиала.
	code, body = h.do(h.owner, http.MethodGet, h.base()+"/groups", "")
	var all idList
	decodeBody(t, body, &all)
	if code != http.StatusOK || !all.has(ga) || !all.has(gb) {
		t.Fatalf("владелец видит все группы: %d %+v", code, all)
	}
	_, body = h.do(h.owner, http.MethodGet, h.base()+"/users", "")
	var allUsers idList
	decodeBody(t, body, &allUsers)
	if !allUsers.has(sNone) {
		t.Fatalf("владелец видит ученика без филиала: %+v", allUsers)
	}
}

func TestBR038_AdminCannotMoveGroupToOtherBranch(t *testing.T) {
	h := newRolesHarness(t)
	ta := h.teacher("Учитель А")
	ga := h.group("Группа А", h.branchA, ta)
	path := h.base() + "/groups/" + strconv.FormatInt(ga, 10)
	req := func(branch string) string {
		return `{"name":"Группа А","course":"Курс","branch":"` + branch + `","teacherId":` + strconv.FormatInt(ta, 10) +
			`,"schedule":"Пн, Ср, Пт","startTime":"10:00","durationMin":60,"capacity":10,"examDay":0,"price":0,"startsAt":"2026-01-01","endsAt":"2026-12-31"}`
	}
	var before int64
	if err := h.db.Raw(`SELECT branch_id FROM groups WHERE id = ?`, ga).Row().Scan(&before); err != nil {
		t.Fatal(err)
	}
	code, body := h.do(h.adminA, http.MethodPatch, path, req("Филиал Б"))
	if code == http.StatusOK {
		t.Fatalf("перенос в чужой филиал должен быть отклонён: %s", body)
	}
	var after int64
	var newBranches int
	if err := h.db.Raw(`SELECT branch_id FROM groups WHERE id = ?`, ga).Row().Scan(&after); err != nil {
		t.Fatal(err)
	}
	if err := h.db.Raw(`SELECT count(*) FROM branches WHERE center_id = ?`, h.center).Row().Scan(&newBranches); err != nil {
		t.Fatal(err)
	}
	if after != before || newBranches != 2 {
		t.Fatalf("филиал группы не должен измениться (%d→%d), филиалов не должно стать больше (%d)", before, after, newBranches)
	}
	// Неизвестное имя филиала — тоже отказ без создания филиала.
	if code, _ := h.do(h.adminA, http.MethodPatch, path, req("Новый филиал")); code == http.StatusOK {
		t.Fatal("создание нового филиала админом недопустимо")
	}
	if err := h.db.Raw(`SELECT count(*) FROM branches WHERE center_id = ?`, h.center).Row().Scan(&newBranches); err != nil {
		t.Fatal(err)
	}
	if newBranches != 2 {
		t.Fatalf("новый филиал не должен появиться: %d", newBranches)
	}
}

func TestRoles_AdminCannotAppointCashier(t *testing.T) {
	h := newRolesHarness(t)
	body := func(role, phone, login string) string {
		return `{"name":"Новый Сотрудник","role":"` + role + `","phone":"` + phone + `","login":"` + login + `"}`
	}
	if code, b := h.do(h.adminA, http.MethodPost, h.base()+"/staff", body("cashier", "+992900111001", "kass001")); code != http.StatusForbidden {
		t.Fatalf("админ не назначает кассира: %d %s", code, b)
	}
	if code, b := h.do(h.adminA, http.MethodPost, h.base()+"/staff", body("admin", "+992900111002", "adm0002")); code != http.StatusForbidden {
		t.Fatalf("админ не назначает администратора: %d %s", code, b)
	}
	if code, b := h.do(h.adminA, http.MethodPost, h.base()+"/staff", body("teacher", "+992900111003", "teach003")); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("админ назначает преподавателя: %d %s", code, b)
	}
	if code, b := h.do(h.owner, http.MethodPost, h.base()+"/staff", body("cashier", "+992900111004", "kass004")); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("владелец назначает кассира: %d %s", code, b)
	}
}

// TestGroupBranchNameFromBranches: название филиала группы читается из branches по branch_id (CTR-ORG-010),
// поэтому переименование филиала сразу видно в списке групп и работает фильтр по новому названию.
func TestGroupBranchNameFromBranches(t *testing.T) {
	h := newRolesHarness(t)
	ga := h.group("Группа А", h.branchA, h.teacher("Учитель А"))
	if err := h.db.Exec(`UPDATE branches SET name = 'Филиал «Шохмансур»' WHERE id = ?`, h.branchA).Error; err != nil {
		t.Fatal(err)
	}
	var list struct {
		Items []struct {
			ID     int64  `json:"id"`
			Branch string `json:"branch"`
		} `json:"items"`
	}
	code, body := h.do(h.owner, http.MethodGet, h.base()+"/groups?branch="+url.QueryEscape("Филиал «Шохмансур»"), "")
	if code != http.StatusOK {
		t.Fatalf("groups: %d %s", code, body)
	}
	decodeBody(t, body, &list)
	if len(list.Items) != 1 || list.Items[0].ID != ga || list.Items[0].Branch != "Филиал «Шохмансур»" {
		t.Fatalf("ожидалась группа %d с новым названием филиала: %+v", ga, list.Items)
	}
}
