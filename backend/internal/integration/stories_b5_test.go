package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/stories"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// B5 (LRN-TCH-060, BR-046, BR-050, Q-048): история урока — текст преподавателя в окне отметок, одна на занятие;
// видят ученики группы и их родители; одна реакция на человека, её можно сменить или снять.

type b5Env struct {
	*b10Env
	svc     *stories.Service
	outside int64 // ученик другой группы
	outPar  int64 // родитель ученика другой группы
}

func newB5Env(t *testing.T) *b5Env {
	t.Helper()
	base := newB10Env(t)
	e := &b5Env{b10Env: base, svc: stories.NewService(stories.NewRepository(base.db), newJournal(base.db))}
	cab := newCabinet(base.db)
	g2 := secondGroup(t, cab, base.center, base.tid)
	if _, err := cab.RemoveStudentFromGroup(context.Background(), base.center, base.gid, base.other); err != nil {
		t.Fatal(err)
	}
	if _, err := cab.AddStudentToGroup(context.Background(), base.center, g2, base.other); err != nil {
		t.Fatal(err)
	}
	e.outside = base.other
	e.outPar = base.account("+99298")
	mustExecSQL(t, base.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, base.center, e.outside, e.outPar)
	return e
}

// lessonAt — занятие группы в заданном состоянии окна: notStarted, open (идёт), closed (закончено больше часа назад).
func (e *b5Env) lessonAt(state string) int64 {
	switch state {
	case "notStarted":
		return e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status)
			VALUES (?, ?, ?, '2026-01-07', '09:00', 60, 'planned') RETURNING id`, e.center, e.gid, e.tid)
	case "open":
		return e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, started_at)
			VALUES (?, ?, ?, '2026-01-09', '09:00', 60, 'planned', now()) RETURNING id`, e.center, e.gid, e.tid)
	default:
		return e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, started_at, conducted_at)
			VALUES (?, ?, ?, '2026-01-12', '09:00', 60, 'conducted', now() - interval '3 hours', now() - interval '2 hours') RETURNING id`, e.center, e.gid, e.tid)
	}
}

func (e *b5Env) put(lesson int64, text string) (stories.StoryDTO, error) {
	return e.svc.PutStory(context.Background(), e.center, e.tid, lesson, text)
}

// storyViewer — роль и идентификаторы читателя ленты, как их берёт хендлер из токена.
type storyViewer struct {
	role                           string
	accountID, tenantID, studentID int64
}

func (e *b5Env) studentViewer(sid int64) storyViewer {
	return storyViewer{role: auth.RoleStudent, accountID: e.self, tenantID: e.center, studentID: sid}
}

func (e *b5Env) parentViewer(account int64) storyViewer {
	return storyViewer{role: auth.RoleParent, accountID: account}
}

func (e *b5Env) react(v storyViewer, story int64, reaction string) (stories.StoryDTO, error) {
	return e.svc.React(context.Background(), v.role, v.accountID, v.tenantID, v.studentID, story, reaction)
}

func (e *b5Env) unreact(v storyViewer, story int64) (stories.StoryDTO, error) {
	return e.svc.Unreact(context.Background(), v.role, v.accountID, v.tenantID, v.studentID, story)
}

func TestLRNTCH060_RejectedOutsideWindow(t *testing.T) {
	e := newB5Env(t)
	for _, state := range []string{"notStarted", "closed"} {
		_, err := e.put(e.lessonAt(state), "Прошли дроби")
		if asAPIError(t, err).Code != apierr.CodeConflict {
			t.Fatalf("%s: история вне окна отметок должна отклоняться, получено %v", state, err)
		}
	}
	// В окне — публикуется и правится; у занятия одна история.
	l := e.lessonAt("open")
	first, err := e.put(l, "Прошли дроби")
	if err != nil {
		t.Fatalf("публикация в окне: %v", err)
	}
	second, err := e.put(l, "Прошли дроби и проценты")
	if err != nil || second.ID != first.ID || second.Text != "Прошли дроби и проценты" {
		t.Fatalf("правка истории: %+v, %v", second, err)
	}
	var n int64
	e.db.Raw(`SELECT count(*) FROM lesson_stories WHERE lesson_id = ?`, l).Scan(&n)
	if n != 1 {
		t.Fatalf("историй у занятия %d, нужна одна", n)
	}
	// Проверка текста и чужого преподавателя.
	if _, err := e.put(l, "   "); asAPIError(t, err).Fields["text"] == "" {
		t.Fatalf("пустой текст должен отклоняться с fields.text, получено %v", err)
	}
	if _, err := e.put(l, strings.Repeat("я", 2001)); asAPIError(t, err).Fields["text"] == "" {
		t.Fatal("текст длиннее 2000 знаков должен отклоняться")
	}
	stranger, err := newCabinet(e.db).AddStaff(context.Background(), actor(), e.center, staffReq(3, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.PutStory(context.Background(), e.center, stranger.Staff.ID, l, "Текст"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужое занятие — 404, получено %v", err)
	}
}

func TestLRNTCH060_VisibleToGroupAndParents(t *testing.T) {
	e := newB5Env(t)
	if _, err := e.put(e.lessonAt("open"), "Прошли дроби"); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	page := httpx.Page{Page: 1, PageSize: 10}
	own, err := e.svc.List(ctx, e.center, e.student, e.self, page)
	if err != nil || own.Total != 1 || own.Items[0].Text != "Прошли дроби" {
		t.Fatalf("ученик группы: %+v, %v", own, err)
	}
	par, err := e.svc.ListForChild(ctx, e.parent, e.student, page)
	if err != nil || par.Total != 1 {
		t.Fatalf("родитель ученика группы: %+v, %v", par, err)
	}
	// Чужой ребёнок — 404.
	if _, err := e.svc.ListForChild(ctx, e.parent, e.outside, page); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок — 404, получено %v", err)
	}
}

func TestLRNTCH060_OtherGroupHidden(t *testing.T) {
	e := newB5Env(t)
	st, err := e.put(e.lessonAt("open"), "Прошли дроби")
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	page := httpx.Page{Page: 1, PageSize: 10}
	other, err := e.svc.List(ctx, e.center, e.outside, e.self, page)
	if err != nil || other.Total != 0 || len(other.Items) != 0 {
		t.Fatalf("ученик другой группы видит историю: %+v, %v", other, err)
	}
	if _, err := e.svc.ListForChild(ctx, e.outPar, e.outside, page); err != nil {
		t.Fatal(err)
	}
	// Реакция на чужую историю — 404, у родителя другой группы тоже.
	if _, err := e.react(e.studentViewer(e.outside), st.ID, stories.ReactionLike); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("реакция ученика другой группы — 404, получено %v", err)
	}
	if _, err := e.react(e.parentViewer(e.outPar), st.ID, stories.ReactionLike); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("реакция родителя другой группы — 404, получено %v", err)
	}
}

func TestLRNTCH060_ReactionReplaced(t *testing.T) {
	e := newB5Env(t)
	st, err := e.put(e.lessonAt("open"), "Прошли дроби")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.react(e.studentViewer(e.student), st.ID, stories.ReactionLike); err != nil {
		t.Fatalf("первая реакция: %v", err)
	}
	got, err := e.react(e.studentViewer(e.student), st.ID, stories.ReactionClap)
	if err != nil {
		t.Fatalf("вторая реакция: %v", err)
	}
	if got.MyReaction != stories.ReactionClap || got.Reactions[stories.ReactionClap] != 1 || got.Reactions[stories.ReactionLike] != 0 {
		t.Fatalf("вторая реакция должна заменить первую: %+v", got)
	}
	// Родитель ставит свою реакцию отдельно.
	got, err = e.react(e.parentViewer(e.parent), st.ID, stories.ReactionLove)
	if err != nil || got.Reactions[stories.ReactionLove] != 1 || got.Reactions[stories.ReactionClap] != 1 {
		t.Fatalf("реакция родителя: %+v, %v", got, err)
	}
	// Неизвестная реакция — 400 fields.reaction; снятие реакции.
	if _, err := e.react(e.studentViewer(e.student), st.ID, "angry"); asAPIError(t, err).Fields["reaction"] == "" {
		t.Fatalf("неизвестная реакция — fields.reaction, получено %v", err)
	}
	got, err = e.unreact(e.studentViewer(e.student), st.ID)
	if err != nil || got.MyReaction != "" || got.Reactions[stories.ReactionClap] != 0 {
		t.Fatalf("снятие реакции: %+v, %v", got, err)
	}
	// Повторное снятие — не ошибка.
	if _, err := e.unreact(e.studentViewer(e.student), st.ID); err != nil {
		t.Fatalf("повторное снятие: %v", err)
	}
}

// HTTP: маршруты преподавателя, ученика и родителя.
func TestLRNTCH060_HTTP(t *testing.T) {
	te := newTeacherEnv(t)
	tok := te.token(te.center, &te.tid)
	path := "/me/teacher/lessons/" + strconv.FormatInt(te.lesson, 10) + "/story"
	if code, body := te.call(tok, http.MethodPut, path, `{"text":"Прошли дроби"}`); code != http.StatusConflict {
		t.Fatalf("не начатое занятие: %d %s", code, body)
	}
	if err := te.db.Exec(`UPDATE lessons SET started_at = now() WHERE id = ?`, te.lesson).Error; err != nil {
		t.Fatal(err)
	}
	code, body := te.call(tok, http.MethodPut, path, `{"text":"Прошли дроби"}`)
	if code != http.StatusOK || !strings.Contains(body, `"text":"Прошли дроби"`) {
		t.Fatalf("публикация: %d %s", code, body)
	}
	if code, body := te.call(tok, http.MethodGet, path, ""); code != http.StatusOK || !strings.Contains(body, "Прошли дроби") {
		t.Fatalf("чтение своей истории: %d %s", code, body)
	}

	// Родитель ученика группы читает ленту ребёнка и ставит реакцию.
	var sid, acc int64
	te.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", te.gid).Scan(&sid)
	te.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99297"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, te.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, te.center, sid, acc)
	parent, _, err := te.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: te.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000097"})
	if err != nil {
		t.Fatal(err)
	}
	code, body = te.call(parent, http.MethodGet, "/me/children/"+strconv.FormatInt(sid, 10)+"/stories", "")
	if code != http.StatusOK || !strings.Contains(body, `"total":1`) {
		t.Fatalf("лента ребёнка: %d %s", code, body)
	}
	var storyID int64
	te.db.Raw(`SELECT id FROM lesson_stories WHERE lesson_id = ?`, te.lesson).Scan(&storyID)
	rpath := "/me/stories/" + strconv.FormatInt(storyID, 10) + "/reaction"
	if code, body := te.call(parent, http.MethodPut, rpath, `{"reaction":"clap"}`); code != http.StatusOK || !strings.Contains(body, `"myReaction":"clap"`) {
		t.Fatalf("реакция: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodDelete, rpath, ""); code != http.StatusOK || !strings.Contains(body, `"myReaction":""`) {
		t.Fatalf("снятие реакции: %d %s", code, body)
	}
	// Преподаватель не ставит реакции (маршрут только для ученика и родителя).
	if code, _ := te.call(tok, http.MethodPut, rpath, `{"reaction":"clap"}`); code != http.StatusForbidden {
		t.Fatalf("реакция преподавателя должна быть запрещена, получено %d", code)
	}
}
