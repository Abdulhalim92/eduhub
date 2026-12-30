package integration_test

import (
	"net/http"
	"testing"
)

func TestRoles_AcquiringOwnerOnly(t *testing.T) {
	h := newRolesHarness(t)
	for _, tok := range []string{h.adminA, h.cashierA} {
		if code, _ := h.do(tok, http.MethodGet, h.base()+"/acquiring/connections", ""); code != http.StatusForbidden {
			t.Fatalf("эквайринг закрыт для администратора и кассира, got %d", code)
		}
	}
	if code, _ := h.do(h.owner, http.MethodGet, h.base()+"/acquiring/connections", ""); code == http.StatusForbidden {
		t.Fatal("владелец (SMS) управляет эквайрингом")
	}
}

func TestRoles_CoursePurchaseOwnerOnly(t *testing.T) {
	h := newRolesHarness(t)
	if code, _ := h.do(h.adminA, http.MethodPost, h.base()+"/course-requests", `{}`); code != http.StatusForbidden {
		t.Fatalf("покупка курса — только владелец, got %d", code)
	}
	if code, _ := h.do(h.adminA, http.MethodPost, h.base()+"/course-requests/1/pay-online", `{}`); code != http.StatusForbidden {
		t.Fatalf("оплата курса — только владелец, got %d", code)
	}
}

// BR-030: ручное начисление баллов центром закрыто для администратора и кассира (решение 8).
func TestRoles_ManualCoinOwnerOnly(t *testing.T) {
	h := newRolesHarness(t)
	for _, p := range []string{"/students/1/coin", "/groups/1/points"} {
		for _, tok := range []string{h.adminA, h.cashierA} {
			if code, _ := h.do(tok, http.MethodPost, h.base()+p, `{}`); code != http.StatusForbidden {
				t.Fatalf("%s: 403 для admin/cashier, got %d", p, code)
			}
		}
	}
}
