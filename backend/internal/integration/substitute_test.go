package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// addTeacher создаёт ещё одного преподавателя центра и возвращает его id.
func addTeacher(t *testing.T, cab *cabinet.Service, center int64, i int) int64 {
	t.Helper()
	st, err := cab.AddStaff(context.Background(), actor(), center, staffReq(i, cabinet.RoleTeacher))
	if err != nil {
		t.Fatalf("добавление преподавателя: %v", err)
	}
	return st.Staff.ID
}

// TestCTR_SCH_020_Substitute — замена ставит заменяющего на занятие; пишется событие session.substituted.
func TestCTR_SCH_020_Substitute(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, _, _ := journalGroup(t, db)
	svc := newJournal(db)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)

	l, err := svc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	out, err := svc.Substitute(ctx, actor(), center, l.ID, sub)
	if err != nil || out.TeacherID == nil || *out.TeacherID != sub {
		t.Fatalf("замена должна сменить преподавателя на %d: %+v / %v", sub, out, err)
	}
	if auditCount(t, db, "session.substituted") != 1 {
		t.Fatal("должна быть запись аудита session.substituted")
	}
}

// TestCTR_SCH_020_BusySubstitute — замена на занятого преподавателя отклонена.
func TestCTR_SCH_020_BusySubstitute(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, _, _ := journalGroup(t, db)
	svc := newJournal(db)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)

	// Вторая группа того же времени ведётся заменяющим — он занят на эту дату.
	g2, err := cab.GroupCreate(ctx, center, groupInput(sub, "Пн, Ср, Пт", "09:00"))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.OpenLesson(ctx, center, g2.ID, journal.OpenLessonRequest{Date: mondayDate}); err != nil {
		t.Fatal(err)
	}
	l, err := svc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Substitute(ctx, actor(), center, l.ID, sub); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("замена на занятого преподавателя должна давать CONFLICT, got %v", err)
	}
}

// TestCTR_SCH_020_ConductedAndSame — проведённое занятие и тот же преподаватель отклоняются.
func TestCTR_SCH_020_ConductedAndSame(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	jsvc := journalWithCashier(db)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)

	l, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	// Тот же преподаватель (основной) — отказ.
	if _, err := jsvc.Substitute(ctx, actor(), center, l.ID, tid); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("замена на того же преподавателя должна давать VALIDATION")
	}
	// Проведённое занятие — замену нельзя.
	if _, err := jsvc.SetAttendance(ctx, center, l.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}}); err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Conduct(ctx, actor(), center, l.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Substitute(ctx, actor(), center, l.ID, sub); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("замена проведённого занятия должна давать CONFLICT")
	}
}

// TestCTR_SCH_020_SalaryRedirect — после замены ставка за занятие идёт заменяющему, у основного нет.
func TestCTR_SCH_020_SalaryRedirect(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	jsvc := journalWithCashier(db)
	cash := newCashier(db)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)

	// Фикс-схема заменяющему.
	if _, err := cash.UpsertScheme(ctx, actor(), center, cashier.UpsertSchemeRequest{TeacherID: sub, Type: cashier.SchemeFixed, Rate: money.FromSomoni(200)}); err != nil {
		t.Fatal(err)
	}
	l, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Substitute(ctx, actor(), center, l.ID, sub); err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.SetAttendance(ctx, center, l.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}}); err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Conduct(ctx, actor(), center, l.ID); err != nil {
		t.Fatal(err)
	}
	subAcc, err := cash.ListAccruals(ctx, center, sub, "", "")
	if err != nil || len(subAcc) != 1 || subAcc[0].Amount != money.FromSomoni(200) {
		t.Fatalf("ставка должна начислиться заменяющему: %+v / %v", subAcc, err)
	}
	mainAcc, _ := cash.ListAccruals(ctx, center, tid, "", "")
	if len(mainAcc) != 0 {
		t.Fatalf("у основного преподавателя начислений быть не должно, got %d", len(mainAcc))
	}
}
