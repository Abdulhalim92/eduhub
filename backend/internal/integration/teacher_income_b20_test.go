package integration_test

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// Доход преподавателя: свои схемы, группа и замена у начисления, прогноз месяца (CTR-PAY-010, BR-064).

func TestCTRPAY010_TeacherSchemesReadOnly(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, _ := journalGroup(t, db)
	cash := newCashier(db)
	ctx := context.Background()
	other := addTeacher(t, cab, center, 9)
	for _, req := range []cashier.UpsertSchemeRequest{
		{TeacherID: tid, Type: cashier.SchemeFixed, Rate: money.FromSomoni(60)},
		{TeacherID: tid, GroupID: &gid, Type: cashier.SchemePerHead, Rate: money.FromSomoni(15)},
		{TeacherID: other, Type: cashier.SchemeRevShare, Percent: 40, LessonPrice: money.FromSomoni(50)},
	} {
		if _, err := cash.UpsertScheme(ctx, actor(), center, req); err != nil {
			t.Fatal(err)
		}
	}
	items, err := cash.TeacherSchemes(ctx, center, tid)
	if err != nil {
		t.Fatal(err)
	}
	if len(items) != 2 {
		t.Fatalf("ожидались 2 свои схемы, получено %+v", items)
	}
	if items[0].GroupID != nil || items[0].Type != cashier.SchemeFixed || items[0].Rate != money.FromSomoni(60) {
		t.Fatalf("первой — схема по умолчанию: %+v", items[0])
	}
	if items[1].GroupID == nil || *items[1].GroupID != gid || items[1].GroupName == "" || items[1].Rate != money.FromSomoni(15) {
		t.Fatalf("схема группы с названием: %+v", items[1])
	}
}

func TestCTRPAY010_AccrualGroupAndSubstitution(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	jsvc := journalWithCashier(db)
	cash := newCashier(db)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)
	for _, id := range []int64{tid, sub} {
		if _, err := cash.UpsertScheme(ctx, actor(), center, cashier.UpsertSchemeRequest{TeacherID: id, Type: cashier.SchemeFixed, Rate: money.FromSomoni(100)}); err != nil {
			t.Fatal(err)
		}
	}
	own, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	conductAs(t, db, jsvc, center, own.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}})
	subbed, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2026-01-07"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Substitute(ctx, actor(), center, subbed.ID, sub); err != nil {
		t.Fatal(err)
	}
	conductAs(t, db, jsvc, center, subbed.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}})

	var groupName string
	db.Raw(`SELECT name FROM groups WHERE id = ?`, gid).Scan(&groupName)
	mine, err := cash.TeacherSalary(ctx, center, tid, "")
	if err != nil || len(mine.Accruals) != 1 {
		t.Fatalf("начисление основного: %+v / %v", mine.Accruals, err)
	}
	a := mine.Accruals[0]
	if a.GroupID != gid || a.GroupName != groupName || a.LessonDate != mondayDate || a.Substitution || a.Course == "" {
		t.Fatalf("начисление своей группы: %+v", a)
	}
	theirs, err := cash.TeacherSalary(ctx, center, sub, "")
	if err != nil || len(theirs.Accruals) != 1 || !theirs.Accruals[0].Substitution || theirs.Accruals[0].LessonDate != "2026-01-07" {
		t.Fatalf("начисление заменяющего отмечено как замена: %+v / %v", theirs.Accruals, err)
	}
	center1, err := cash.ListAccruals(ctx, center, sub, "", "")
	if err != nil || len(center1) != 1 || !center1[0].Substitution || center1[0].GroupID != gid {
		t.Fatalf("ведомость центра — те же поля: %+v / %v", center1, err)
	}
}

func TestBR064_MonthForecast(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, _ := journalGroup(t, db)
	jsvc := journalWithCashier(db)
	cash := newCashier(db)
	cash.SetSchedule(jsvc)
	ctx := context.Background()
	sub := addTeacher(t, cab, center, 9)
	// В группе 11 учеников, один заблокирован: активных 10, ожидаемая явка 85% → 8,5 → 9.
	for i := 3; i <= 11; i++ {
		sid := addStudent(t, cab, center, 10+i)
		if _, err := cab.AddStudentToGroup(ctx, center, gid, sid); err != nil {
			t.Fatal(err)
		}
		if i == 11 {
			db.Exec(`UPDATE students SET status = 'blocked' WHERE id = ?`, sid)
		}
	}
	// Схема только у группы А; у группы Б схемы нет.
	if _, err := cash.UpsertScheme(ctx, actor(), center, cashier.UpsertSchemeRequest{TeacherID: tid, GroupID: &gid, Type: cashier.SchemePerHead, Rate: money.FromSomoni(15)}); err != nil {
		t.Fatal(err)
	}
	gB := groupInput(tid, "Вт, Чт, Сб", "09:00")
	gB.Name = "Группа Б"
	if _, err := cab.GroupCreate(ctx, center, gB); err != nil {
		t.Fatalf("группа Б: %+v", asAPIError(t, err).Fields)
	}
	// Начислено в январе 300 сомони за занятие 23-го.
	done, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2026-01-23"})
	if err != nil {
		t.Fatal(err)
	}
	db.Exec(`UPDATE lessons SET status = 'conducted', conducted_at = '2026-01-23T05:30:00Z' WHERE id = ?`, done.ID)
	db.Exec(`INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, scheme_type, detail, at, amount_somoni)
		VALUES (?, ?, ?, 'perhead', '', '2026-01-23T05:30:00Z', 300)`, center, tid, done.ID)
	// Занятие 30-го передано заменяющему — в прогноз основного не входит.
	moved, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2026-01-30"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.Substitute(ctx, actor(), center, moved.ID, sub); err != nil {
		t.Fatal(err)
	}

	// Сегодня понедельник 26.01.2026, 08:00 по Душанбе: впереди у А — 26 и 28 (30-е у замены), у Б — 27, 29 и 31.
	cash.SetClock(func() time.Time { return time.Date(2026, 1, 26, 3, 0, 0, 0, time.UTC) })
	f, err := cash.TeacherForecast(ctx, center, tid)
	if err != nil {
		t.Fatal(err)
	}
	want := cashier.ForecastDTO{
		Period: "2026-01", Accrued: money.FromSomoni(300), ConductedLessons: 1,
		PlannedLessons: 2, Planned: money.FromSomoni(2 * 15 * 9), UnpricedLessons: 3, AttendancePct: 85,
		Total: money.FromSomoni(300 + 2*15*9),
	}
	if f != want {
		t.Fatalf("прогноз:\n got %+v\nwant %+v", f, want)
	}
}

// HTTP: свои схемы и прогноз доступны преподавателю через /me/teacher/salary/* (CTR-PAY-010, BR-064).
func TestCTRPAY010_TeacherIncomeHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	cash := newCashier(e.db)
	ctx := t.Context()
	for _, req := range []cashier.UpsertSchemeRequest{
		{TeacherID: e.tid, Type: cashier.SchemeFixed, Rate: money.FromSomoni(60)},
		{TeacherID: e.other, Type: cashier.SchemeFixed, Rate: money.FromSomoni(99)},
	} {
		if _, err := cash.UpsertScheme(ctx, actor(), e.center, req); err != nil {
			t.Fatal(err)
		}
	}
	own := e.token(e.center, &e.tid)
	code, body := e.call(own, "GET", "/me/teacher/salary/schemes", "")
	if code != 200 || !strings.Contains(body, `"rate":60`) || strings.Contains(body, `"rate":99`) {
		t.Fatalf("схемы: %d %s", code, body)
	}
	code, body = e.call(own, "GET", "/me/teacher/salary/forecast", "")
	if code != 200 || !strings.Contains(body, `"attendancePct":85`) || !strings.Contains(body, `"total"`) {
		t.Fatalf("прогноз: %d %s", code, body)
	}
}
