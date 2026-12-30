package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/feedback"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// B10 (LRN-PRN-040, BR-051): оценка проведённого занятия, курса группы и центра — один раз на объект от
// каждого родителя и ученика; оценка 1–3 — тревога директору.

type b10Env struct {
	t       *testing.T
	db      *gorm.DB
	svc     *feedback.Service
	alerts  *fakeAlerts
	center  int64
	gid     int64
	tid     int64
	student int64
	other   int64
	parent  int64
	self    int64 // аккаунт ученика со своим входом
	lesson  int64
}

// fakeAlerts — перехват уведомлений; потокобезопасен (параллельная отправка в тестах чата).
type fakeAlerts struct {
	mu   sync.Mutex
	sent []notify.Request
}

func (f *fakeAlerts) Notify(_ context.Context, r notify.Request) (notify.NotificationDTO, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.sent = append(f.sent, r)
	return notify.NotificationDTO{}, nil
}

func newB10Env(t *testing.T) *b10Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	e := &b10Env{t: t, db: db, alerts: &fakeAlerts{}, center: center, gid: gid, tid: tid, student: students[0], other: students[1]}
	e.svc = feedback.NewService(feedback.NewRepository(db), identity.NewRepository(db), e.alerts)
	e.parent = e.account("+99295")
	e.self = e.account("+99296")
	owner := e.account("+99297")
	mustExecSQL(t, db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, center, e.student, e.parent)
	mustExecSQL(t, db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'owner', 'active')`, owner, center)
	e.lesson = e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, started_at, conducted_at)
		VALUES (?, ?, ?, '2026-01-05', '09:00', 60, 'conducted', now(), now()) RETURNING id`, center, gid, tid)
	return e
}

func mustExecSQL(t *testing.T, db *gorm.DB, q string, a ...any) {
	t.Helper()
	if err := db.Exec(q, a...).Error; err != nil {
		t.Fatalf("%s: %v", q, err)
	}
}

func (e *b10Env) id(q string, a ...any) int64 {
	e.t.Helper()
	var v int64
	if err := e.db.Raw(q, a...).Scan(&v).Error; err != nil {
		e.t.Fatalf("%s: %v", q, err)
	}
	return v
}

func (e *b10Env) account(prefix string) int64 {
	return e.id(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, prefix+time.Now().Format("150405.000000")[7:])
}

func (e *b10Env) parentRate(kind string, obj int64, stars int) error {
	_, err := e.svc.Rate(context.Background(), auth.RoleParent, e.parent, 0, e.student,
		feedback.RateRequest{ObjectKind: kind, ObjectID: obj, Stars: stars, Comment: "Комментарий"})
	return err
}

func TestBR051_OncePerObject(t *testing.T) {
	e := newB10Env(t)
	if err := e.parentRate(feedback.ObjectLesson, e.lesson, 5); err != nil {
		t.Fatalf("оценка занятия: %v", err)
	}
	err := e.parentRate(feedback.ObjectLesson, e.lesson, 4)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("повторная оценка: ждали CONFLICT, got %v", err)
	}
	// Ученик со своим входом оценивает тот же объект отдельно (BR-051).
	_, err = e.svc.Rate(context.Background(), auth.RoleStudent, e.self, e.center, e.student,
		feedback.RateRequest{ObjectKind: feedback.ObjectLesson, ObjectID: e.lesson, Stars: 4})
	if err != nil {
		t.Fatalf("оценка ученика: %v", err)
	}
	if err := e.parentRate(feedback.ObjectCenter, e.center, 5); err != nil {
		t.Fatalf("оценка центра: %v", err)
	}
}

func TestBR051_ObjectRules(t *testing.T) {
	e := newB10Env(t)
	planned := e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status) VALUES (?, ?, ?, '2026-01-07', '09:00', 60, 'planned') RETURNING id`, e.center, e.gid, e.tid)
	if ae := asAPIError(t, e.parentRate(feedback.ObjectLesson, planned, 5)); ae.Code != apierr.CodeConflict {
		t.Fatalf("непроведённое занятие: %v", ae)
	}
	if ae := asAPIError(t, e.parentRate(feedback.ObjectCourse, 999999, 5)); ae.Code != apierr.CodeNotFound {
		t.Fatalf("курс не группы ребёнка: %v", ae)
	}
	if ae := asAPIError(t, e.parentRate(feedback.ObjectCenter, e.center+999, 5)); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой центр: %v", ae)
	}
	if ae := asAPIError(t, e.parentRate(feedback.ObjectLesson, e.lesson, 6)); ae.Code != apierr.CodeValidation || ae.Fields["stars"] == "" {
		t.Fatalf("звёзды вне 1..5: %v", ae)
	}
	_, err := e.svc.Rate(context.Background(), auth.RoleParent, e.parent, 0, e.other,
		feedback.RateRequest{ObjectKind: feedback.ObjectLesson, ObjectID: e.lesson, Stars: 5})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: %v", err)
	}
}

func TestBR051_LowScoreAlertsDirector(t *testing.T) {
	e := newB10Env(t)
	if err := e.parentRate(feedback.ObjectLesson, e.lesson, 4); err != nil {
		t.Fatal(err)
	}
	if len(e.alerts.sent) != 0 {
		t.Fatalf("оценка 4 — без тревоги: %d", len(e.alerts.sent))
	}
	if err := e.parentRate(feedback.ObjectCenter, e.center, 2); err != nil {
		t.Fatal(err)
	}
	if len(e.alerts.sent) != 1 || e.alerts.sent[0].Template != "rating.low" {
		t.Fatalf("оценка 2 — тревога директору: %+v", e.alerts.sent)
	}
}

func TestBR051_ViewsWithoutNamesForTeacher(t *testing.T) {
	e := newB10Env(t)
	ctx := context.Background()
	if err := e.parentRate(feedback.ObjectLesson, e.lesson, 2); err != nil {
		t.Fatal(err)
	}
	center, err := e.svc.CenterRatings(ctx, e.center, feedback.RatingsQuery{LowOnly: true}, httpx.Page{Page: 1, PageSize: 10})
	if err != nil || center.Total != 1 || center.Items[0].StudentName == "" || center.Items[0].ObjectTitle == "" {
		t.Fatalf("оценки центра с авторами: %+v %v", center, err)
	}
	teacher, err := e.svc.TeacherSummary(ctx, e.center, e.tid)
	if err != nil || teacher.Lessons.Count != 1 || teacher.Lessons.Avg == nil || *teacher.Lessons.Avg != 2 {
		t.Fatalf("преподаватель — средние без имён: %+v %v", teacher, err)
	}
	mine, err := e.svc.MyRatings(ctx, auth.RoleParent, e.parent, 0, e.student)
	if err != nil || len(mine) != 1 || mine[0].ObjectKind != feedback.ObjectLesson {
		t.Fatalf("мои оценки (что уже оценено): %+v %v", mine, err)
	}
}

// BR-051 через HTTP: родитель оценивает проведённое занятие, повтор — 409; владелец видит оценку с меткой «низкая».
func TestBR051_RatingsHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	var acc int64
	e.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99298"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, e.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, sid, acc)
	mustExecSQL(t, e.db, `UPDATE lessons SET status = 'conducted', started_at = now(), conducted_at = now() WHERE id = ?`, e.lesson)
	parent, _, err := e.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: e.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000096"})
	if err != nil {
		t.Fatal(err)
	}
	body := `{"objectKind":"lesson","objectId":` + strconv.FormatInt(e.lesson, 10) + `,"stars":2,"comment":"Шумно"}`
	path := "/me/children/" + strconv.FormatInt(sid, 10) + "/ratings"
	if code, resp := e.call(parent, http.MethodPost, path, body); code != http.StatusOK {
		t.Fatalf("оценка: %d %s", code, resp)
	}
	if code, resp := e.call(parent, http.MethodPost, path, body); code != http.StatusConflict || !strings.Contains(resp, "Вы уже оценили") {
		t.Fatalf("повтор: ждали 409, получили %d %s", code, resp)
	}
	tid := e.center
	owner, _, err := e.tokens.Issue(auth.User{ID: 1, Login: "own", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &tid, Active: true})
	if err != nil {
		t.Fatal(err)
	}
	if code, resp := e.call(owner, http.MethodGet, "/centers/"+strconv.FormatInt(e.center, 10)+"/ratings?low=1", ""); code != http.StatusOK || !strings.Contains(resp, `"low":true`) || !strings.Contains(resp, "Шумно") {
		t.Fatalf("оценки центра: %d %s", code, resp)
	}
}
