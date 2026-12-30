package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// B1 (LRN-TCH-030, BR-042, BR-043): личные курсы преподавателя, разрешения на курсы центра, курс группы.

type b1Env struct {
	t      *testing.T
	db     *gorm.DB
	m      *marketplace.Service
	center int64
	gid    int64
	tid    int64
}

func newB1Env(t *testing.T) *b1Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, _ := journalGroup(t, db)
	m, _ := newMarketplace(db)
	return &b1Env{t: t, db: db, m: m, center: center, gid: gid, tid: tid}
}

func (e *b1Env) teacher() marketplace.Caller {
	return marketplace.Caller{CenterID: &e.center, StaffID: &e.tid}
}

func (e *b1Env) admin() marketplace.Caller { return marketplace.Caller{CenterID: &e.center} }

func (e *b1Env) personalCourse(title string) int64 {
	e.t.Helper()
	c, err := e.m.CreateTeacherCourse(context.Background(), actor(), e.center, e.tid, title, "Языки", "")
	if err != nil {
		e.t.Fatalf("личный курс: %v", err)
	}
	return c.ID
}

func (e *b1Env) centerCourse(title string) int64 {
	e.t.Helper()
	c, err := e.m.CreateOwn(context.Background(), e.center, title, "Языки", "")
	if err != nil {
		e.t.Fatalf("курс центра: %v", err)
	}
	return c.ID
}

func (e *b1Env) groupCourse() *int64 {
	e.t.Helper()
	var id *int64
	if err := e.db.Raw("SELECT course_id FROM groups WHERE id = ?", e.gid).Scan(&id).Error; err != nil {
		e.t.Fatal(err)
	}
	return id
}

func wantCode(t *testing.T, err error, code string) {
	t.Helper()
	if err == nil {
		t.Fatalf("ожидалась ошибка %s, got nil", code)
	}
	if ae := asAPIError(t, err); ae.Code != code {
		t.Fatalf("ожидался %s, got %s %q", code, ae.Code, ae.Message)
	}
}

func TestLRNTCH030_TeacherCourseStructure(t *testing.T) {
	e := newB1Env(t)
	ctx := context.Background()
	id := e.personalCourse("Мой курс A1")
	page, err := e.m.AddModule(ctx, actor(), id, e.teacher(), "Раздел 1")
	if err != nil {
		t.Fatalf("раздел: %v", err)
	}
	mid := page.Content.Modules[0].ID
	page, err = e.m.AddLesson(ctx, actor(), id, mid, e.teacher(), "Урок 1")
	if err != nil {
		t.Fatalf("урок: %v", err)
	}
	lid := page.Content.Modules[0].Lessons[0].ID
	for _, typ := range []string{"homework", "practice", "audio", "link", "plan"} {
		if page, err = e.m.AddMaterial(ctx, actor(), id, lid, e.teacher(), typ, "Материал "+typ, 0); err != nil {
			t.Fatalf("материал %s: %v", typ, err)
		}
	}
	if n := len(page.Content.Modules[0].Lessons[0].Materials); n != 5 || page.Course.Lessons != 1 {
		t.Fatalf("структура: материалов %d, уроков %d", n, page.Course.Lessons)
	}
	_, err = e.m.AddMaterial(ctx, actor(), id, lid, e.teacher(), "hologram", "Неизвестный тип", 0)
	wantCode(t, err, apierr.CodeValidation)
	// Администратор центра не правит личный курс преподавателя.
	_, err = e.m.AddModule(ctx, actor(), id, e.admin(), "Чужой раздел")
	wantCode(t, err, apierr.CodeForbidden)
	// Личный курс не попадает в собственные курсы центра.
	own, err := e.m.CenterOwnCourses(ctx, e.center)
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range own {
		if c.ID == id {
			t.Fatal("личный курс преподавателя попал в курсы центра")
		}
	}
	mine, err := e.m.ListTeacherCourses(ctx, e.center, e.tid)
	if err != nil || len(mine) != 1 || mine[0].ID != id {
		t.Fatalf("мои курсы: %v %v", mine, err)
	}
}

func TestBR043_UnpermittedCourseHiddenAndNotAttachable(t *testing.T) {
	e := newB1Env(t)
	ctx := context.Background()
	cid := e.centerCourse("Курс центра B1")
	cat, err := e.m.TeacherCatalog(ctx, e.center, e.tid)
	if err != nil || len(cat) != 0 {
		t.Fatalf("каталог без разрешения пуст: %v %v", cat, err)
	}
	wantCode(t, e.m.AttachGroupCourse(ctx, actor(), e.teacher(), e.gid, cid, false), apierr.CodeConflict)
	if err := e.m.GrantCoursePermission(ctx, actor(), e.center, cid, e.tid); err != nil {
		t.Fatalf("разрешение: %v", err)
	}
	if cat, err = e.m.TeacherCatalog(ctx, e.center, e.tid); err != nil || len(cat) != 1 || cat[0].ID != cid {
		t.Fatalf("каталог с разрешением: %v %v", cat, err)
	}
	if err := e.m.AttachGroupCourse(ctx, actor(), e.teacher(), e.gid, cid, false); err != nil {
		t.Fatalf("прикрепление разрешённого курса: %v", err)
	}
	// Преподаватель не правит курс центра даже с разрешением.
	_, err = e.m.AddModule(ctx, actor(), cid, e.teacher(), "Раздел")
	wantCode(t, err, apierr.CodeForbidden)
}

func TestBR042_AttachReplaceDetach(t *testing.T) {
	e := newB1Env(t)
	ctx := context.Background()
	personal := e.personalCourse("Личный B1")
	if err := e.m.AttachGroupCourse(ctx, actor(), e.teacher(), e.gid, personal, false); err != nil {
		t.Fatalf("прикрепление личного курса: %v", err)
	}
	if g := e.groupCourse(); g == nil || *g != personal {
		t.Fatalf("курс группы: %v", g)
	}
	cid := e.centerCourse("Курс центра для замены")
	if err := e.m.AttachGroupCourse(ctx, actor(), e.admin(), e.gid, cid, false); err != nil {
		t.Fatalf("замена администратором: %v", err)
	}
	if g := e.groupCourse(); g == nil || *g != cid {
		t.Fatalf("курс заменён одним действием: %v", g)
	}
	if err := e.m.DetachGroupCourse(ctx, actor(), e.admin(), e.gid); err != nil {
		t.Fatalf("открепление: %v", err)
	}
	if g := e.groupCourse(); g != nil {
		t.Fatalf("после открепления курс группы: %v", *g)
	}
	if _, err := e.m.GetCourse(ctx, cid, e.admin()); err != nil {
		t.Fatalf("курс остаётся у центра: %v", err)
	}
}

func TestBR042_ForeignCourseAndGroupRejected(t *testing.T) {
	e := newB1Env(t)
	ctx := context.Background()
	other := makeCenter(t, e.db, "pro", 0, 0, 0)
	foreign, err := e.m.CreateOwn(ctx, other, "Чужой курс", "Языки", "")
	if err != nil {
		t.Fatal(err)
	}
	wantCode(t, e.m.AttachGroupCourse(ctx, actor(), e.admin(), e.gid, foreign.ID, false), apierr.CodeNotFound)
	stranger := e.tid + 999
	wantCode(t, e.m.AttachGroupCourse(ctx, actor(), marketplace.Caller{CenterID: &e.center, StaffID: &stranger}, e.gid, e.personalCourse("Свой"), false), apierr.CodeNotFound)
}

func TestLRNTCH030_TransferToCenter(t *testing.T) {
	e := newB1Env(t)
	ctx := context.Background()
	id := e.personalCourse("Передаваемый курс")
	if _, err := e.m.AddModule(ctx, actor(), id, e.teacher(), "Раздел"); err != nil {
		t.Fatal(err)
	}
	copyDTO, err := e.m.TransferTeacherCourse(ctx, actor(), e.center, e.tid, id)
	if err != nil {
		t.Fatalf("передача: %v", err)
	}
	if copyDTO.ID == id {
		t.Fatal("передача создаёт копию в каталоге центра")
	}
	page, err := e.m.GetCourse(ctx, copyDTO.ID, e.admin())
	if err != nil || len(page.Content.Modules) != 1 || page.Kind != "own" {
		t.Fatalf("копия у центра: %+v %v", page.Content, err)
	}
	if mine, _ := e.m.ListTeacherCourses(ctx, e.center, e.tid); len(mine) != 1 || mine[0].ID != id {
		t.Fatalf("оригинал остался у преподавателя: %v", mine)
	}
}

// B1 через HTTP: преподаватель создаёт личный курс, наполняет его общим маршрутом структуры и прикрепляет к своей группе.
func TestLRNTCH030_TeacherCourseHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	tok := e.token(e.center, &e.tid)
	code, body := e.call(tok, http.MethodPost, "/me/teacher/courses", `{"title":"Курс через API","direction":"Языки"}`)
	if code != http.StatusOK {
		t.Fatalf("создание личного курса: %d %s", code, body)
	}
	var created struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &created)
	cid := strconv.FormatInt(created.ID, 10)
	if code, body = e.call(tok, http.MethodPost, "/courses/"+cid+"/modules", `{"title":"Раздел 1"}`); code != http.StatusOK {
		t.Fatalf("раздел личного курса: %d %s", code, body)
	}
	if code, body = e.call(tok, http.MethodPut, gp(e.gid)+"/course", `{"courseId":`+cid+`}`); code != http.StatusOK {
		t.Fatalf("прикрепление к своей группе: %d %s", code, body)
	}
	code, body = e.call(tok, http.MethodGet, gp(e.gid), "")
	if code != http.StatusOK || !strings.Contains(body, `"courseId":`+cid) || !strings.Contains(body, "Курс через API") {
		t.Fatalf("курс в карточке группы: %d %s", code, body)
	}
	if code, body = e.call(tok, http.MethodGet, "/me/teacher/courses", ""); code != http.StatusOK || !strings.Contains(body, "Курс через API") {
		t.Fatalf("мои курсы: %d %s", code, body)
	}
}
