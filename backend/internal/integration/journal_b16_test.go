package integration_test

import (
	"context"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// B16 (LRN-TCH-010): «Начать урок» по слоту расписания, для которого центр не создал занятие.
// Часы сервиса — понедельник 2026-01-05, 09:00 в Душанбе (04:00 UTC): слот группы (пн) на сегодня.

func newB16Env(t *testing.T) *br046Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	e := &br046Env{t: t, db: db, svc: newJournal(db), center: center, tid: tid, students: students,
		now: time.Date(2026, 1, 5, 4, 0, 0, 0, time.UTC)}
	e.svc.SetClock(func() time.Time { return e.now })
	e.lesson = gid // здесь — id группы
	return e
}

func TestB16_StartSlotCreatesAndStartsLesson(t *testing.T) {
	e := newB16Env(t)
	l, err := e.svc.StartSlot(context.Background(), e.center, e.tid, e.lesson, mondayDate)
	if err != nil {
		t.Fatalf("начать урок по слоту: %v", err)
	}
	if l.ID == 0 || l.StartedAt == nil || !l.Editable {
		t.Fatalf("занятие создано и начато: id=%d startedAt=%v editable=%v", l.ID, l.StartedAt, l.Editable)
	}
	again, err := e.svc.StartSlot(context.Background(), e.center, e.tid, e.lesson, mondayDate)
	if err != nil {
		t.Fatalf("повтор: %v", err)
	}
	if again.ID != l.ID || !again.StartedAt.Equal(*l.StartedAt) {
		t.Fatalf("повтор не создаёт второе занятие и не меняет время начала: %d/%d", again.ID, l.ID)
	}
}

func TestB16_StartSlotOnlyToday(t *testing.T) {
	e := newB16Env(t)
	_, err := e.svc.StartSlot(context.Background(), e.center, e.tid, e.lesson, "2026-01-12")
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation {
		t.Fatalf("слот не на сегодня: ждали VALIDATION, получили %v", err)
	}
}

func TestB16_StartSlotOnlyOnSchedule(t *testing.T) {
	e := newB16Env(t)
	e.now = time.Date(2026, 1, 6, 4, 0, 0, 0, time.UTC) // вторник: не день группы
	_, err := e.svc.StartSlot(context.Background(), e.center, e.tid, e.lesson, "2026-01-06")
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation {
		t.Fatalf("день не по расписанию: ждали VALIDATION, получили %v", err)
	}
}

func TestB16_StartSlotForeignGroup404(t *testing.T) {
	e := newB16Env(t)
	_, err := e.svc.StartSlot(context.Background(), e.center, e.tid+999, e.lesson, mondayDate)
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужая группа: ждали NOT_FOUND, получили %v", err)
	}
}

func TestB16_StartSlotConcurrentOneLesson(t *testing.T) {
	e := newB16Env(t)
	var wg sync.WaitGroup
	ids := make([]int64, 5)
	errs := make([]error, 5)
	for i := range ids {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			l, err := e.svc.StartSlot(context.Background(), e.center, e.tid, e.lesson, mondayDate)
			ids[i], errs[i] = l.ID, err
		}(i)
	}
	wg.Wait()
	for i, err := range errs {
		if err != nil {
			t.Fatalf("параллельное начало %d: %v", i, err)
		}
		if ids[i] != ids[0] {
			t.Fatalf("создано больше одного занятия: %v", ids)
		}
	}
}

// B16 через HTTP: тело запроса, «только сегодня», чужая группа (реальные часы сервера).
func TestB16_StartSlotHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	path := gp(e.gid) + "/lessons/start"
	if code, body := e.call(own, http.MethodPost, path, `{}`); code != http.StatusBadRequest || !strings.Contains(body, `"date"`) {
		t.Fatalf("без даты: ждали 400 с fields.date, получили %d %s", code, body)
	}
	if code, body := e.call(own, http.MethodPost, path, `{"date":"2000-01-03"}`); code != http.StatusBadRequest || !strings.Contains(body, "только сегодняшнее") {
		t.Fatalf("не сегодня: ждали 400, получили %d %s", code, body)
	}
	other := e.token(e.center, &e.other)
	today := time.Now().In(clock.Dushanbe()).Format("2006-01-02")
	if code, body := e.call(other, http.MethodPost, path, `{"date":"`+today+`"}`); code != http.StatusNotFound {
		t.Fatalf("чужая группа: ждали 404, получили %d %s", code, body)
	}
}
