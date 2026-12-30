package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
)

func id(v int64) string { return strconv.FormatInt(v, 10) }

func (h *rolesHarness) post(token, path, body string, hdr map[string]string) (int, []byte) {
	h.t.Helper()
	return h.doHdr(token, http.MethodPost, path, body, hdr)
}

func TestRoles_CashierForbiddenOnSalary(t *testing.T) {
	h := newRolesHarness(t)
	for _, p := range []string{"/salary/schemes", "/salary/payouts", "/salary/entries", "/salary/accruals", "/expenses/recurring", "/reports/profit"} {
		if code, _ := h.do(h.cashierA, http.MethodGet, h.base()+p, ""); code != http.StatusForbidden {
			t.Errorf("кассир %s: 403, got %d", p, code)
		}
	}
}

func TestRoles_AdminForbiddenOnSalary(t *testing.T) {
	h := newRolesHarness(t)
	for _, p := range []string{"/salary/schemes", "/salary/payouts", "/salary/entries", "/salary/accruals", "/reports/profit"} {
		if code, _ := h.do(h.adminA, http.MethodGet, h.base()+p, ""); code != http.StatusForbidden {
			t.Errorf("админ %s: 403 (BR-054), got %d", p, code)
		}
		if code, _ := h.do(h.owner, http.MethodGet, h.base()+p, ""); code == http.StatusForbidden {
			t.Errorf("владелец %s не должен получать 403", p)
		}
	}
}

func TestRoles_CashierCannotRefund(t *testing.T) {
	h := newRolesHarness(t)
	if code, _ := h.do(h.cashierA, http.MethodPost, h.base()+"/payments/1/refund", `{"reason":"ошибка кассира"}`); code != http.StatusForbidden {
		t.Fatalf("кассир не делает возврат: %d", code)
	}
	if code, _ := h.do(h.cashierA, http.MethodPost, h.base()+"/payments/1/reconcile", `{}`); code != http.StatusForbidden {
		t.Fatalf("кассир не делает сверку: %d", code)
	}
}

func TestRoles_CashierCannotCorrectCharge(t *testing.T) {
	h := newRolesHarness(t)
	for _, req := range [][2]string{{http.MethodPost, "/charges"}, {http.MethodPatch, "/charges/1"}, {http.MethodPost, "/charges/generate"}, {http.MethodPost, "/students/1/transfer-debt"}} {
		if code, _ := h.do(h.cashierA, req[0], h.base()+req[1], `{}`); code != http.StatusForbidden {
			t.Errorf("кассир %s %s: 403, got %d", req[0], req[1], code)
		}
	}
}

func TestBR038_CashierPaymentForeignBranchStudent404(t *testing.T) {
	h := newRolesHarness(t)
	ta, tb := h.teacher("Учитель А"), h.teacher("Учитель Бб")
	ga := h.group("Группа А", h.branchA, ta)
	gb := h.group("Группа Б", h.branchB, tb)
	sa := h.student("Ученик А", &ga, nil)
	sb := h.student("Ученик Бб", &gb, nil)
	pay := func(student int64) string {
		return `{"studentId":` + id(student) + `,"method":"cash","amount":50}`
	}
	if code, b := h.post(h.cashierA, h.base()+"/payments", pay(sb), map[string]string{"Idempotency-Key": "k-foreign"}); code != http.StatusNotFound {
		t.Fatalf("платёж за ученика чужого филиала — 404, got %d %s", code, b)
	}
	if code, b := h.post(h.cashierA, h.base()+"/payments", pay(sa), map[string]string{"Idempotency-Key": "k-own"}); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("платёж за своего ученика: %d %s", code, b)
	}
	// Список платежей кассира Б не содержит чек филиала А.
	code, body := h.do(h.cashierB, http.MethodGet, h.base()+"/payments", "")
	if code != http.StatusOK || strings.Contains(string(body), `"studentId":`+id(sa)+`,`) {
		t.Fatalf("кассир Б не видит платежи филиала А: %d %s", code, body)
	}
	// Повтор с тем же Idempotency-Key под гонкой не создаёт второй платёж.
	var wg sync.WaitGroup
	for i := 0; i < 5; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			h.post(h.cashierA, h.base()+"/payments", pay(sa), map[string]string{"Idempotency-Key": "k-race"})
		}()
	}
	wg.Wait()
	var n int
	if err := h.db.Raw(`SELECT count(*) FROM payments WHERE center_id = ? AND student_id = ?`, h.center, sa).Row().Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != 2 { // k-own + k-race
		t.Fatalf("ожидалось 2 платежа (по одному на ключ), got %d", n)
	}
}

func TestBR038_CashierShiftBoundToBranch(t *testing.T) {
	h := newRolesHarness(t)
	code, body := h.post(h.cashierA, h.base()+"/cash/shifts", `{"cashierName":"Касса А"}`, nil)
	if code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("открытие смены: %d %s", code, body)
	}
	var branch *int64
	var opener *int64
	if err := h.db.Raw(`SELECT branch_id, opened_by FROM cash_shifts WHERE center_id = ?`, h.center).Row().Scan(&branch, &opener); err != nil {
		t.Fatal(err)
	}
	if branch == nil || *branch != h.branchA || opener == nil || *opener != h.acc["cashierA"] {
		t.Fatalf("смена привязана к филиалу и кассиру: branch=%v opener=%v", branch, opener)
	}
	// Вторая открытая смена того же кассира — конфликт; кассир другого филиала открывает свою.
	if code, _ := h.post(h.cashierA, h.base()+"/cash/shifts", `{"cashierName":"Касса А"}`, nil); code != http.StatusConflict {
		t.Fatalf("вторая смена кассира — 409, got %d", code)
	}
	if code, b := h.post(h.cashierB, h.base()+"/cash/shifts", `{"cashierName":"Касса Б"}`, nil); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("смена кассира Б: %d %s", code, b)
	}
	var shiftA int64
	if err := h.db.Raw(`SELECT id FROM cash_shifts WHERE branch_id = ?`, h.branchA).Row().Scan(&shiftA); err != nil {
		t.Fatal(err)
	}
	if code, _ := h.do(h.cashierB, http.MethodGet, h.base()+"/cash/shifts/"+id(shiftA), ""); code != http.StatusNotFound {
		t.Fatalf("смена чужого филиала — 404, got %d", code)
	}
}

func TestBR038_AdminExpensesOwnBranchOnly(t *testing.T) {
	h := newRolesHarness(t)
	exp := `{"category":"Аренда","amount":100,"note":"тест"}`
	if code, b := h.post(h.adminA, h.base()+"/expenses", exp, nil); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("расход админа А: %d %s", code, b)
	}
	if code, b := h.post(h.adminB, h.base()+"/expenses", exp, nil); code != http.StatusOK && code != http.StatusCreated {
		t.Fatalf("расход админа Б: %d %s", code, b)
	}
	var idA int64
	if err := h.db.Raw(`SELECT id FROM expenses WHERE branch_id = ?`, h.branchA).Row().Scan(&idA); err != nil {
		t.Fatal(err)
	}
	if idA == 0 {
		t.Fatal("расход должен получить филиал админа")
	}
	_, body := h.do(h.adminB, http.MethodGet, h.base()+"/expenses", "")
	if strings.Contains(string(body), `"id":`+id(idA)+`,`) {
		t.Fatalf("админ Б не видит расходы филиала А: %s", body)
	}
	if code, _ := h.post(h.adminB, h.base()+"/expenses/"+id(idA)+"/reverse", `{"reason":"чужой расход"}`, nil); code != http.StatusNotFound {
		t.Fatalf("сторно чужого расхода — 404, got %d", code)
	}
	_, body = h.do(h.owner, http.MethodGet, h.base()+"/expenses", "")
	if !strings.Contains(string(body), `"id":`+id(idA)+`,`) {
		t.Fatalf("владелец видит все расходы: %s", body)
	}
}

func TestBR038_CashierDebtorsOwnBranch(t *testing.T) {
	h := newRolesHarness(t)
	ta, tb := h.teacher("Учитель А"), h.teacher("Учитель Бб")
	ga := h.group("Группа А", h.branchA, ta)
	gb := h.group("Группа Б", h.branchB, tb)
	sa := h.student("Ученик А", &ga, nil)
	sb := h.student("Ученик Бб", &gb, nil)
	for _, p := range [][2]int64{{sa, ga}, {sb, gb}} {
		if err := h.db.Exec(`INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, discount_somoni, total_somoni, paid_somoni, source)
			VALUES (?, ?, ?, '2026-01-01', 100, 0, 100, 0, 'manual')`, h.center, p[0], p[1]).Error; err != nil {
			t.Fatalf("charge: %v", err)
		}
	}
	code, body := h.do(h.cashierA, http.MethodGet, h.base()+"/reports/debtors", "")
	if code != http.StatusOK {
		t.Fatalf("debtors: %d %s", code, body)
	}
	if !strings.Contains(string(body), `"studentId":`+id(sa)) || strings.Contains(string(body), `"studentId":`+id(sb)) {
		t.Fatalf("кассир А видит только должников филиала А: %s", body)
	}
}
