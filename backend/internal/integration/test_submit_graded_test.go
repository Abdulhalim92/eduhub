package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/journal"
)

// TestSubmitTestSetsGradedAt: сдача и пересдача теста проставляют graded_at; автоправило периода
// засчитывает такую сдачу.
func TestSubmitTestSetsGradedAt(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	jsvc := newJournal(db)
	cash := newCashier(db)
	ctx := context.Background()

	mustExec(t, db, &cabinet.CoinRule{CenterID: center, Name: "Отличники", Scope: "group", Threshold: 80, Coin: 50, Active: true})
	test := &journal.Test{CenterID: center, GroupID: &gid, Title: "Тест", CreatedAt: time.Now().UTC(), MaxAttempts: 1,
		Questions: []journal.Question{{Text: "2+2", Options: []string{"3", "4"}, Correct: 1}}}
	mustExec(t, db, test)

	gradedAt := func() time.Time {
		var ts time.Time
		if err := db.Raw("SELECT graded_at FROM test_submissions WHERE test_id = ? AND student_id = ?", test.ID, students[0]).Scan(&ts).Error; err != nil {
			t.Fatal(err)
		}
		return ts
	}

	before := time.Now().UTC().Add(-2 * time.Second)
	if _, err := jsvc.SubmitTest(ctx, center, test.ID, journal.SubmitRequest{StudentID: students[0], Answers: journal.SingleAnswers(1)}); err != nil {
		t.Fatal(err)
	}
	first := gradedAt()
	if first.Before(before) || first.After(time.Now().UTC().Add(5*time.Second)) {
		t.Fatalf("graded_at новой сдачи вне окна now: %v", first)
	}

	// BR-048: одна попытка — повторная сдача отклоняется, время проверки не меняется.
	if _, err := jsvc.SubmitTest(ctx, center, test.ID, journal.SubmitRequest{StudentID: students[0], Answers: journal.SingleAnswers(1)}); err == nil {
		t.Fatal("повторная сдача должна быть отклонена")
	}
	if second := gradedAt(); !second.Equal(first) {
		t.Fatalf("graded_at не меняется: %v → %v", first, second)
	}

	n, err := cash.RunAutoCoinRules(ctx, actor(), center, time.Now().UTC())
	if err != nil || n != 1 {
		t.Fatalf("автоправило должно засчитать сдачу текущего периода: n=%d err=%v", n, err)
	}
}
