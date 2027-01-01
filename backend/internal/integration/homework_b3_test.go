package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"

	"github.com/line/eduhub-backend/internal/modules/homework"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// B3 (LRN-TCH-050, BR-047): домашние задания — онлайн-сдача со сроком и оценкой, отметка «Сдал/Не сдал»,
// просмотр родителем своих детей.

type hwEnv struct {
	t        *testing.T
	db       *gorm.DB
	svc      *homework.Service
	center   int64
	gid      int64
	tid      int64
	students []int64
	now      time.Time
}

func newHWEnv(t *testing.T) *hwEnv {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	e := &hwEnv{t: t, db: db, svc: homework.NewService(homework.NewRepository(db), identity.NewRepository(db), newFiles(db)), center: center, gid: gid, tid: tid, students: students,
		now: time.Date(2026, 1, 5, 10, 0, 0, 0, time.UTC)}
	e.svc.SetClock(func() time.Time { return e.now })
	return e
}

func (e *hwEnv) create(mode string, deadline *time.Time) homework.HomeworkDTO {
	e.t.Helper()
	hw, err := e.svc.Create(context.Background(), e.center, e.tid, e.gid,
		homework.CreateRequest{Title: "Упражнение 5", Body: "Стр. 12", Mode: mode, Deadline: deadline})
	if err != nil {
		e.t.Fatalf("создание ДЗ: %v", err)
	}
	return hw
}

func (e *hwEnv) submit(student, hw int64, text string) (homework.SubmissionDTO, error) {
	return e.svc.Submit(context.Background(), e.center, student, hw, homework.SubmitRequest{Text: text})
}

func (e *hwEnv) guardian(student int64) int64 {
	e.t.Helper()
	var acc int64
	if err := e.db.Raw(`INSERT INTO accounts (phone, display_name) VALUES (?, 'Родитель') RETURNING id`,
		"+99293"+time.Now().Format("150405.000000")[7:]).Scan(&acc).Error; err != nil {
		e.t.Fatal(err)
	}
	if err := e.db.Exec(`INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, student, acc).Error; err != nil {
		e.t.Fatal(err)
	}
	return acc
}

func ptrTime(t time.Time) *time.Time { return &t }
func ptrInt(v int) *int              { return &v }
func ptrBool(v bool) *bool           { return &v }

func TestBR047_OnlineRequiresDeadline(t *testing.T) {
	e := newHWEnv(t)
	_, err := e.svc.Create(context.Background(), e.center, e.tid, e.gid, homework.CreateRequest{Title: "Без срока", Mode: homework.ModeOnline})
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["deadline"] == "" {
		t.Fatalf("онлайн-сдача без срока: ждали VALIDATION с fields.deadline, got %v", err)
	}
	_, err = e.svc.Create(context.Background(), e.center, e.tid, e.gid, homework.CreateRequest{Title: "Режим", Mode: "oral"})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["mode"] == "" {
		t.Fatalf("неизвестный режим: %v", err)
	}
}

func TestBR047_SubmitOnTimeAndLate(t *testing.T) {
	e := newHWEnv(t)
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(2*time.Hour)))
	s, err := e.submit(e.students[0], hw.ID, "Ответ вовремя")
	if err != nil || s.Status != homework.StatusSubmitted {
		t.Fatalf("сдача до срока: %+v %v", s, err)
	}
	e.now = e.now.Add(3 * time.Hour)
	s, err = e.submit(e.students[1], hw.ID, "Ответ после срока")
	if err != nil || s.Status != homework.StatusLate {
		t.Fatalf("сдача после срока: %+v %v", s, err)
	}
	subs, err := e.svc.Submissions(context.Background(), e.center, e.tid, hw.ID)
	if err != nil || len(subs) != len(e.students) {
		t.Fatalf("очередь проверки — все ученики группы: %d %v", len(subs), err)
	}
}

func TestBR047_ResubmitUntilReviewed(t *testing.T) {
	e := newHWEnv(t)
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(24*time.Hour)))
	if _, err := e.submit(e.students[0], hw.ID, "Первый вариант"); err != nil {
		t.Fatal(err)
	}
	s, err := e.submit(e.students[0], hw.ID, "Исправленный вариант")
	if err != nil || s.Text != "Исправленный вариант" {
		t.Fatalf("пересдача до проверки: %+v %v", s, err)
	}
	r, err := e.svc.Review(context.Background(), e.center, e.tid, hw.ID, e.students[0], homework.ReviewRequest{Grade: ptrInt(5), Comment: "Хорошо"})
	if err != nil || r.Status != homework.StatusReviewed || r.Grade == nil || *r.Grade != 5 {
		t.Fatalf("проверка: %+v %v", r, err)
	}
	_, err = e.submit(e.students[0], hw.ID, "После проверки")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("пересдача проверенной работы: ждали CONFLICT, got %v", err)
	}
}

func TestBR047_ModeAndGradeRules(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	online := e.create(homework.ModeOnline, ptrTime(e.now.Add(time.Hour)))
	if _, err := e.submit(e.students[0], online.ID, "Ответ"); err != nil {
		t.Fatal(err)
	}
	_, err := e.svc.Review(ctx, e.center, e.tid, online.ID, e.students[0], homework.ReviewRequest{Grade: ptrInt(150)})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["grade"] == "" {
		t.Fatalf("оценка вне шкалы: %v", err)
	}
	_, err = e.svc.Review(ctx, e.center, e.tid, online.ID, e.students[0], homework.ReviewRequest{Passed: ptrBool(true)})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
		t.Fatalf("«Сдал» для онлайн-сдачи: %v", err)
	}
	mark := e.create(homework.ModeTeacherMark, nil)
	_, err = e.submit(e.students[0], mark.ID, "Онлайн")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("сдача задания с отметкой преподавателя: ждали CONFLICT, got %v", err)
	}
	r, err := e.svc.Review(ctx, e.center, e.tid, mark.ID, e.students[1], homework.ReviewRequest{Passed: ptrBool(false)})
	if err != nil || r.Status != homework.StatusMarked || r.Passed == nil || *r.Passed {
		t.Fatalf("отметка «Не сдал»: %+v %v", r, err)
	}
	_, err = e.svc.Review(ctx, e.center, e.tid, mark.ID, e.students[1], homework.ReviewRequest{Grade: ptrInt(5)})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
		t.Fatalf("оценка для отметки преподавателя: %v", err)
	}
}

func TestBR047_ParentSeesOnlyOwnChildren(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(time.Hour)))
	if _, err := e.submit(e.students[0], hw.ID, "Ответ"); err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.Review(ctx, e.center, e.tid, hw.ID, e.students[0], homework.ReviewRequest{Grade: ptrInt(4), Comment: "Молодец"}); err != nil {
		t.Fatal(err)
	}
	acc := e.guardian(e.students[0])
	page, err := e.svc.ChildList(ctx, acc, e.students[0], httpx.Page{Page: 1, PageSize: 10}, "")
	if err != nil || page.Total != 1 || page.Items[0].My == nil || page.Items[0].My.Grade == nil || *page.Items[0].My.Grade != 4 {
		t.Fatalf("задания и оценка ребёнка: %+v %v", page, err)
	}
	_, err = e.svc.ChildList(ctx, acc, e.students[1], httpx.Page{Page: 1, PageSize: 10}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: ждали NOT_FOUND, got %v", err)
	}
}

func TestBR047_TeacherForeignGroup404(t *testing.T) {
	e := newHWEnv(t)
	_, err := e.svc.Create(context.Background(), e.center, e.tid+999, e.gid, homework.CreateRequest{Title: "Чужая группа", Mode: homework.ModeTeacherMark})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужая группа: %v", err)
	}
	page, err := e.svc.StudentList(context.Background(), e.center, e.students[0], httpx.Page{Page: 1, PageSize: 10}, "")
	if err != nil || page.Total != 0 || page.Items == nil {
		t.Fatalf("у ученика пока нет заданий, список пустой ([]): %+v %v", page, err)
	}
}

// BR-042: ДЗ курса копируются в группу при прикреплении только по явному выбору; повтор не создаёт дублей.
func TestBR042_CopyCourseHomeworkToGroup(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	m, _ := newMarketplace(e.db)
	m.SetHomeworkCopier(e.svc)
	caller := marketplace.Caller{CenterID: &e.center, StaffID: &e.tid}
	c, err := m.CreateTeacherCourse(ctx, actor(), e.center, e.tid, "Курс с ДЗ", "Языки", "")
	if err != nil {
		t.Fatal(err)
	}
	page, err := m.AddModule(ctx, actor(), c.ID, caller, "Раздел")
	if err != nil {
		t.Fatal(err)
	}
	page, err = m.AddLesson(ctx, actor(), c.ID, page.Content.Modules[0].ID, caller, "Урок")
	if err != nil {
		t.Fatal(err)
	}
	lid := page.Content.Modules[0].Lessons[0].ID
	for _, typ := range []string{"homework", "homework", "video"} {
		if _, err := m.AddMaterial(ctx, actor(), c.ID, lid, caller, typ, "Материал "+typ, 0); err != nil {
			t.Fatal(err)
		}
	}
	count := func() int64 {
		var n int64
		e.db.Raw("SELECT count(*) FROM homeworks WHERE group_id = ?", e.gid).Scan(&n)
		return n
	}
	if err := m.AttachGroupCourse(ctx, actor(), caller, e.gid, c.ID, false); err != nil {
		t.Fatal(err)
	}
	if n := count(); n != 0 {
		t.Fatalf("без явного выбора ДЗ не копируются: %d", n)
	}
	for i := 0; i < 2; i++ {
		if err := m.AttachGroupCourse(ctx, actor(), caller, e.gid, c.ID, true); err != nil {
			t.Fatal(err)
		}
	}
	if n := count(); n != 2 {
		t.Fatalf("скопировано ДЗ: %d, нужно 2 (только тип homework, без дублей)", n)
	}
}

// B3 через HTTP: преподаватель задаёт онлайн-ДЗ, ученик сдаёт, преподаватель ставит оценку, пересдача отклоняется.
func TestBR047_HomeworkHTTPFlow(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	var sid int64
	if err := e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid).Error; err != nil || sid == 0 {
		t.Fatalf("ученик группы: %v", err)
	}
	student, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000099", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().UTC().Add(48 * time.Hour).Format(time.RFC3339)
	code, body := e.call(teacher, http.MethodPost, gp(e.gid)+"/homeworks", `{"title":"Эссе","mode":"online","deadline":"`+deadline+`"}`)
	if code != http.StatusOK {
		t.Fatalf("создание ДЗ: %d %s", code, body)
	}
	var hw struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &hw)
	hid := strconv.FormatInt(hw.ID, 10)
	if code, body = e.call(student, http.MethodPost, "/me/homeworks/"+hid+"/submit", `{"text":"Моё эссе"}`); code != http.StatusOK || !strings.Contains(body, `"status":"submitted"`) {
		t.Fatalf("сдача: %d %s", code, body)
	}
	path := "/me/teacher/homeworks/" + hid + "/submissions/" + strconv.FormatInt(sid, 10) + "/review"
	if code, body = e.call(teacher, http.MethodPost, path, `{"grade":5,"comment":"Отлично"}`); code != http.StatusOK || !strings.Contains(body, `"status":"reviewed"`) {
		t.Fatalf("проверка: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodPost, "/me/homeworks/"+hid+"/submit", `{"text":"Ещё раз"}`); code != http.StatusConflict {
		t.Fatalf("пересдача проверенной: ждали 409, получили %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodGet, "/me/homeworks", ""); code != http.StatusOK || !strings.Contains(body, `"grade":5`) {
		t.Fatalf("список ученика с оценкой: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodGet, "/me/homeworks?show=done", ""); code != http.StatusOK || !strings.Contains(body, `"counts":{"all":1,"todo":0,"review":0,"done":1}`) {
		t.Fatalf("фильтр «проверено» и счётчики: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodGet, "/me/homeworks?show=archive", ""); code != http.StatusBadRequest || !strings.Contains(body, `"show"`) {
		t.Fatalf("неизвестный фильтр: ждали 400 fields.show, получили %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodGet, "/me/homeworks/"+hid+"/files/999999", ""); code != http.StatusNotFound {
		t.Fatalf("файл не из своей сдачи: ждали 404, получили %d %s", code, body)
	}
}
