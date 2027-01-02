package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/modules/schedule"
)

// Расписание преподавателя показывает филиал и аудиторию группы, метку замены и основного преподавателя
// (CTR-SCH-020). Группа journalGroup: Пн, Ср, Пт 09:00–10:30.

const b19Fri = "2026-01-16" // по расписанию, после периода замены

func scheduleByDate(t *testing.T, e *b15Env, staffID int64, from, to string) map[string]journal.TeacherScheduleItem {
	t.Helper()
	items, err := e.jr.TeacherSchedule(context.Background(), e.center, staffID, from, to)
	if err != nil {
		t.Fatal(err)
	}
	out := map[string]journal.TeacherScheduleItem{}
	for _, it := range items {
		if it.GroupID == e.gid {
			out[it.Date] = it
		}
	}
	return out
}

func TestCTRSCH020_TeacherScheduleShowsSubstitute(t *testing.T) {
	e := newB15Env(t)
	ctx := context.Background()
	room, err := e.svc.CreateRoom(ctx, actor(), e.center, schedule.RoomRequest{BranchID: e.branch, Name: "Аудитория 7", Capacity: 12})
	if err != nil {
		t.Fatal(err)
	}
	in := groupInput(e.tid, "Пн, Ср, Пт", "09:00")
	in.RoomID = &room.ID
	if _, err := e.cab.GroupUpdate(ctx, e.center, e.gid, in); err != nil {
		t.Fatalf("аудитория группе: %v", err)
	}
	var branchName, mainName string
	e.db.Raw(`SELECT name FROM branches WHERE id = ?`, e.branch).Scan(&branchName)
	e.db.Raw(`SELECT name FROM staff WHERE id = ?`, e.tid).Scan(&mainName)

	// Замена на период Пн–Ср и замена на отдельное занятие в пятницу.
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindSubstitute, GroupID: &e.gid, Date: b15Mon, DateTo: b15Wed,
		SubstituteTeacherID: &e.t2, Reason: "Больничный"}); err != nil {
		t.Fatal(err)
	}
	fri, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b19Fri})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.jr.Substitute(ctx, actor(), e.center, fri.ID, e.t2); err != nil {
		t.Fatal(err)
	}

	sub := scheduleByDate(t, e, e.t2, b15Mon, b19Fri)
	for _, d := range []string{b15Mon, b15Wed, b19Fri} {
		it, ok := sub[d]
		if !ok {
			t.Fatalf("у заменяющего нет занятия %s: %+v", d, sub)
		}
		if !it.Substitute || it.MainTeacher != mainName || it.Branch != branchName || it.Room != "Аудитория 7" {
			t.Fatalf("занятие замены %s: substitute=%v mainTeacher=%q branch=%q room=%q; ожидались true, %q, %q, «Аудитория 7»",
				d, it.Substitute, it.MainTeacher, it.Branch, it.Room, mainName, branchName)
		}
	}

	// Своя группа основного преподавателя вне замены: филиал и аудитория есть, метки замены нет.
	own := scheduleByDate(t, e, e.tid, "2026-01-19", "2026-01-21")
	if len(own) == 0 {
		t.Fatal("у основного преподавателя нет своих занятий на следующей неделе")
	}
	for d, it := range own {
		if it.Substitute || it.MainTeacher != "" || it.Branch != branchName || it.Room != "Аудитория 7" {
			t.Fatalf("своё занятие %s: substitute=%v mainTeacher=%q branch=%q room=%q", d, it.Substitute, it.MainTeacher, it.Branch, it.Room)
		}
	}
	if main := scheduleByDate(t, e, e.tid, b15Mon, b19Fri); len(main) != 0 {
		t.Fatalf("у основного преподавателя не должно быть замещённых занятий: %+v", main)
	}
}
