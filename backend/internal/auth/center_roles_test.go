package auth

import (
	"testing"

	"github.com/line/eduhub-backend/pkg/apierr"
)

// BR-038: владелец по SMS, администратор и кассир попадают в свой центр; чужой центр закрыт.
func TestRoles_AuthorizeCenterStaffRoles(t *testing.T) {
	for _, role := range []string{RoleOwner, RoleAdmin, RoleCashier} {
		if err := AuthorizeCenter(ctxWith(role, tid(5)), 5); err != nil {
			t.Fatalf("%s своего центра должен проходить: %v", role, err)
		}
		if c := codeOf(t, AuthorizeCenter(ctxWith(role, tid(9)), 5)); c != apierr.CodeForbidden {
			t.Fatalf("%s чужого центра — FORBIDDEN, got %s", role, c)
		}
		if c := codeOf(t, AuthorizeCenter(ctxWith(role, nil), 5)); c != apierr.CodeForbidden {
			t.Fatalf("%s без tenant — FORBIDDEN, got %s", role, c)
		}
	}
	for _, role := range []string{RoleTeacher, RoleStudent, RoleParent} {
		if c := codeOf(t, AuthorizeCenter(ctxWith(role, tid(5)), 5)); c != apierr.CodeForbidden {
			t.Fatalf("%s не имеет кабинета центра, got %s", role, c)
		}
	}
}

func TestRoles_HasCabinet(t *testing.T) {
	for role, want := range map[string]bool{
		RoleCenterAdmin: true, RoleOwner: true, RoleAdmin: true, RoleCashier: true,
		RoleTeacher: false, RoleStudent: false, RoleParent: false, RoleSuperAdmin: false,
	} {
		if got := HasCabinet(role); got != want {
			t.Errorf("HasCabinet(%s)=%v, want %v", role, got, want)
		}
	}
	if RoleLabel(RoleAdmin) != "Администратор" || RoleLabel(RoleOwner) != "Владелец центра" || RoleLabel(RoleCashier) != "Кассир" {
		t.Fatal("подписи ролей")
	}
}
