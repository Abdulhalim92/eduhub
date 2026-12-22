package integration_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/journal"
)

func (e *teacherEnv) callKey(tok, method, path, body, key string) (int, string) {
	e.t.Helper()
	w := httptest.NewRecorder()
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+tok)
	req.Header.Set("Content-Type", "application/json")
	if key != "" {
		req.Header.Set("Idempotency-Key", key)
	}
	e.engine.ServeHTTP(w, req)
	return w.Code, w.Body.String()
}

func (e *teacherEnv) student() int64 {
	var id int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&id)
	return id
}

func (e *teacherEnv) setBudget(amount int) {
	e.t.Helper()
	if _, err := newJournal(e.db).SetBudget(context.Background(), e.center, e.gid, journal.BudgetRequest{Period: "week", Amount: amount}); err != nil {
		e.t.Fatal(err)
	}
}

func (e *teacherEnv) grantBody(amount int) string {
	return `{"studentId":` + strconv.FormatInt(e.student(), 10) + `,"amount":` + strconv.Itoa(amount) + `,"reason":"активность на уроке"}`
}

func (e *teacherEnv) grantState() (grants, audits, lots int64) {
	grants = countOf(e.t, e.db, "SELECT count(*) FROM point_grants WHERE center_id = ?", e.center)
	audits = countOf(e.t, e.db, "SELECT count(*) FROM audit_log WHERE action = 'coin.granted'")
	lots = countOf(e.t, e.db, "SELECT count(*) FROM point_lots WHERE center_id = ?", e.center)
	return
}

func TestTeacherPointsBudgetAndOwnership(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	foreign := e.token(e.center, &e.other)
	e.setBudget(100)
	pts := gp(e.gid) + "/points"

	if code, body := e.call(own, "GET", gp(e.gid)+"/point-budget", ""); code != 200 || !strings.Contains(body, `"remaining":100`) {
		t.Fatalf("бюджет: %d %s", code, body)
	}
	if code, body := e.call(own, "POST", pts, e.grantBody(60)); code != 200 {
		t.Fatalf("в пределах бюджета: %d %s", code, body)
	}
	if code, body := e.call(own, "POST", pts, e.grantBody(50)); code != 422 && code != 400 {
		t.Fatalf("сверх бюджета должно отказать: %d %s", code, body)
	}
	if code, _ := e.call(foreign, "POST", pts, e.grantBody(5)); code != 404 {
		t.Fatalf("чужая группа: %d", code)
	}
	if code, _ := e.call(foreign, "GET", gp(e.gid)+"/point-budget", ""); code != 404 {
		t.Fatalf("бюджет чужой группы: %d", code)
	}
	if code, _ := e.call(e.token(e.center, nil), "POST", pts, e.grantBody(5)); code != 403 {
		t.Fatalf("без StaffID: %d", code)
	}
}

func TestTeacherPointsIdempotentReplay(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	e.setBudget(100)
	pts := gp(e.gid) + "/points"

	c1, b1 := e.callKey(own, "POST", pts, e.grantBody(30), "k-1")
	g1, a1, l1 := e.grantState()
	c2, b2 := e.callKey(own, "POST", pts, e.grantBody(30), "k-1")
	g2, a2, l2 := e.grantState()
	if c1 != 200 || c2 != 200 || b1 != b2 {
		t.Fatalf("ответы отличаются: %d %s / %d %s", c1, b1, c2, b2)
	}
	if g1 != 1 || a1 != 1 || l1 != 1 || g1 != g2 || a1 != a2 || l1 != l2 {
		t.Fatalf("повтор изменил состояние: grants %d→%d audit %d→%d lots %d→%d", g1, g2, a1, a2, l1, l2)
	}
	if coin := studentCoin(t, e.db, e.student()); coin != 30 {
		t.Fatalf("coin = %d, want 30", coin)
	}
}

func TestTeacherPointsIdempotentConcurrent(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	e.setBudget(1000)
	pts := gp(e.gid) + "/points"
	body := e.grantBody(20)

	const n = 6
	var wg sync.WaitGroup
	codes := make([]int, n)
	for i := 0; i < n; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			codes[i], _ = e.callKey(own, "POST", pts, body, "k-par")
		}(i)
	}
	wg.Wait()
	for i, c := range codes {
		if c != 200 && c != http.StatusConflict {
			t.Errorf("запрос %d: %d", i, c)
		}
	}
	if g, a, l := e.grantState(); g != 1 || a != 1 || l != 1 {
		t.Fatalf("ожидалось одно начисление: grants %d audit %d lots %d", g, a, l)
	}
}

func TestTeacherPointsNoKeyAsBefore(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	e.setBudget(100)
	pts := gp(e.gid) + "/points"
	for i := 0; i < 2; i++ {
		if code, body := e.call(own, "POST", pts, e.grantBody(10)); code != 200 {
			t.Fatalf("без ключа: %d %s", code, body)
		}
	}
	if g, _, _ := e.grantState(); g != 2 {
		t.Fatalf("без ключа ожидалось 2 начисления, got %d", g)
	}
}

func TestAdminPointsIdempotent(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newJournal(db)
	ctx := context.Background()
	if _, err := svc.SetBudget(ctx, center, gid, journal.BudgetRequest{Period: "week", Amount: 100}); err != nil {
		t.Fatal(err)
	}
	req := journal.GrantPointsRequest{StudentID: students[0], Amount: 40, Reason: "активность на уроке"}
	r1, err := svc.GrantPoints(ctx, actor(), center, gid, req, "adm-1")
	if err != nil {
		t.Fatal(err)
	}
	r2, err := svc.GrantPoints(ctx, actor(), center, gid, req, "adm-1")
	if err != nil {
		t.Fatal(err)
	}
	if r1 != r2 {
		t.Fatalf("ответ повтора отличается: %+v vs %+v", r1, r2)
	}
	if n := countOf(t, db, "SELECT count(*) FROM point_grants WHERE center_id = ?", center); n != 1 {
		t.Fatalf("grants = %d", n)
	}
	if n := countOf(t, db, "SELECT count(*) FROM audit_log WHERE action = 'coin.granted'"); n != 1 {
		t.Fatalf("audit = %d", n)
	}
}

const testBody = `"title":"Контрольная","questions":[{"text":"2+2?","options":["3","4"],"correct":1}]`

func TestTeacherTests(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	foreign := e.token(e.center, &e.other)
	g := strconv.FormatInt(e.gid, 10)

	code, body := e.call(own, "POST", "/me/teacher/tests", `{"groupId":`+g+`,`+testBody+`}`)
	if code != 200 {
		t.Fatalf("тест в своей группе: %d %s", code, body)
	}
	var resp journal.TestDTO
	if err := json.Unmarshal([]byte(body), &resp); err != nil || resp.ID == 0 {
		t.Fatalf("разбор ответа: %v %s", err, body)
	}
	tp := "/me/teacher/tests/" + strconv.FormatInt(resp.ID, 10)
	if code, _ := e.call(own, "GET", tp, ""); code != 200 {
		t.Fatalf("свой тест: %d", code)
	}
	if code, _ := e.call(foreign, "GET", tp, ""); code != 404 {
		t.Fatalf("чужой тест: %d", code)
	}
	if code, _ := e.call(foreign, "POST", "/me/teacher/tests", `{"groupId":`+g+`,`+testBody+`}`); code != 404 {
		t.Fatalf("тест в чужой группе: %d", code)
	}
	l := strconv.FormatInt(e.lesson, 10)
	if code, body := e.call(own, "POST", "/me/teacher/tests", `{"lessonId":`+l+`,`+testBody+`}`); code != 200 {
		t.Fatalf("тест на своём занятии: %d %s", code, body)
	}
	if code, _ := e.call(foreign, "POST", "/me/teacher/tests", `{"lessonId":`+l+`,`+testBody+`}`); code != 404 {
		t.Fatalf("тест на чужом занятии: %d", code)
	}
	if code, _ := e.call(own, "POST", "/me/teacher/tests", `{`+testBody+`}`); code != 400 && code != 422 {
		t.Fatalf("без группы и занятия: %d", code)
	}
	if code, _ := e.call(e.token(e.center, nil), "GET", tp, ""); code != 403 {
		t.Fatalf("без StaffID: %d", code)
	}
}
