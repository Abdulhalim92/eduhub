package integration_test

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/student"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// TestSelfPay_StudentPaysMonthWithPoints — ученик сам оплачивает месяц своими баллами (этап 4.4):
// долг виден через ChargesFor, оплата списывает баллы и уменьшает долг.
func TestSelfPay_StudentPaysMonthWithPoints(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	// Долг виден ученику.
	before, err := svc.ChargesFor(ctx, students[0], center)
	if err != nil || len(before) != 1 || before[0].Outstanding != money.FromSomoni(300) {
		t.Fatalf("долг ученика: %+v / %v", before, err)
	}

	// Курс по умолчанию 10 баллов/сомони → 500 баллов = 50 сомони.
	p, err := svc.PayWithPoints(ctx, actor(), students[0], center, student.PayPointsRequest{GroupID: gid, Period: period, Points: 500}, "")
	if err != nil {
		t.Fatalf("оплата баллами учеником: %v", err)
	}
	if p.Final != money.FromSomoni(50) || p.Method != "points" {
		t.Fatalf("запись оплаты неверна: %+v", p)
	}
	if outstandingOf(t, cash, center, students[0], period) != money.FromSomoni(250) {
		t.Fatalf("долг после оплаты должен быть 250, got %v", outstandingOf(t, cash, center, students[0], period))
	}
	if studentCoin(t, db, students[0]) != 0 {
		t.Fatalf("баллы ученика должны списаться до 0, got %d", studentCoin(t, db, students[0]))
	}
}

// TestSelfPay_ParentPaysChild — родитель оплачивает месяц ребёнка его баллами; чужого ребёнка не видит.
func TestSelfPay_ParentPaysChild(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	idsvc, _ := newIdentity(db)
	psvc := newParent(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	g, err := idsvc.AttachGuardian(ctx, actor(), center, students[0], identity.AttachGuardianInput{Phone: "+992 90 555 20 01", Relation: "Мать"})
	if err != nil {
		t.Fatalf("привязка опекуна: %v", err)
	}

	p, err := psvc.PayChildWithPoints(ctx, actor(), g.AccountID, students[0], student.PayPointsRequest{GroupID: gid, Period: period, Points: 500}, "")
	if err != nil {
		t.Fatalf("оплата родителем: %v", err)
	}
	if p.Final != money.FromSomoni(50) {
		t.Fatalf("оплата родителем неверна: %+v", p)
	}
	ch, err := psvc.ChildCharges(ctx, g.AccountID, students[0])
	if err != nil || len(ch) != 1 || ch[0].Outstanding != money.FromSomoni(250) {
		t.Fatalf("долг ребёнка после оплаты: %+v / %v", ch, err)
	}
	// Чужой ребёнок (нет связи опеки) — NOT_FOUND.
	if _, err := psvc.ChildCharges(ctx, g.AccountID, students[1]); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок должен быть недоступен: %v", err)
	}
}

// TestSelfPay_BlockedByReadOnly — в режиме «только чтение» самостоятельная оплата баллами отклонена.
func TestSelfPay_BlockedByReadOnly(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 500, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
	setCenterState(t, db, center, "active", "read_only")

	if _, err := svc.PayWithPoints(ctx, actor(), students[0], center, student.PayPointsRequest{GroupID: gid, Period: period, Points: 500}, ""); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("в режиме «только чтение» оплата баллами должна отклоняться, got %v", err)
	}
}
