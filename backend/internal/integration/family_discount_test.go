package integration_test

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/identity"
)

// TestBR_037_FamilyDiscount — назначение скидки семье (A9): ученики с общим родителем получают
// правило; ученик без общего родителя не затронут; повтор идемпотентен; начисления семьи со скидкой.
func TestBR_037_FamilyDiscount(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	idsvc, _ := newIdentity(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	period := curPeriod()

	// Общий родитель на двух учеников → семья.
	const parentPhone = "+992 90 555 30 01"
	g0, err := idsvc.AttachGuardian(ctx, actor(), center, students[0], identity.AttachGuardianInput{Phone: parentPhone, Relation: "Мать"})
	if err != nil {
		t.Fatal(err)
	}
	g1, err := idsvc.AttachGuardian(ctx, actor(), center, students[1], identity.AttachGuardianInput{Phone: parentPhone, Relation: "Мать"})
	if err != nil {
		t.Fatal(err)
	}
	if g0.AccountID != g1.AccountID {
		t.Fatalf("общий телефон должен дать один аккаунт родителя: %d vs %d", g0.AccountID, g1.AccountID)
	}

	// Третий ученик без общего родителя — не в семье.
	outsiderRes, err := cab.AddStudent(ctx, actor(), center, cabinet.AddStudentRequest{Name: "Одиночка", Phone: "+992 90 555 30 09", Login: "solo01"})
	if err != nil {
		t.Fatal(err)
	}
	outsider := outsiderRes.Student.ID

	rule, err := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "Семья 10%", Kind: cashier.DiscountPercent, Percent: 10})
	if err != nil {
		t.Fatal(err)
	}

	res, err := svc.AssignFamilyDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "семья от двух учеников"})
	if err != nil {
		t.Fatalf("назначение семье: %v", err)
	}
	if len(res.Family) != 2 || len(res.Assigned) != 2 {
		t.Fatalf("семья должна быть из 2 учеников, оба назначены: %+v", res)
	}

	for _, sid := range []int64{students[0], students[1]} {
		l, _ := svc.ListStudentDiscounts(ctx, center, sid)
		if len(l) != 1 {
			t.Fatalf("у ученика %d должна быть 1 скидка, got %d", sid, len(l))
		}
	}
	lo, _ := svc.ListStudentDiscounts(ctx, center, outsider)
	if len(lo) != 0 {
		t.Fatalf("ученик вне семьи не должен получить скидку, got %d", len(lo))
	}

	// Повтор идемпотентен: никого нового не назначает.
	res2, err := svc.AssignFamilyDiscount(ctx, actor(), center, students[1], cashier.AssignRequest{RuleID: rule.ID, Reason: "повтор"})
	if err != nil || len(res2.Assigned) != 0 || len(res2.Family) != 2 {
		t.Fatalf("повтор не должен назначать заново: %+v / %v", res2, err)
	}

	// Начисления семьи — со скидкой 10%.
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period); err != nil {
		t.Fatal(err)
	}
	for _, sid := range []int64{students[0], students[1]} {
		c, _ := svc.ListCharges(ctx, center, sid, period)
		if len(c) != 1 || c[0].Total != money.FromSomoni(270) {
			t.Fatalf("начисление ученика %d должно быть со скидкой (270): %+v", sid, c)
		}
	}
}
