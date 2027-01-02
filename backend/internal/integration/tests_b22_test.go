package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
)

// B22 (LRN-TCH-030, BR-048, BR-066): тест курса — банк вопросов и набор, выдача группе копией, попытки с лучшим
// результатом в журнал, дата открытия и проходной балл.

const b22Bank = `[{"type":"single","text":"1+1","options":["1","2"],"correct":1},
	{"type":"single","text":"2+2","options":["4","5"],"correct":0},
	{"type":"single","text":"3+3","options":["6","7"],"correct":0},
	{"type":"single","text":"4+4","options":["8","9"],"correct":0}]`

func b22Date(offset int) string {
	return time.Now().In(clock.Dushanbe()).AddDate(0, 0, offset).Format("2006-01-02")
}

// b22CreateTest создаёт тест группы преподавателем и возвращает его id.
func b22CreateTest(t *testing.T, e *teacherEnv, extra string) string {
	t.Helper()
	body := `{"groupId":` + strconv.FormatInt(e.gid, 10) + `,"title":"Тест B22","questions":[{"type":"single","text":"1+1","options":["1","2"],"correct":1},
		{"type":"single","text":"2+2","options":["4","5"],"correct":0}]` + extra + `}`
	code, resp := e.call(e.token(e.center, &e.tid), http.MethodPost, "/me/teacher/tests", body)
	if code != http.StatusOK {
		t.Fatalf("создание теста: %d %s", code, resp)
	}
	var out struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(resp), &out)
	return strconv.FormatInt(out.ID, 10)
}

func TestBR048_SettingsValidation(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	g := strconv.FormatInt(e.gid, 10)
	for field, extra := range map[string]string{
		"maxAttempts": `,"maxAttempts":4`,
		"passPct":     `,"passPct":101`,
		"drawCount":   `,"drawCount":3`,
		"opensAt":     `,"opensAt":"10.03.2027"`,
	} {
		body := `{"groupId":` + g + `,"title":"Тест","questions":[{"type":"single","text":"1+1","options":["1","2"],"correct":1},
			{"type":"single","text":"2+2","options":["4","5"],"correct":0}]` + extra + `}`
		if code, resp := e.call(teacher, http.MethodPost, "/me/teacher/tests", body); code != http.StatusBadRequest || !strings.Contains(resp, `"`+field+`"`) {
			t.Fatalf("%s: ждали 400 с полем, получено %d %s", field, code, resp)
		}
	}
}

func TestBR048_AttemptsBestScore(t *testing.T) {
	e := newTeacherEnv(t)
	id := b22CreateTest(t, e, `,"maxAttempts":2,"passPct":70`)
	st := e.studentToken(t)
	code, body := e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"answers":[1,1]}`)
	if code != http.StatusOK || !strings.Contains(body, `"scorePct":50`) || !strings.Contains(body, `"bestPct":50`) ||
		!strings.Contains(body, `"passed":false`) || !strings.Contains(body, `"attemptsLeft":1`) {
		t.Fatalf("первая попытка 50%%: %d %s", code, body)
	}
	code, body = e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"answers":[1,0]}`)
	if code != http.StatusOK || !strings.Contains(body, `"bestPct":100`) || !strings.Contains(body, `"passed":true`) || !strings.Contains(body, `"attemptsLeft":0`) {
		t.Fatalf("вторая попытка 100%%: %d %s", code, body)
	}
	if code, _ = e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"answers":[1,0]}`); code != http.StatusConflict {
		t.Fatalf("третья попытка — 409, получено %d", code)
	}
	if code, _ = e.call(st, http.MethodPost, "/me/tests/"+id+"/attempts", ""); code != http.StatusConflict {
		t.Fatalf("начать третью попытку — 409, получено %d", code)
	}
	var best, n int
	e.db.Raw(`SELECT score_pct FROM test_submissions WHERE test_id = ?`, id).Scan(&best)
	e.db.Raw(`SELECT count(*) FROM test_submissions WHERE test_id = ?`, id).Scan(&n)
	if best != 100 || n != 1 {
		t.Fatalf("в журнал — лучший результат одной строкой: best=%d rows=%d", best, n)
	}
	// лучший не затирается худшим: результат преподавателя — 100 и две попытки
	code, body = e.call(e.token(e.center, &e.tid), http.MethodGet, "/me/teacher/tests/"+id+"/results", "")
	if code != 200 || !strings.Contains(body, `"scorePct":100`) || !strings.Contains(body, `"attempts":2`) || !strings.Contains(body, `"passed":true`) {
		t.Fatalf("результаты преподавателя: %d %s", code, body)
	}
	if _, body = e.call(st, http.MethodGet, "/me/tests", ""); !strings.Contains(body, `"attemptsUsed":2`) || !strings.Contains(body, `"maxAttempts":2`) {
		t.Fatalf("список ученика: %s", body)
	}
}

func TestBR066_RandomDrawPerAttempt(t *testing.T) {
	e := newTeacherEnv(t)
	g := strconv.FormatInt(e.gid, 10)
	code, resp := e.call(e.token(e.center, &e.tid), http.MethodPost, "/me/teacher/tests",
		`{"groupId":`+g+`,"title":"Случайный","questions":`+b22Bank+`,"drawCount":2,"maxAttempts":0}`)
	if code != 200 {
		t.Fatalf("тест со случайным набором: %d %s", code, resp)
	}
	var tst struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(resp), &tst)
	id := strconv.FormatInt(tst.ID, 10)
	st := e.studentToken(t)
	if code, body := e.call(st, http.MethodGet, "/me/tests/"+id, ""); code != 200 || !strings.Contains(body, `"questions":[]`) || !strings.Contains(body, `"attempt":null`) {
		t.Fatalf("до начала попытки вопросов нет: %d %s", code, body)
	}
	if code, body := e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"answers":[0,0]}`); code != http.StatusBadRequest || !strings.Contains(body, `"attemptId"`) {
		t.Fatalf("без attemptId — 400: %d %s", code, body)
	}
	type attempt struct {
		ID        int64 `json:"id"`
		Questions []struct {
			Text    string   `json:"text"`
			Correct *int     `json:"correct"`
			Options []string `json:"options"`
		} `json:"questions"`
	}
	start := func() attempt {
		t.Helper()
		code, body := e.call(st, http.MethodPost, "/me/tests/"+id+"/attempts", "")
		if code != 200 || strings.Contains(body, `"correct"`) {
			t.Fatalf("начало попытки (без эталонов): %d %s", code, body)
		}
		var a attempt
		decodeBody(t, []byte(body), &a)
		return a
	}
	a1 := start()
	if len(a1.Questions) != 2 {
		t.Fatalf("в попытке 2 вопроса из 4: %+v", a1)
	}
	if again := start(); again.ID != a1.ID || again.Questions[0].Text != a1.Questions[0].Text {
		t.Fatalf("незавершённая попытка продолжается с тем же набором: %+v vs %+v", again, a1)
	}
	if _, body := e.call(st, http.MethodGet, "/me/tests/"+id, ""); !strings.Contains(body, `"attempt":{"id":`+strconv.FormatInt(a1.ID, 10)) {
		t.Fatalf("незавершённая попытка в карточке теста: %s", body)
	}
	// ответы на выданные вопросы: верный вариант у вопроса «1+1» — 1, у остальных — 0
	ans := make([]string, 0, 2)
	for _, q := range a1.Questions {
		if q.Text == "1+1" {
			ans = append(ans, "1")
		} else {
			ans = append(ans, "0")
		}
	}
	a := strconv.FormatInt(a1.ID, 10)
	if code, body := e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"attemptId":`+a+`,"answers":[`+strings.Join(ans, ",")+`]}`); code != 200 || !strings.Contains(body, `"scorePct":100`) || !strings.Contains(body, `"attemptsLeft":null`) {
		t.Fatalf("сдача попытки по её вопросам: %d %s", code, body)
	}
	if code, _ := e.call(st, http.MethodPost, "/me/tests/"+id+"/submit", `{"attemptId":`+a+`,"answers":[0,0]}`); code != http.StatusConflict {
		t.Fatalf("повторная сдача той же попытки — 409, получено %d", code)
	}
	if a2 := start(); a2.ID == a1.ID {
		t.Fatal("следующая попытка — новая")
	}
}

func TestBR048_OpensAtDeadlineAndSettings(t *testing.T) {
	e := newTeacherEnv(t)
	id := b22CreateTest(t, e, `,"opensAt":"`+b22Date(1)+`"`)
	st := e.studentToken(t)
	if _, body := e.call(st, http.MethodGet, "/me/tests", ""); strings.Contains(body, "Тест B22") {
		t.Fatalf("до даты открытия тест не виден: %s", body)
	}
	if code, _ := e.call(st, http.MethodGet, "/me/tests/"+id, ""); code != http.StatusNotFound {
		t.Fatalf("до даты открытия — 404, получено %d", code)
	}
	teacher := e.token(e.center, &e.tid)
	past := time.Now().Add(-time.Hour).UTC().Format(time.RFC3339)
	if code, body := e.call(teacher, http.MethodPatch, "/me/teacher/tests/"+id+"/settings", `{"opensAt":null,"deadline":"`+past+`","maxAttempts":3,"passPct":null}`); code != 200 ||
		!strings.Contains(body, `"maxAttempts":3`) || !strings.Contains(body, `"opensAt":null`) {
		t.Fatalf("настройки выдачи: %d %s", code, body)
	}
	if _, body := e.call(st, http.MethodGet, "/me/tests", ""); !strings.Contains(body, "Тест B22") {
		t.Fatalf("после снятия даты тест виден: %s", body)
	}
	if code, _ := e.call(st, http.MethodPost, "/me/tests/"+id+"/attempts", ""); code != http.StatusConflict {
		t.Fatalf("после срока попытку не начать — 409, получено %d", code)
	}
	other := e.token(e.center, &e.other)
	if code, _ := e.call(other, http.MethodPatch, "/me/teacher/tests/"+id+"/settings", `{"maxAttempts":1}`); code != http.StatusNotFound {
		t.Fatalf("чужой тест — 404, получено %d", code)
	}
}

func TestBR066_CourseQuizIssueCopy(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	content := `{"modules":[{"id":1,"title":"М","lessons":[{"id":2,"title":"У","materials":[
		{"id":3,"type":"test","name":"Тест по теме","size":""},{"id":4,"type":"plan","name":"Конспект","size":""}]}]}]}`
	var course int64
	e.db.Raw(`INSERT INTO courses (title, direction, status, owner_center_id, owner_staff_id, content, content_seq)
		VALUES ('Личный', 'Математика', 'private', ?, ?, ?::jsonb, 5) RETURNING id`, e.center, e.tid, content).Scan(&course)
	cid := strconv.FormatInt(course, 10)
	quiz := "/courses/" + cid + "/materials/3/quiz"
	if code, body := e.call(teacher, http.MethodPut, quiz, `{"questions":`+b22Bank+`,"drawCount":5}`); code != http.StatusBadRequest || !strings.Contains(body, `"drawCount"`) {
		t.Fatalf("набор больше банка — 400: %d %s", code, body)
	}
	if code, body := e.call(teacher, http.MethodPut, "/courses/"+cid+"/materials/4/quiz", `{"questions":`+b22Bank+`}`); code != http.StatusBadRequest {
		t.Fatalf("банк только у теста — 400: %d %s", code, body)
	}
	if code, body := e.call(teacher, http.MethodPut, quiz, `{"questions":`+b22Bank+`,"drawCount":2}`); code != 200 || !strings.Contains(body, `"size":"4 вопроса"`) {
		t.Fatalf("банк теста курса: %d %s", code, body)
	}
	g := strconv.FormatInt(e.gid, 10)
	issue := gp(e.gid) + "/tests/from-course"
	if code, _ := e.call(teacher, http.MethodPost, issue, `{"materialId":3}`); code != http.StatusNotFound {
		t.Fatalf("курс не прикреплён — 404, получено %d", code)
	}
	e.db.Exec(`UPDATE groups SET course_id = ? WHERE id = ?`, course, e.gid)
	code, body := e.call(teacher, http.MethodPost, issue, `{"materialId":3,"maxAttempts":2,"passPct":60,"opensAt":"`+b22Date(0)+`"}`)
	if code != 200 || !strings.Contains(body, `"title":"Тест по теме"`) || !strings.Contains(body, `"drawCount":2`) ||
		!strings.Contains(body, `"sourceCourseId":`+cid) || !strings.Contains(body, `"sourceMaterialId":3`) || !strings.Contains(body, `"groupId":`+g) {
		t.Fatalf("выдача теста курса: %d %s", code, body)
	}
	var issued struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &issued)
	var audits int64
	e.db.Raw(`SELECT count(*) FROM audit_log WHERE action = 'test.issued'`).Scan(&audits)
	if audits != 1 {
		t.Fatalf("аудит выдачи: %d", audits)
	}
	// правка банка в курсе не меняет выданный тест
	e.call(teacher, http.MethodPut, quiz, `{"questions":[{"type":"single","text":"Новый","options":["a","b"],"correct":0}],"drawCount":null}`)
	var n int
	e.db.Raw(`SELECT jsonb_array_length(questions) FROM tests WHERE id = ?`, issued.ID).Scan(&n)
	if n != 4 {
		t.Fatalf("выданный тест — копия: вопросов %d, ждали 4", n)
	}
	if code, _ := e.call(teacher, http.MethodPost, issue, `{"materialId":4}`); code != http.StatusNotFound {
		t.Fatalf("не тест — 404, получено %d", code)
	}
	if code, _ := e.call(e.token(e.center, &e.other), http.MethodPost, issue, `{"materialId":3}`); code != http.StatusNotFound {
		t.Fatalf("чужая группа — 404, получено %d", code)
	}
}

// Сдача, записанная до появления попыток (сидер, прежние данные), считается использованной попыткой (BR-048).
func TestBR048_LegacySubmissionCountsAsAttempt(t *testing.T) {
	e := newTeacherEnv(t)
	id := b22CreateTest(t, e, "")
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	e.db.Exec(`INSERT INTO test_submissions (test_id, student_id, answers, score_pct) VALUES (?, ?, '[]', 40)`, id, sid)
	st := e.studentToken(t)
	if code, _ := e.call(st, http.MethodPost, "/me/tests/"+id+"/attempts", ""); code != http.StatusConflict {
		t.Fatalf("прежняя сдача расходует единственную попытку — 409, получено %d", code)
	}
	if _, body := e.call(st, http.MethodGet, "/me/tests", ""); !strings.Contains(body, `"attemptsUsed":1`) {
		t.Fatalf("попыток использовано 1: %s", body)
	}
}
