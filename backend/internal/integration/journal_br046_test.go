package integration_test

import (
	"context"
	"strconv"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// br046Env — занятие в группе с управляемыми часами сервиса журнала.
type br046Env struct {
	t        *testing.T
	db       *gorm.DB
	svc      *journal.Service
	center   int64
	tid      int64
	lesson   int64
	students []int64
	now      time.Time
}

func newBR046Env(t *testing.T) *br046Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	e := &br046Env{t: t, db: db, svc: newJournal(db), center: center, tid: tid, students: students,
		now: time.Date(2026, 1, 5, 14, 0, 0, 0, time.UTC)}
	e.svc.SetClock(func() time.Time { return e.now })
	l, err := e.svc.OpenLesson(context.Background(), center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	e.lesson = l.ID
	return e
}

func (e *br046Env) start() {
	e.t.Helper()
	if _, err := e.svc.StartLesson(context.Background(), e.center, e.tid, e.lesson); err != nil {
		e.t.Fatalf("начать урок: %v", err)
	}
}

func (e *br046Env) finish() {
	e.t.Helper()
	if _, err := e.svc.FinishLesson(context.Background(), actor(), e.center, e.tid, e.lesson); err != nil {
		e.t.Fatalf("закончить урок: %v", err)
	}
}

func (e *br046Env) mark() error {
	_, err := e.svc.TeacherSetAttendance(context.Background(), e.center, e.tid, e.lesson,
		[]journal.AttendanceEntry{{StudentID: e.students[0], Status: journal.AttPresent}})
	return err
}

func (e *br046Env) wantConflict(err error, msg string) {
	e.t.Helper()
	if err == nil {
		e.t.Fatal("ожидался CONFLICT, got nil")
	}
	ae := asAPIError(e.t, err)
	if ae.Code != apierr.CodeConflict || ae.Message != msg {
		e.t.Fatalf("ожидался CONFLICT %q, got %s %q", msg, ae.Code, ae.Message)
	}
}

func TestBR046_AttendanceRejectedBeforeStart(t *testing.T) {
	e := newBR046Env(t)
	e.wantConflict(e.mark(), "Сначала начните урок")
}

func TestBR046_AttendanceAcceptedWhileRunning(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	e.now = e.now.Add(3 * time.Hour) // начатое, но не завершённое занятие принимает отметки без ограничения по времени
	if err := e.mark(); err != nil {
		t.Fatalf("отметки на идущем занятии: %v", err)
	}
}

func TestBR046_AttendanceAcceptedWithinHourAfterFinish(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	e.now = e.now.Add(time.Hour)
	e.finish()
	e.now = e.now.Add(59 * time.Minute)
	if err := e.mark(); err != nil {
		t.Fatalf("правка в течение часа после завершения: %v", err)
	}
}

func TestBR046_AttendanceRejectedAfterWindow(t *testing.T) {
	for _, after := range []time.Duration{time.Hour, 65 * time.Minute} {
		e := newBR046Env(t)
		e.start()
		e.finish()
		e.now = e.now.Add(after)
		e.wantConflict(e.mark(), "Журнал занятия закрыт")
	}
}

func TestBR046_EditableFlags(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	get := func() journal.LessonDTO {
		d, err := e.svc.TeacherLesson(ctx, e.center, e.tid, e.lesson)
		if err != nil {
			t.Fatal(err)
		}
		return d.Lesson
	}
	if l := get(); l.Editable || l.EditableUntil != nil {
		t.Fatalf("не начато: %+v", l)
	}
	e.start()
	if l := get(); !l.Editable || l.EditableUntil != nil {
		t.Fatalf("идёт: %+v", l)
	}
	e.now = e.now.Add(time.Hour)
	e.finish()
	until := e.now.Add(time.Hour)
	if l := get(); !l.Editable || l.EditableUntil == nil || !l.EditableUntil.Equal(until) {
		t.Fatalf("завершено: %+v", l)
	}
	e.now = until
	if l := get(); l.Editable || l.EditableUntil == nil || !l.EditableUntil.Equal(until) {
		t.Fatalf("окно закрыто: %+v", l)
	}
	center, err := e.svc.GetLesson(ctx, e.center, e.lesson)
	if err != nil || center.Lesson.Editable {
		t.Fatalf("ответ центра должен нести те же флаги: %+v / %v", center.Lesson, err)
	}
}

func TestBR046_CenterRoutesRemoved(t *testing.T) {
	e := newTeacherEnv(t)
	tok, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleCenterAdmin, Name: "Админ", Phone: "+992900000009"})
	if err != nil {
		t.Fatal(err)
	}
	base := "/centers/" + strconv.FormatInt(e.center, 10) + "/lessons/" + strconv.FormatInt(e.lesson, 10)
	if code, body := e.call(tok, "PATCH", base, ""); code != 404 {
		t.Fatalf("PATCH: %d %s", code, body)
	}
	if code, body := e.call(tok, "PUT", base+"/attendance", `{"entries":[]}`); code != 404 {
		t.Fatalf("PUT attendance: %d %s", code, body)
	}
	if code, body := e.call(tok, "GET", base, ""); code != 200 {
		t.Fatalf("GET журнала центра должен остаться: %d %s", code, body)
	}
}
