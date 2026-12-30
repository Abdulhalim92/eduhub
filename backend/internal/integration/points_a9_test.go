package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/journal"
)

// TestAutoCoinRulesNightly — ночное исполнение автоправил баллов (CTR-CIN-010): ученику со
// средним баллом за тесты месяца не ниже порога начисляется награда один раз за месяц; ниже порога —
// не начисляется; повторный прогон идемпотентен.
func TestAutoCoinRulesNightly(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	now := time.Now().UTC()

	// Активное групповое правило: средний ≥ 80% → 50 баллов.
	mustExec(t, db, &cabinet.CoinRule{CenterID: center, Name: "Отличники", Scope: "group", Threshold: 80, Coin: 50, Active: true})

	// Тест группы и сдачи этого месяца: students[0] 90% (≥80), students[1] 60% (<80).
	test := &journal.Test{CenterID: center, GroupID: &gid, Title: "Тест", Questions: []journal.Question{}, CreatedAt: now}
	mustExec(t, db, test)
	mustExec(t, db, &journal.TestSubmission{TestID: test.ID, StudentID: students[0], Answers: []journal.Answer{}, ScorePct: 90, GradedAt: now})
	mustExec(t, db, &journal.TestSubmission{TestID: test.ID, StudentID: students[1], Answers: []journal.Answer{}, ScorePct: 60, GradedAt: now})

	n, err := cash.RunAutoCoinRules(ctx, actor(), center, now)
	if err != nil || n != 1 {
		t.Fatalf("ожидалось 1 начисление (отличник), got n=%d err=%v", n, err)
	}
	if studentCoin(t, db, students[0]) != 50 {
		t.Fatalf("отличнику должно начислиться 50 баллов, got %d", studentCoin(t, db, students[0]))
	}
	if studentCoin(t, db, students[1]) != 0 {
		t.Fatalf("ученику ниже порога начислять нельзя, got %d", studentCoin(t, db, students[1]))
	}

	// Идемпотентность: повторный ночной прогон в том же месяце не начисляет повторно.
	n2, err := cash.RunAutoCoinRules(ctx, actor(), center, now)
	if err != nil || n2 != 0 {
		t.Fatalf("повторный прогон не должен начислять, got n=%d err=%v", n2, err)
	}
	if studentCoin(t, db, students[0]) != 50 {
		t.Fatalf("баланс отличника не должен удвоиться, got %d", studentCoin(t, db, students[0]))
	}
}
