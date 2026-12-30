package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/catalog"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func setCRMModule(t *testing.T, db *gorm.DB, center int64, on bool) {
	t.Helper()
	if err := db.Exec("UPDATE plans SET module_crm = ? WHERE id = (SELECT plan_id FROM centers WHERE id = ?)", on, center).Error; err != nil {
		t.Fatal(err)
	}
}

func countRows(t *testing.T, db *gorm.DB, sql string, args ...any) int64 {
	t.Helper()
	var n int64
	if err := db.Raw(sql, args...).Scan(&n).Error; err != nil {
		t.Fatalf("count: %v", err)
	}
	return n
}

func seedLead(t *testing.T, db *gorm.DB, center int64, name, phone string) int64 {
	t.Helper()
	l := &catalog.Lead{TenantID: center, Name: name, Phone: phone, Source: "catalog", Status: catalog.LeadNew, CreatedAt: time.Now().UTC(), UpdatedAt: time.Now().UTC()}
	if err := db.Create(l).Error; err != nil {
		t.Fatalf("seed lead: %v", err)
	}
	return l.ID
}

// TestCTR_CRM_010_Enroll — зачисление создаёт ученика и родителя; пробный урок — нет; модуль выключен → FORBIDDEN.
func TestCTR_CRM_010_Enroll(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, _ := journalGroup(t, db)
	svc := newCatalog(db)
	ctx := context.Background()
	setCRMModule(t, db, center, true)

	phone := "+992900000001"
	leadID := seedLead(t, db, center, "Ребёнок Тестов", phone)

	// Пробный урок: аккаунтов и учеников не создаёт.
	if _, err := svc.Transition(ctx, actor(), center, leadID, "trial", catalog.LeadActionInput{GroupID: &gid, TrialDate: trialDate()}); err != nil {
		t.Fatalf("trial: %v", err)
	}
	if countRows(t, db, "SELECT count(*) FROM accounts WHERE phone = ?", phone) != 0 {
		t.Fatal("после пробного урока аккаунтов быть не должно")
	}
	if countRows(t, db, "SELECT count(*) FROM students WHERE center_id = ? AND name = ?", center, "Ребёнок Тестов") != 0 {
		t.Fatal("после пробного урока учеников быть не должно")
	}

	// Зачисление: создаёт ученика и родителя (аккаунт + членство parent + guardian).
	if _, err := svc.Transition(ctx, actor(), center, leadID, "came", catalog.LeadActionInput{}); err != nil {
		t.Fatalf("came: %v", err)
	}
	if _, err := svc.Transition(ctx, actor(), center, leadID, "enroll", catalog.LeadActionInput{}); err != nil {
		t.Fatalf("enroll: %v", err)
	}
	if countRows(t, db, "SELECT count(*) FROM students WHERE center_id = ? AND name = ?", center, "Ребёнок Тестов") != 1 {
		t.Fatal("зачисление должно создать ученика")
	}
	if countRows(t, db, "SELECT count(*) FROM accounts WHERE phone = ?", phone) != 1 {
		t.Fatal("зачисление должно создать аккаунт родителя")
	}
	if countRows(t, db, "SELECT count(*) FROM memberships WHERE tenant_id = ? AND role = 'parent'", center) != 1 {
		t.Fatal("зачисление должно создать членство роли parent")
	}
	if countRows(t, db, "SELECT count(*) FROM student_guardians WHERE tenant_id = ?", center) != 1 {
		t.Fatal("зачисление должно создать связь guardian")
	}
}

// TestCTR_CRM_010_EnrollModuleOff — зачисление при выключенном модуле CRM → FORBIDDEN.
func TestCTR_CRM_010_EnrollModuleOff(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	svc := newCatalog(db)
	ctx := context.Background()
	setCRMModule(t, db, center, false)

	leadID := seedLead(t, db, center, "Ребёнок", "+992900000002")
	db.Exec(`UPDATE catalog_leads SET status = 'came' WHERE id = ?`, leadID)
	if _, err := svc.Transition(ctx, actor(), center, leadID, "enroll", catalog.LeadActionInput{}); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("зачисление при выключенном модуле должно давать FORBIDDEN, got %v", err)
	}
}
