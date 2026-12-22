package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/student"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// TestStudentCharges_MaxPointsAcceptedByPayPoints — maxPoints из выдачи ученика принимается оплатой
// баллами, а maxPoints + coinRate отклоняется (критерий 2.5).
func TestStudentCharges_MaxPointsAcceptedByPayPoints(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 5000, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	list, err := svc.ChargesFor(ctx, students[0], center)
	if err != nil || len(list) != 1 || list[0].MaxPoints == nil {
		t.Fatalf("начисления: %+v / %v", list, err)
	}
	rate, max := list[0].CoinRate, *list[0].MaxPoints
	if rate != 10 || max != 1500 {
		t.Fatalf("ожидались coinRate=10, maxPoints=1500 (50%% от 300 сомони), got %d/%d", rate, max)
	}

	over := student.PayPointsRequest{GroupID: gid, Period: period, Points: max + rate}
	if _, err := svc.PayWithPoints(ctx, actor(), students[0], center, over, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("maxPoints+coinRate должен отклоняться, got %v", err)
	}
	if _, err := svc.PayWithPoints(ctx, actor(), students[0], center, student.PayPointsRequest{GroupID: gid, Period: period, Points: max}, ""); err != nil {
		t.Fatalf("maxPoints должен приниматься: %v", err)
	}
	after, err := svc.ChargesFor(ctx, students[0], center)
	if err != nil || after[0].MaxPoints == nil || *after[0].MaxPoints != 0 {
		t.Fatalf("после оплаты максимум должен стать 0: %+v / %v", after, err)
	}
}

// TestStudentPoints_HistoryHasSpendAndBurn — единая история: начисление (+), оплата баллами (−) и
// сгорание лота (−), порядок по времени DESC; чужие операции не попадают (2.8).
func TestStudentPoints_HistoryHasSpendAndBurn(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	cash := newCashier(db)
	ctx := context.Background()
	sid, other := students[0], students[1]
	period := curPeriod()

	for _, q := range []struct {
		student int64
		ago     string
	}{{sid, "3 hours"}, {other, "30 minutes"}} {
		if err := db.Exec(`INSERT INTO point_grants (center_id, group_id, student_id, amount, reason, at)
			VALUES (?, ?, ?, 30, 'активность', now() - ?::interval)`, center, gid, q.student, q.ago).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := db.Exec(`INSERT INTO point_lots (center_id, student_id, amount, remaining, burned, granted_at, expires_at, source, note, created_at)
		VALUES (?, ?, 40, 0, 40, now() - interval '200 days', now() - interval '1 hour', 'test', '', now())`, center, sid).Error; err != nil {
		t.Fatal(err)
	}
	mkCharge(t, cash, center, sid, gid, period, 300)
	seedLot(t, db, center, sid, 100, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))
	if _, err := svc.PayWithPoints(ctx, actor(), sid, center, student.PayPointsRequest{GroupID: gid, Period: period, Points: 100}, ""); err != nil {
		t.Fatalf("оплата баллами: %v", err)
	}

	pts, err := svc.Points(ctx, sid, center)
	if err != nil || len(pts.Achievements) != 3 {
		t.Fatalf("ожидалось 3 записи: %+v / %v", pts, err)
	}
	want := []struct {
		kind   string
		amount int
	}{{"spend", -100}, {"burn", -40}, {"grant", 30}}
	for i, w := range want {
		if a := pts.Achievements[i]; a.Kind != w.kind || a.Amount != w.amount {
			t.Fatalf("запись %d: got %s/%d, want %s/%d", i, a.Kind, a.Amount, w.kind, w.amount)
		}
	}
}

// TestStudentCharges_MaxPointsIgnoresExpiredLot — остаток для maxPoints считается по неистёкшим лотам, а не
// по кэшу students.coin: истёкший несожжённый лот не учитывается.
func TestStudentCharges_MaxPointsIgnoresExpiredLot(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	cash := newCashier(db)
	ctx := context.Background()
	period := curPeriod()

	mkCharge(t, cash, center, students[0], gid, period, 300)
	seedLot(t, db, center, students[0], 100, time.Now().UTC().Add(-time.Hour))
	seedLot(t, db, center, students[0], 100, time.Date(2030, 1, 1, 0, 0, 0, 0, time.UTC))

	list, err := svc.ChargesFor(ctx, students[0], center)
	if err != nil || len(list) != 1 || list[0].MaxPoints == nil || *list[0].MaxPoints != 100 {
		t.Fatalf("maxPoints должен учитывать только активный лот (100): %+v / %v", list, err)
	}
	if _, err := svc.PayWithPoints(ctx, actor(), students[0], center, student.PayPointsRequest{GroupID: gid, Period: period, Points: 100}, ""); err != nil {
		t.Fatalf("maxPoints должен приниматься: %v", err)
	}
}
