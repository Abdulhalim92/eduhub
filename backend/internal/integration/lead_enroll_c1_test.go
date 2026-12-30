package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/catalog"
)

// TestEnrollSeparateNamesAndDedup — зачисление с раздельными ФИО ученика и родителя и дедупликацией
// аккаунта родителя по телефону (CTR-CRM-010).
func TestEnrollSeparateNamesAndDedup(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, _ := journalGroup(t, db)
	publishBranch(t, db, center, "Центральный", "Душанбе", "Сино", 38.56, 68.79, "Математика")
	svc := newCatalog(db)
	setCRMModule(t, db, center, true)
	ctx := context.Background()

	const phone = "+992 90 777 00 01"
	const normPhone = "+992907770001"

	// Заявка: отдельные имена ученика и родителя, телефон — родителя.
	l1, err := svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: center, Name: "Алишер ученик", ParentName: "Фарход родитель", Phone: phone})
	if err != nil || l1.ParentName != "Фарход родитель" {
		t.Fatalf("заявка с раздельными ФИО: %+v / %v", l1, err)
	}
	leadToCame(t, svc, center, l1.ID, gid)
	if _, err := svc.Transition(ctx, actor(), center, l1.ID, "enroll", catalog.LeadActionInput{}); err != nil {
		t.Fatalf("зачисление: %v", err)
	}

	// Ученик — с именем ученика; аккаунт родителя — с именем родителя по его телефону.
	var studentName string
	db.Raw("SELECT name FROM students WHERE center_id = ? ORDER BY id DESC LIMIT 1", center).Scan(&studentName)
	if studentName != "Алишер ученик" {
		t.Fatalf("имя ученика должно быть именем ребёнка, got %q", studentName)
	}
	var accCount int64
	var accName string
	db.Raw("SELECT count(*) FROM accounts WHERE phone = ?", normPhone).Scan(&accCount)
	db.Raw("SELECT display_name FROM accounts WHERE phone = ?", normPhone).Scan(&accName)
	if accCount != 1 || accName != "Фарход родитель" {
		t.Fatalf("аккаунт родителя: count=%d name=%q", accCount, accName)
	}

	// Второй ребёнок того же родителя (тот же телефон) — аккаунт родителя переиспользуется.
	l2, err := svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: center, Name: "Нигина ученик", ParentName: "Фарход родитель", Phone: phone})
	if err != nil {
		t.Fatalf("вторая заявка: %v", err)
	}
	leadToCame(t, svc, center, l2.ID, gid)
	if _, err := svc.Transition(ctx, actor(), center, l2.ID, "enroll", catalog.LeadActionInput{}); err != nil {
		t.Fatalf("второе зачисление: %v", err)
	}
	db.Raw("SELECT count(*) FROM accounts WHERE phone = ?", normPhone).Scan(&accCount)
	if accCount != 1 {
		t.Fatalf("аккаунт родителя не должен дублироваться по телефону, got %d", accCount)
	}
	var guardians int64
	db.Raw("SELECT count(*) FROM student_guardians WHERE tenant_id = ?", center).Scan(&guardians)
	if guardians != 2 {
		t.Fatalf("ожидалось 2 связи опеки у одного родителя, got %d", guardians)
	}
}
