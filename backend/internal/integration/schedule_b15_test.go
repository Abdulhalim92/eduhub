package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/modules/schedule"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// B15 (CTR-SCH-010, BR-024): аудитории с проверкой конфликтов, каникулы списком дат, перенос занятия
// группы и замена преподавателя на период. Группа journalGroup: Пн, Ср, Пт 09:00–10:30, период 2026-01-01..06-01.

const (
	b15Mon = "2026-01-12" // по расписанию
	b15Tue = "2026-01-13" // вне расписания
	b15Wed = "2026-01-14" // по расписанию
)

type b15Env struct {
	t      *testing.T
	db     *gorm.DB
	cab    *cabinet.Service
	jr     *journal.Service
	svc    *schedule.Service
	center int64
	gid    int64
	tid    int64
	t2     int64 // второй преподаватель
	branch int64 // главный филиал группы
}

func newB15Env(t *testing.T) *b15Env {
	t.Helper()
	db, _ := freshDB(t)
	cab, center, gid, tid, _ := journalGroup(t, db)
	jr := newJournal(db)
	e := &b15Env{t: t, db: db, cab: cab, jr: jr, svc: schedule.NewService(schedule.NewRepository(db), jr, audit.New()), center: center, gid: gid, tid: tid}
	t2, err := cab.AddStaff(context.Background(), actor(), center, staffReq(5, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	e.t2 = t2.Staff.ID
	db.Raw(`SELECT branch_id FROM groups WHERE id = ?`, gid).Scan(&e.branch)
	return e
}

func (e *b15Env) slots(from, to string) map[string]journal.LessonSlot {
	e.t.Helper()
	r, err := e.jr.LessonsRange(context.Background(), e.center, e.gid, from, to)
	if err != nil {
		e.t.Fatal(err)
	}
	out := map[string]journal.LessonSlot{}
	for _, s := range r.Slots {
		out[s.Date] = s
	}
	return out
}

func (e *b15Env) exception(req schedule.ExceptionRequest) (schedule.ExceptionDTO, error) {
	return e.svc.CreateException(context.Background(), actor(), e.center, req)
}

func ptr[T any](v T) *T { return &v }

func TestBR024_RoomConflictRejected(t *testing.T) {
	e := newB15Env(t)
	ctx := context.Background()
	room, err := e.svc.CreateRoom(ctx, actor(), e.center, schedule.RoomRequest{BranchID: e.branch, Name: "Аудитория 1", Capacity: 12})
	if err != nil {
		t.Fatalf("аудитория: %v", err)
	}
	if _, err := e.svc.CreateRoom(ctx, actor(), e.center, schedule.RoomRequest{BranchID: e.branch, Name: "аудитория 1", Capacity: 10}); asAPIError(t, err).Fields["name"] == "" {
		t.Fatalf("дубль названия в филиале — fields.name, получено %v", err)
	}
	in := groupInput(e.tid, "Пн, Ср, Пт", "09:00")
	in.Name, in.RoomID = "Группа с аудиторией", &room.ID
	// Существующая группа преподавателя занимает 09:00 — переносим первую группу в аудиторию.
	if _, err := e.cab.GroupUpdate(ctx, e.center, e.gid, in); err != nil {
		t.Fatalf("группа в аудитории: %v", err)
	}
	other := groupInput(e.t2, "Пн, Ср, Пт", "10:00")
	other.Name, other.RoomID = "Группа Б", &room.ID
	_, err = e.cab.GroupCreate(ctx, e.center, other)
	if msg := asAPIError(t, err).Fields["roomId"]; !strings.Contains(msg, "Группа с аудиторией") {
		t.Fatalf("пересечение по аудитории — fields.roomId с названием группы, получено %v", err)
	}
	// Без пересечения по времени — можно.
	other.StartTime = "10:30"
	if _, err := e.cab.GroupCreate(ctx, e.center, other); err != nil {
		t.Fatalf("аудитория свободна после 10:30: %v", err)
	}
	// Аудитория другого филиала и архивная не принимаются.
	b2 := e.idOf(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'Второй', FALSE) RETURNING id`, e.center)
	far, err := e.svc.CreateRoom(ctx, actor(), e.center, schedule.RoomRequest{BranchID: b2, Name: "Дальняя", Capacity: 8})
	if err != nil {
		t.Fatal(err)
	}
	third := groupInput(e.t2, "Вт, Чт, Сб", "12:00")
	third.Name, third.RoomID = "Группа В", &far.ID
	if _, err := e.cab.GroupCreate(ctx, e.center, third); asAPIError(t, err).Fields["roomId"] == "" {
		t.Fatalf("аудитория другого филиала — fields.roomId, получено %v", err)
	}
	if _, err := e.svc.UpdateRoom(ctx, actor(), e.center, room.ID, schedule.UpdateRoomRequest{Status: ptr("archived")}); err != nil {
		t.Fatal(err)
	}
	third.RoomID = &room.ID
	if _, err := e.cab.GroupCreate(ctx, e.center, third); asAPIError(t, err).Fields["roomId"] == "" {
		t.Fatalf("архивная аудитория — fields.roomId, получено %v", err)
	}
}

func (e *b15Env) idOf(q string, a ...any) int64 {
	e.t.Helper()
	var v int64
	if err := e.db.Raw(q, a...).Scan(&v).Error; err != nil {
		e.t.Fatal(err)
	}
	return v
}

func TestCTRSCH010_HolidaySkipsLessons(t *testing.T) {
	e := newB15Env(t)
	ctx := context.Background()
	h, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindHoliday, Date: b15Mon, DateTo: b15Wed, Reason: "Каникулы"})
	if err != nil {
		t.Fatalf("каникулы: %v", err)
	}
	s := e.slots("2026-01-12", "2026-01-16")
	if _, ok := s[b15Mon]; ok {
		t.Fatal("в каникулы слота быть не должно (понедельник)")
	}
	if _, ok := s[b15Wed]; ok {
		t.Fatal("в каникулы слота быть не должно (среда)")
	}
	if _, ok := s["2026-01-16"]; !ok {
		t.Fatal("пятница после каникул — по расписанию")
	}
	if _, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b15Mon}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("занятие в каникулы — 409, получено %v", err)
	}
	if _, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b15Mon, AdHoc: true}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("внеплановое занятие в каникулы — 409, получено %v", err)
	}
	// Каникулы другого филиала группу не затрагивают; после удаления исключения слот вернулся.
	b2 := e.idOf(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'Второй', FALSE) RETURNING id`, e.center)
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindHoliday, BranchID: &b2, Date: "2026-01-16", Reason: "Праздник филиала"}); err != nil {
		t.Fatal(err)
	}
	if _, ok := e.slots("2026-01-16", "2026-01-16")["2026-01-16"]; !ok {
		t.Fatal("праздник другого филиала не должен убирать занятие")
	}
	if err := e.svc.DeleteException(ctx, actor(), e.center, h.ID); err != nil {
		t.Fatal(err)
	}
	if _, ok := e.slots(b15Mon, b15Mon)[b15Mon]; !ok {
		t.Fatal("после удаления каникул слот должен вернуться")
	}
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindHoliday, Date: "2026-01-20", DateTo: "2026-01-10"}); asAPIError(t, err).Fields["dateTo"] == "" {
		t.Fatalf("конец раньше начала — fields.dateTo, получено %v", err)
	}
}

func TestCTRSCH010_MoveLesson(t *testing.T) {
	e := newB15Env(t)
	ctx := context.Background()
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindMove, GroupID: &e.gid, Date: b15Tue, NewDate: b15Wed, NewStartTime: "15:00"}); asAPIError(t, err).Fields["date"] == "" {
		t.Fatalf("перенос не своего дня — fields.date, получено %v", err)
	}
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindMove, GroupID: &e.gid, Date: b15Mon, NewDate: b15Tue, NewStartTime: "15:00", Reason: "Олимпиада"}); err != nil {
		t.Fatalf("перенос: %v", err)
	}
	s := e.slots(b15Mon, b15Wed)
	if _, ok := s[b15Mon]; ok {
		t.Fatal("перенесённого слота в исходный день быть не должно")
	}
	moved, ok := s[b15Tue]
	if !ok || moved.StartTime != "15:00" || moved.MovedFrom == nil || *moved.MovedFrom != b15Mon {
		t.Fatalf("слот в новый день: %+v", moved)
	}
	if _, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b15Mon}); asAPIError(t, err).Fields["date"] == "" {
		t.Fatalf("занятие в исходный день — fields.date, получено %v", err)
	}
	l, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b15Tue})
	if err != nil || l.StartTime != "15:00" || l.AdHoc {
		t.Fatalf("занятие в новый день без adHoc и с новым временем: %+v, %v", l, err)
	}
	// Конфликт: у преподавателя в среду 09:00 своя группа — перенос другой группы на это время отклонён.
	in := groupInput(e.tid, "Вт, Чт, Сб", "17:00")
	in.Name = "Вторая группа"
	g2, err := e.cab.GroupCreate(ctx, e.center, in)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindMove, GroupID: &g2.ID, Date: "2026-01-15", NewDate: b15Wed, NewStartTime: "09:30"}); !strings.Contains(asAPIError(t, err).Fields["newStartTime"], "Группа А") {
		t.Fatalf("перенос на занятое время преподавателя — fields.newStartTime с группой, получено %v", err)
	}
	// Уже созданное занятие не переносится.
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindMove, GroupID: &e.gid, Date: b15Tue, NewDate: "2026-01-17", NewStartTime: "10:00"}); err == nil {
		t.Fatal("перенос дня, на который уже создано занятие, должен отклоняться")
	}
}

func TestCTRSCH010_SubstitutePeriod(t *testing.T) {
	e := newB15Env(t)
	ctx := context.Background()
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindSubstitute, GroupID: &e.gid, Date: b15Mon, DateTo: b15Wed, SubstituteTeacherID: &e.tid}); asAPIError(t, err).Fields["substituteTeacherId"] == "" {
		t.Fatalf("замена тем же преподавателем — fields.substituteTeacherId, получено %v", err)
	}
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindSubstitute, GroupID: &e.gid, Date: b15Mon, DateTo: b15Wed, SubstituteTeacherID: &e.t2, Reason: "Отпуск"}); err != nil {
		t.Fatalf("замена на период: %v", err)
	}
	// Расписание замены содержит слоты группы в периоде, у основного преподавателя их нет.
	sub, err := e.jr.TeacherSchedule(ctx, e.center, e.t2, b15Mon, "2026-01-16")
	if err != nil {
		t.Fatal(err)
	}
	dates := map[string]bool{}
	for _, it := range sub {
		if it.GroupID == e.gid {
			dates[it.Date] = true
		}
	}
	if !dates[b15Mon] || !dates[b15Wed] || dates["2026-01-16"] {
		t.Fatalf("расписание замены: %v", dates)
	}
	main, err := e.jr.TeacherSchedule(ctx, e.center, e.tid, b15Mon, "2026-01-16")
	if err != nil {
		t.Fatal(err)
	}
	for _, it := range main {
		if it.GroupID == e.gid && (it.Date == b15Mon || it.Date == b15Wed) {
			t.Fatalf("у основного преподавателя слот в период замены: %+v", it)
		}
	}
	// Занятие центра в период — с преподавателем замены; замена начинает урок по слоту сегодня.
	l, err := e.jr.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: b15Mon})
	if err != nil || l.TeacherID == nil || *l.TeacherID != e.t2 {
		t.Fatalf("преподаватель занятия в период замены: %+v, %v", l, err)
	}
	e.jr.SetClock(func() time.Time { return time.Date(2026, 1, 14, 4, 5, 0, 0, time.UTC) }) // 09:05 по Душанбе
	started, err := e.jr.StartSlot(ctx, e.center, e.t2, e.gid, b15Wed)
	if err != nil || started.TeacherID == nil || *started.TeacherID != e.t2 {
		t.Fatalf("замена начинает урок по слоту: %+v, %v", started, err)
	}
	if _, err := e.jr.StartSlot(ctx, e.center, e.tid, e.gid, b15Wed); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("основной преподаватель в период замены — 409, получено %v", err)
	}
	// Конфликт: у замены в это время своя группа.
	in := groupInput(e.t2, "Пн, Ср, Пт", "09:30")
	in.Name = "Группа замены"
	if _, err := e.cab.GroupCreate(ctx, e.center, in); err != nil {
		t.Fatal(err)
	}
	if _, err := e.exception(schedule.ExceptionRequest{Kind: schedule.KindSubstitute, GroupID: &e.gid, Date: "2026-01-16", DateTo: "2026-01-16", SubstituteTeacherID: &e.t2}); !strings.Contains(asAPIError(t, err).Fields["substituteTeacherId"], "Группа замены") {
		t.Fatalf("замена занята — fields.substituteTeacherId с группой, получено %v", err)
	}
}

// HTTP: аудитории и исключения через маршруты центра (права — в матрице ролей).
func TestCTRSCH010_HTTP(t *testing.T) {
	h := newRolesHarness(t)
	code, body := h.callS(h.owner, http.MethodPost, h.base()+"/rooms", `{"branchId":`+itoaTest(h.branchA)+`,"name":"Каб. 5","capacity":10}`)
	if code != http.StatusOK || !strings.Contains(body, `"name":"Каб. 5"`) {
		t.Fatalf("аудитория: %d %s", code, body)
	}
	if code, body := h.callS(h.adminB, http.MethodGet, h.base()+"/rooms", ""); code != http.StatusOK || strings.Contains(body, "Каб. 5") {
		t.Fatalf("администратор другого филиала не видит аудиторию: %d %s", code, body)
	}
	if code, body := h.callS(h.adminB, http.MethodPost, h.base()+"/rooms", `{"branchId":`+itoaTest(h.branchA)+`,"name":"Чужая","capacity":5}`); code == http.StatusOK {
		t.Fatalf("администратор не создаёт аудиторию в чужом филиале: %d %s", code, body)
	}
	code, body = h.callS(h.owner, http.MethodPost, h.base()+"/schedule/exceptions", `{"kind":"holiday","date":"2026-03-08","reason":"8 Марта"}`)
	if code != http.StatusOK || !strings.Contains(body, `"kind":"holiday"`) {
		t.Fatalf("праздник: %d %s", code, body)
	}
	if code, body := h.callS(h.owner, http.MethodGet, h.base()+"/schedule/exceptions?from=2026-03-01&to=2026-03-31", ""); code != http.StatusOK || !strings.Contains(body, "8 Марта") {
		t.Fatalf("список исключений: %d %s", code, body)
	}
}

func itoaTest(n int64) string { return strconv.FormatInt(n, 10) }
