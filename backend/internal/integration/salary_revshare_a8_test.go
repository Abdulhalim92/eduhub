package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// TestRevShareSalaryIgnoresDiscount — зарплата «процент от оплат группы» считается от базовой цены урока
// (схема), без учёта индивидуальных скидок ученику (Q-030, CTR-PAY-010): скидка 50% ученику не
// уменьшает revshare-начисление преподавателю.
func TestRevShareSalaryIgnoresDiscount(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	cash := newCashier(db)
	jsvc := journalWithCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)

	// Скидка 50% ученику — не должна влиять на зарплату преподавателя.
	rule, err := cash.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "Скидка 50%", Kind: cashier.DiscountPercent, Percent: 50})
	if err != nil {
		t.Fatalf("правило скидки: %v", err)
	}
	if _, err := cash.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "льгота ученику"}); err != nil {
		t.Fatalf("назначение скидки: %v", err)
	}

	// Revshare 50% от цены урока 100.
	if _, err := cash.UpsertScheme(ctx, actor(), center, cashier.UpsertSchemeRequest{TeacherID: tid, Type: cashier.SchemeRevShare, Percent: 50, LessonPrice: money.FromSomoni(100)}); err != nil {
		t.Fatalf("схема revshare: %v", err)
	}

	// Проводим занятие с обоими присутствующими (понедельник из расписания группы).
	l, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2026-01-05"})
	if err != nil {
		t.Fatalf("открытие занятия: %v", err)
	}
	entries := []journal.AttendanceEntry{
		{StudentID: students[0], Status: journal.AttPresent},
		{StudentID: students[1], Status: journal.AttPresent},
	}
	if _, err := jsvc.SetAttendance(ctx, center, l.ID, entries); err != nil {
		t.Fatalf("посещаемость: %v", err)
	}
	if _, err := jsvc.Conduct(ctx, actor(), center, l.ID); err != nil {
		t.Fatalf("проведение: %v", err)
	}

	// Зарплата = 100 сомони (цена 100 × 50% × 2 присутствовавших); скидка 50% ученику не учтена (Q-030).
	accruals, err := cash.ListAccruals(ctx, center, tid, "", "")
	if err != nil {
		t.Fatal(err)
	}
	if len(accruals) != 1 || accruals[0].Amount != money.FromSomoni(100) {
		t.Fatalf("revshare от базового прайса должен быть 100 сомони без учёта скидки, got %+v", accruals)
	}
}
