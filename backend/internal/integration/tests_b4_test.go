package integration_test

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// B4 (LRN-TCH-030, BR-048): тесты только с автопроверкой — один или несколько вариантов, короткий ответ
// с точным совпадением, одна попытка, срок, пометка «Экзамен».

func b4Questions() []journal.Question {
	return []journal.Question{
		{Type: journal.QuestionSingle, Text: "2+2", Options: []string{"3", "4"}, Correct: 1},
		{Type: journal.QuestionMulti, Text: "Чётные", Options: []string{"1", "2", "3", "4"}, CorrectMulti: []int{1, 3}},
		{Type: journal.QuestionShort, Text: "Столица Таджикистана", Answers: []string{"Душанбе", "Dushanbe"}},
	}
}

func TestBR048_QuestionTypesScoring(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Типы вопросов", Questions: b4Questions()})
	if err != nil {
		t.Fatalf("создание теста: %v", err)
	}
	r, err := e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0],
		Answers: []journal.Answer{journal.SingleAnswer(1), journal.MultiAnswer(3, 1), journal.TextAnswer("  душанбе ")}})
	if err != nil || r.Correct != 3 || r.ScorePct != 100 {
		t.Fatalf("все верно (порядок вариантов и регистр не важны): %+v %v", r, err)
	}
	r, err = e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[1],
		Answers: []journal.Answer{journal.SingleAnswer(0), journal.MultiAnswer(1), journal.TextAnswer("Худжанд")}})
	if err != nil || r.Correct != 0 {
		t.Fatalf("неполный набор вариантов и неверный текст не засчитываются: %+v %v", r, err)
	}
}

func TestBR048_AnswerJSONForms(t *testing.T) {
	var answers []journal.Answer
	if err := json.Unmarshal([]byte(`[1, [0, 2], "Душанбе", null]`), &answers); err != nil {
		t.Fatalf("число, массив, строка, null: %v", err)
	}
	if answers[0].Choice == nil || *answers[0].Choice != 1 || len(answers[1].Choices) != 2 || answers[2].Text == nil || !answers[3].Empty() {
		t.Fatalf("разбор ответов: %+v", answers)
	}
	if err := json.Unmarshal([]byte(`[{"x":1}]`), &answers); err == nil {
		t.Fatal("объект — не ответ")
	}
}

func TestBR048_SingleAttempt(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Одна попытка", Questions: b4Questions()[:1]})
	if err != nil {
		t.Fatal(err)
	}
	req := journal.SubmitRequest{StudentID: e.students[0], Answers: []journal.Answer{journal.SingleAnswer(1)}}
	if _, err := e.svc.SubmitTest(ctx, e.center, tst.ID, req); err != nil {
		t.Fatal(err)
	}
	_, err = e.svc.SubmitTest(ctx, e.center, tst.ID, req)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("вторая попытка: ждали CONFLICT, got %v", err)
	}
}

func TestBR048_DeadlineEnforced(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	deadline := e.now.Add(time.Hour)
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Со сроком", Questions: b4Questions()[:1], Deadline: &deadline})
	if err != nil {
		t.Fatal(err)
	}
	e.now = e.now.Add(2 * time.Hour)
	_, err = e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0], Answers: []journal.Answer{journal.SingleAnswer(1)}})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("сдача после срока: ждали CONFLICT, got %v", err)
	}
}

func TestBR048_InvalidQuestions(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	for name, q := range map[string]journal.Question{
		"неизвестный тип":                {Type: "essay", Text: "Эссе", Options: []string{"a", "b"}},
		"несколько вариантов без верных": {Type: journal.QuestionMulti, Text: "?", Options: []string{"a", "b"}},
		"верный вне диапазона":           {Type: journal.QuestionMulti, Text: "?", Options: []string{"a", "b"}, CorrectMulti: []int{5}},
		"короткий ответ без эталона":     {Type: journal.QuestionShort, Text: "?"},
	} {
		_, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Неверный тест", Questions: []journal.Question{q}})
		if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
			t.Fatalf("%s: ждали VALIDATION, got %v", name, err)
		}
	}
}

func TestBR048_ExamFlagAndTeacherResults(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	gid := e.groupID()
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: &gid, Title: "Экзамен за четверть", IsExam: true, Questions: b4Questions()[:1]})
	if err != nil || !tst.IsExam {
		t.Fatalf("экзамен: %+v %v", tst, err)
	}
	if _, err := e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0], Answers: []journal.Answer{journal.SingleAnswer(1)}}); err != nil {
		t.Fatal(err)
	}
	list, err := e.svc.TeacherGroupTests(ctx, e.center, e.tid, gid)
	if err != nil || len(list) != 1 || !list[0].IsExam || list[0].Submitted != 1 {
		t.Fatalf("тесты группы: %+v %v", list, err)
	}
	res, err := e.svc.TeacherTestResults(ctx, e.center, e.tid, tst.ID)
	if err != nil || len(res) != len(e.students) {
		t.Fatalf("результаты — все ученики группы: %d %v", len(res), err)
	}
	var got *int
	for _, r := range res {
		if r.StudentID == e.students[0] {
			got = r.ScorePct
		}
	}
	if got == nil || *got != 100 {
		t.Fatalf("результат сдавшего: %v", got)
	}
}

func (e *br046Env) groupID() int64 {
	e.t.Helper()
	var gid int64
	if err := e.db.Raw("SELECT group_id FROM lessons WHERE id = ?", e.lesson).Scan(&gid).Error; err != nil || gid == 0 {
		e.t.Fatalf("группа занятия: %v", err)
	}
	return gid
}

func (e *br046Env) gidPtr() *int64 {
	g := e.groupID()
	return &g
}

// BR-048: параллельные попытки одного ученика — засчитывается ровно одна.
func TestBR048_ConcurrentAttemptsOneSubmission(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Гонка", Questions: b4Questions()[:1]})
	if err != nil {
		t.Fatal(err)
	}
	var wg sync.WaitGroup
	errs := make([]error, 6)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0], Answers: journal.SingleAnswers(1)})
		}(i)
	}
	wg.Wait()
	ok := 0
	for _, err := range errs {
		if err == nil {
			ok++
		} else if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
			t.Fatalf("лишняя попытка должна быть CONFLICT, got %v", err)
		}
	}
	if ok != 1 {
		t.Fatalf("успешных попыток %d, нужна ровно одна", ok)
	}
}

// BR-048 через HTTP: ученик отправляет ответы разных типов одним JSON; вторая попытка — 409; ученику не видны эталоны.
func TestBR048_StudentSubmitHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	qs, _ := json.Marshal(b4Questions())
	code, body := e.call(teacher, http.MethodPost, "/me/teacher/tests", `{"groupId":`+strconv.FormatInt(e.gid, 10)+`,"title":"HTTP-тест","questions":`+string(qs)+`}`)
	if code != http.StatusOK {
		t.Fatalf("создание: %d %s", code, body)
	}
	var tst struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &tst)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	student, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000098", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	tid := strconv.FormatInt(tst.ID, 10)
	if code, body = e.call(student, http.MethodGet, "/me/tests/"+tid, ""); code != http.StatusOK || strings.Contains(body, "correctMulti") || strings.Contains(body, "Душанбе") || !strings.Contains(body, `"type":"short"`) {
		t.Fatalf("тест для ученика без эталонов: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodPost, "/me/tests/"+tid+"/submit", `{"answers":[1,[1,3],"душанбе"]}`); code != http.StatusOK || !strings.Contains(body, `"scorePct":100`) {
		t.Fatalf("сдача: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodPost, "/me/tests/"+tid+"/submit", `{"answers":[1,[1,3],"душанбе"]}`); code != http.StatusConflict {
		t.Fatalf("вторая попытка: ждали 409, получили %d %s", code, body)
	}
}

// TestBR048_MissingAnswersRejected — сдача без поля answers (или с answers: null) отклоняется 400 с fields.answers,
// а не падает 500 на ограничении NOT NULL; попытка ученика при этом не расходуется.
func TestBR048_MissingAnswersRejected(t *testing.T) {
	e := newBR046Env(t)
	ctx := context.Background()
	tst, err := e.svc.TeacherCreateTest(ctx, e.center, e.tid, journal.CreateTestRequest{GroupID: e.gidPtr(), Title: "Без ответов", Questions: b4Questions()[:1]})
	if err != nil {
		t.Fatal(err)
	}
	_, err = e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0]})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["answers"] == "" {
		t.Fatalf("без answers: ждали VALIDATION с fields.answers, got %v", err)
	}
	if r, err := e.svc.SubmitTest(ctx, e.center, tst.ID, journal.SubmitRequest{StudentID: e.students[0],
		Answers: []journal.Answer{journal.SingleAnswer(1)}}); err != nil || r.ScorePct != 100 {
		t.Fatalf("после отказа попытка должна остаться: %+v %v", r, err)
	}
}

func TestBR048_StudentSubmitMissingAnswersHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	qs, _ := json.Marshal(b4Questions()[:1])
	code, body := e.call(teacher, http.MethodPost, "/me/teacher/tests", `{"groupId":`+strconv.FormatInt(e.gid, 10)+`,"title":"HTTP без ответов","questions":`+string(qs)+`}`)
	if code != http.StatusOK {
		t.Fatalf("создание: %d %s", code, body)
	}
	var tst struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &tst)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	student, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000098", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	path := "/me/tests/" + strconv.FormatInt(tst.ID, 10) + "/submit"
	for _, payload := range []string{`{}`, `{"answers":null}`} {
		if code, body = e.call(student, http.MethodPost, path, payload); code != http.StatusBadRequest || !strings.Contains(body, `"answers"`) {
			t.Fatalf("%s: ждали 400 с fields.answers, получили %d %s", payload, code, body)
		}
	}
}
