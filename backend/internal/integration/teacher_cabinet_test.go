package integration_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/server"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

type teacherEnv struct {
	t      *testing.T
	db     *gorm.DB
	engine http.Handler
	tokens *auth.TokenService
	center int64
	tid    int64 // преподаватель группы
	other  int64 // второй преподаватель центра
	gid    int64
	lesson int64
}

func newTeacherEnv(t *testing.T) *teacherEnv {
	t.Helper()
	db, _ := freshDB(t)
	cab, center, gid, tid, _ := journalGroup(t, db)
	other, err := cab.AddStaff(t.Context(), actor(), center, staffReq(2, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	cash := newCashier(db)
	if _, err := cash.UpsertScheme(t.Context(), actor(), center, cashier.UpsertSchemeRequest{TeacherID: tid, Type: cashier.SchemeFixed, Rate: money.FromSomoni(200)}); err != nil {
		t.Fatal(err)
	}
	l, err := newJournal(db).OpenLesson(t.Context(), center, gid, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{
		JWTSecret: "test-secret", JWTAccessTTL: time.Minute, JWTRefreshTTL: time.Hour,
		BcryptCost: 4, AcquiringKey: make([]byte, 32), WorkerInterval: time.Hour,
	}
	return &teacherEnv{t: t, db: db, engine: server.New(cfg, db),
		tokens: auth.NewTokenService(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL),
		center: center, tid: tid, other: other.Staff.ID, gid: gid, lesson: l.ID}
}

func (e *teacherEnv) token(center int64, staff *int64) string {
	e.t.Helper()
	tok, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: center, Role: auth.RoleTeacher, Name: "Преп", Phone: "+992900000001", StaffID: staff})
	if err != nil {
		e.t.Fatal(err)
	}
	return tok
}

func (e *teacherEnv) call(tok, method, path, body string) (int, string) {
	e.t.Helper()
	w := httptest.NewRecorder()
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+tok)
	req.Header.Set("Content-Type", "application/json")
	e.engine.ServeHTTP(w, req)
	return w.Code, w.Body.String()
}

func (e *teacherEnv) accruals() int64 {
	var n int64
	e.db.Raw("SELECT count(*) FROM salary_accruals WHERE lesson_id IN (SELECT id FROM lessons WHERE center_id = ?)", e.center).Scan(&n)
	return n
}

func lp(id int64) string { return "/me/teacher/lessons/" + strconv.FormatInt(id, 10) }
func gp(id int64) string { return "/me/teacher/groups/" + strconv.FormatInt(id, 10) }

func TestTeacherCabinetOwnership(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	foreign := e.token(e.center, &e.other)

	// чужой центр: преподаватель с тем же staffID, но токен другого центра
	otherCenter := makeCenter(t, e.db, "pro", 0, 0, 0)
	foreignCenter := e.token(otherCenter, &e.tid)

	for _, tc := range []struct {
		name         string
		tok          string
		method, path string
		body         string
		want         int
	}{
		{"своя группа", own, "GET", gp(e.gid), "", 200},
		{"свои группы", own, "GET", "/me/teacher/groups", "", 200},
		{"расписание", own, "GET", "/me/teacher/schedule?from=2026-01-01&to=2026-01-31", "", 200},
		{"занятия группы", own, "GET", gp(e.gid) + "/lessons?from=2026-01-01&to=2026-01-31", "", 200},
		{"своё занятие", own, "GET", lp(e.lesson), "", 200},
		{"чужая группа центра", foreign, "GET", gp(e.gid), "", 404},
		{"занятия чужой группы", foreign, "GET", gp(e.gid) + "/lessons", "", 404},
		{"чужое занятие", foreign, "GET", lp(e.lesson), "", 404},
		{"группа другого центра", foreignCenter, "GET", gp(e.gid), "", 404},
		{"занятие другого центра", foreignCenter, "GET", lp(e.lesson), "", 404},
		{"несуществующая группа", own, "GET", gp(999999), "", 404},
		{"start чужого", foreign, "POST", lp(e.lesson) + "/start", "", 404},
		{"finish чужого", foreign, "POST", lp(e.lesson) + "/finish", "", 404},
		{"attendance чужого", foreign, "PUT", lp(e.lesson) + "/attendance", `{"entries":[]}`, 404},
		{"без StaffID", e.token(e.center, nil), "GET", "/me/teacher/groups", "", 403},
	} {
		if code, body := e.call(tc.tok, tc.method, tc.path, tc.body); code != tc.want {
			t.Errorf("%s: %d (want %d) %s", tc.name, code, tc.want, body)
		}
	}
}

func TestTeacherCabinetSubstituteAccess(t *testing.T) {
	e := newTeacherEnv(t)
	sub := e.token(e.center, &e.other)
	if code, _ := e.call(sub, "GET", lp(e.lesson), ""); code != 404 {
		t.Fatalf("до замены: %d", code)
	}
	e.db.Exec("UPDATE lessons SET teacher_id = ? WHERE id = ?", e.other, e.lesson)
	if code, body := e.call(sub, "GET", lp(e.lesson), ""); code != 200 {
		t.Fatalf("после замены: %d %s", code, body)
	}
	if code, body := e.call(sub, "GET", "/me/teacher/schedule?from=2026-01-01&to=2026-01-31", ""); code != 200 || !strings.Contains(body, `"lessonId":`+strconv.FormatInt(e.lesson, 10)) {
		t.Fatalf("расписание замены: %d %s", code, body)
	}
}

func TestTeacherCabinetStartFinish(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)

	if code, _ := e.call(own, "POST", lp(e.lesson)+"/finish", ""); code != 409 {
		t.Fatalf("finish без start: %d", code)
	}
	code, b1 := e.call(own, "POST", lp(e.lesson)+"/start", "")
	if code != 200 {
		t.Fatalf("start: %d %s", code, b1)
	}
	var s1, s2 journal.LessonDTO
	_ = json.Unmarshal([]byte(b1), &s1)
	if s1.StartedAt == nil {
		t.Fatalf("startedAt не сохранён: %s", b1)
	}
	time.Sleep(20 * time.Millisecond)
	_, b2 := e.call(own, "POST", lp(e.lesson)+"/start", "")
	_ = json.Unmarshal([]byte(b2), &s2)
	if s2.StartedAt == nil || !s2.StartedAt.Equal(*s1.StartedAt) {
		t.Fatalf("повторный start изменил время: %s / %s", b1, b2)
	}

	// отметка посещаемости свого занятия
	var ids []int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id", e.gid).Scan(&ids)
	att := `{"entries":[{"studentId":` + strconv.FormatInt(ids[0], 10) + `,"status":"present"}]}`
	if code, body := e.call(own, "PUT", lp(e.lesson)+"/attendance", att); code != 200 {
		t.Fatalf("attendance: %d %s", code, body)
	}

	for i := 0; i < 2; i++ {
		if code, body := e.call(own, "POST", lp(e.lesson)+"/finish", ""); code != 200 || !strings.Contains(body, `"status":"conducted"`) {
			t.Fatalf("finish #%d: %d %s", i, code, body)
		}
	}
	if n := e.accruals(); n != 1 {
		t.Fatalf("зарплата должна начисляться один раз, начислений: %d", n)
	}
	if code, _ := e.call(own, "POST", lp(e.lesson)+"/start", ""); code != 409 {
		t.Fatalf("start проведённого: %d", code)
	}
}

func TestTeacherCabinetGroupHasNoParentPhonesOrDebts(t *testing.T) {
	e := newTeacherEnv(t)
	code, body := e.call(e.token(e.center, &e.tid), "GET", gp(e.gid), "")
	if code != 200 {
		t.Fatalf("%d %s", code, body)
	}
	for _, bad := range []string{"parent", "phone", "debt", "balance"} {
		if strings.Contains(strings.ToLower(body), bad) {
			t.Fatalf("в составе группы не должно быть %q: %s", bad, body)
		}
	}
	if !strings.Contains(body, `"students"`) {
		t.Fatalf("нет состава: %s", body)
	}
}

func TestTeacherCabinetWriteGate(t *testing.T) {
	e := newTeacherEnv(t)
	setCenterState(t, e.db, e.center, "active", "suspended")
	own := e.token(e.center, &e.tid)
	if code, body := e.call(own, "POST", lp(e.lesson)+"/start", ""); code != 409 {
		t.Fatalf("запись в недоступный центр: %d %s", code, body)
	}
}

func TestLessonStartedAtMigration(t *testing.T) {
	db, _ := freshDB(t)
	var n int
	db.Raw("SELECT count(*) FROM information_schema.columns WHERE table_name = 'lessons' AND column_name = 'started_at'").Scan(&n)
	if n != 1 {
		t.Fatal("lessons.started_at отсутствует после UP")
	}
}
