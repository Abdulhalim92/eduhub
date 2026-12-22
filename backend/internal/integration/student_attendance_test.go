package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/journal"
)

func TestStudentScheduleAttendance(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	jsvc := newJournal(db)
	svc := newStudent(db)
	ctx := context.Background()

	marks := map[string]string{
		"2026-01-05": journal.AttPresent,
		"2026-01-07": journal.AttLate,
		"2026-01-09": journal.AttAbsent,
	}
	for date, status := range marks {
		l, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: date})
		if err != nil {
			t.Fatal(err)
		}
		entry := journal.AttendanceEntry{StudentID: students[0], Status: status}
		if status == journal.AttLate {
			entry.LateMin = 5
		}
		// Отметка другого ученика не должна попасть в расписание первого.
		other := journal.AttendanceEntry{StudentID: students[1], Status: journal.AttAbsent}
		if _, err := jsvc.SetAttendance(ctx, center, l.ID, []journal.AttendanceEntry{entry, other}); err != nil {
			t.Fatal(err)
		}
	}
	// Занятие открыто, но отметки нет.
	if _, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2026-01-12"}); err != nil {
		t.Fatal(err)
	}

	res, err := svc.ScheduleFor(ctx, students[0], center, "2026-01-01", "2026-01-14")
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]*string{}
	for _, s := range res.Lessons.Slots {
		got[s.Date] = s.Attendance
	}
	for date, want := range marks {
		if got[date] == nil || *got[date] != want {
			t.Fatalf("%s: want %q, got %v", date, want, got[date])
		}
	}
	for _, date := range []string{"2026-01-12", "2026-01-14"} {
		if v, ok := got[date]; !ok || v != nil {
			t.Fatalf("%s: ожидался null (нет отметки), got %v (в слотах: %v)", date, v, ok)
		}
	}

	// Будущее занятие: даже при наличии отметки — null.
	fl, err := jsvc.OpenLesson(ctx, center, gid, journal.OpenLessonRequest{Date: "2099-01-05", AdHoc: true})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := jsvc.SetAttendance(ctx, center, fl.ID, []journal.AttendanceEntry{{StudentID: students[0], Status: journal.AttPresent}}); err != nil {
		t.Fatal(err)
	}
	fut, err := svc.ScheduleFor(ctx, students[0], center, "2099-01-01", "2099-01-31")
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, s := range fut.Lessons.Slots {
		if s.Date == "2099-01-05" {
			found = true
			if s.Attendance != nil {
				t.Fatalf("будущее занятие: ожидался null, got %q", *s.Attendance)
			}
		}
	}
	if !found {
		t.Fatal("будущее занятие не найдено в слотах")
	}
}
