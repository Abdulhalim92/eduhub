package integration_test

import (
	"context"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/achievements"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// B11 (LRN-PRN-050, BR-052): достижения по итогам месяца в группе — автоматически, при равенстве всем,
// без данных — не выдаются; видят ученик, его родители и преподаватель группы.

const b11Period = "2026-01"

type b11Env struct {
	t        *testing.T
	db       *gorm.DB
	svc      *achievements.Service
	center   int64
	gid      int64
	tid      int64
	students []int64
}

func newB11Env(t *testing.T) *b11Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, tid, students := journalGroup(t, db)
	return &b11Env{t: t, db: db, svc: achievements.NewService(achievements.NewRepository(db), identity.NewRepository(db)), center: center, gid: gid, tid: tid, students: students}
}

func (e *b11Env) exec(q string, a ...any) {
	e.t.Helper()
	if err := e.db.Exec(q, a...).Error; err != nil {
		e.t.Fatalf("%s: %v", q, err)
	}
}

func (e *b11Env) id(q string, a ...any) int64 {
	e.t.Helper()
	var v int64
	if err := e.db.Raw(q, a...).Scan(&v).Error; err != nil {
		e.t.Fatalf("%s: %v", q, err)
	}
	return v
}

// lesson — проведённое занятие группы на дату с отметками {ученик: статус, оценка}.
func (e *b11Env) lesson(date string, marks map[int64][2]any) {
	e.t.Helper()
	lid := e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status) VALUES (?, ?, ?, ?, '09:00', 60, 'conducted') RETURNING id`,
		e.center, e.gid, e.tid, date)
	for sid, m := range marks {
		e.exec(`INSERT INTO attendance (lesson_id, student_id, status, grade) VALUES (?, ?, ?, ?)`, lid, sid, m[0], m[1])
	}
}

func (e *b11Env) testResult(isExam bool, graded string, scores map[int64]int) {
	e.t.Helper()
	tid := e.id(`INSERT INTO tests (center_id, group_id, title, questions, is_exam) VALUES (?, ?, 'Тест', '[]', ?) RETURNING id`, e.center, e.gid, isExam)
	for sid, pct := range scores {
		e.exec(`INSERT INTO test_submissions (test_id, student_id, answers, score_pct, graded_at) VALUES (?, ?, '[]', ?, ?)`, tid, sid, pct, graded)
	}
}

func (e *b11Env) compute() int {
	e.t.Helper()
	n, err := e.svc.ComputeCenter(context.Background(), e.center, b11Period)
	if err != nil {
		e.t.Fatalf("расчёт достижений: %v", err)
	}
	return n
}

func (e *b11Env) has(student int64, kind string) bool {
	return e.id(`SELECT count(*) FROM student_achievements WHERE student_id = ? AND kind = ? AND period = ?`, student, kind, b11Period) > 0
}

func TestBR052_BestGradeTieAwardsAll(t *testing.T) {
	e := newB11Env(t)
	e.lesson("2026-01-05", map[int64][2]any{e.students[0]: {"present", 5}, e.students[1]: {"present", 5}})
	e.compute()
	if !e.has(e.students[0], achievements.KindBestGrade) || !e.has(e.students[1], achievements.KindBestGrade) {
		t.Fatal("при равенстве «Лучший в группе» получают оба")
	}
}

func TestBR052_BestTestsAndExams(t *testing.T) {
	e := newB11Env(t)
	e.testResult(false, "2026-01-10T10:00:00Z", map[int64]int{e.students[0]: 90, e.students[1]: 70})
	e.testResult(true, "2026-01-20T10:00:00Z", map[int64]int{e.students[1]: 100})
	e.testResult(false, "2026-02-03T10:00:00Z", map[int64]int{e.students[1]: 100}) // другой месяц — не учитывается
	e.compute()
	if !e.has(e.students[0], achievements.KindBestTests) || e.has(e.students[1], achievements.KindBestTests) {
		t.Fatal("«Лучший по тестам»: средний процент за месяц (90 против 85)")
	}
	if !e.has(e.students[1], achievements.KindBestExams) || e.has(e.students[0], achievements.KindBestExams) {
		t.Fatal("«Лучший на экзаменах» — только по тестам с пометкой «Экзамен»")
	}
}

func TestBR052_NoDataNoAward(t *testing.T) {
	e := newB11Env(t)
	e.lesson("2026-01-05", map[int64][2]any{e.students[0]: {"present", nil}, e.students[1]: {"present", nil}})
	e.compute()
	for _, kind := range []string{achievements.KindBestGrade, achievements.KindBestTests, achievements.KindBestExams, achievements.KindBestHomework} {
		if e.has(e.students[0], kind) || e.has(e.students[1], kind) {
			t.Fatalf("%s без данных не выдаётся", kind)
		}
	}
}

func TestBR052_NoAbsences(t *testing.T) {
	e := newB11Env(t)
	e.lesson("2026-01-05", map[int64][2]any{e.students[0]: {"present", nil}, e.students[1]: {"excused", nil}})
	e.lesson("2026-01-07", map[int64][2]any{e.students[0]: {"late", nil}, e.students[1]: {"absent", nil}})
	e.compute()
	if !e.has(e.students[0], achievements.KindNoAbsences) || e.has(e.students[1], achievements.KindNoAbsences) {
		t.Fatal("«Без пропусков»: опоздание и уважительная причина не пропуск, пропуск без причины — пропуск")
	}
}

func TestBR052_BestHomework(t *testing.T) {
	e := newB11Env(t)
	deadline := "2026-01-12T18:00:00Z"
	h1 := e.id(`INSERT INTO homeworks (center_id, group_id, title, mode, deadline, created_at) VALUES (?, ?, 'ДЗ 1', 'online', ?, '2026-01-05') RETURNING id`, e.center, e.gid, deadline)
	h2 := e.id(`INSERT INTO homeworks (center_id, group_id, title, mode, created_at) VALUES (?, ?, 'ДЗ 2', 'teacher_mark', '2026-01-06') RETURNING id`, e.center, e.gid)
	e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, submitted_at) VALUES (?, ?, 'submitted', '2026-01-10')`, h1, e.students[0])
	e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, passed) VALUES (?, ?, 'marked', true)`, h2, e.students[0])
	e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, submitted_at) VALUES (?, ?, 'late', '2026-01-14')`, h1, e.students[1])
	e.compute()
	if !e.has(e.students[0], achievements.KindBestHomework) || e.has(e.students[1], achievements.KindBestHomework) {
		t.Fatal("«Лучший по домашним заданиям» — наибольшая доля сданных вовремя")
	}
}

func TestBR052_RerunIdempotent(t *testing.T) {
	e := newB11Env(t)
	e.lesson("2026-01-05", map[int64][2]any{e.students[0]: {"present", 5}, e.students[1]: {"present", 4}})
	first := e.compute()
	second := e.compute()
	total := e.id(`SELECT count(*) FROM student_achievements WHERE period = ?`, b11Period)
	if first == 0 || second != 0 || total != int64(first) {
		t.Fatalf("повторный расчёт не дублирует: первый %d, второй %d, всего %d", first, second, total)
	}
}

func TestBR052_Visibility(t *testing.T) {
	e := newB11Env(t)
	ctx := context.Background()
	e.lesson("2026-01-05", map[int64][2]any{e.students[0]: {"present", 5}, e.students[1]: {"present", 4}})
	e.compute()
	mine, err := e.svc.StudentAchievements(ctx, e.center, e.students[0])
	if err != nil || len(mine) == 0 || mine[0].Title == "" {
		t.Fatalf("достижения ученика: %+v %v", mine, err)
	}
	group, err := e.svc.GroupAchievements(ctx, e.center, e.tid, e.gid, b11Period)
	if err != nil || len(group) == 0 {
		t.Fatalf("преподаватель группы: %+v %v", group, err)
	}
	if _, err := e.svc.GroupAchievements(ctx, e.center, e.tid+999, e.gid, b11Period); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой преподаватель: %v", err)
	}
	acc := e.id(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99294"+time.Now().Format("150405.000000")[7:])
	e.exec(`INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, e.students[0], acc)
	if kids, err := e.svc.ChildAchievements(ctx, acc, e.students[0]); err != nil || len(kids) != len(mine) {
		t.Fatalf("родитель видит достижения ребёнка: %+v %v", kids, err)
	}
	if _, err := e.svc.ChildAchievements(ctx, acc, e.students[1]); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: %v", err)
	}
}

// BR-052 через HTTP: преподаватель группы получает достижения, ученик — свои.
func TestBR052_AchievementsHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	if err := e.db.Exec(`INSERT INTO student_achievements (center_id, group_id, student_id, kind, period, value) VALUES (?, ?, ?, 'best_grade', '2026-01', 5)`, e.center, e.gid, sid).Error; err != nil {
		t.Fatal(err)
	}
	code, body := e.call(e.token(e.center, &e.tid), http.MethodGet, gp(e.gid)+"/achievements?period=2026-01", "")
	if code != http.StatusOK || !strings.Contains(body, "Лучший в группе") {
		t.Fatalf("преподаватель: %d %s", code, body)
	}
	student, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000097", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	if code, body = e.call(student, http.MethodGet, "/me/achievements", ""); code != http.StatusOK || !strings.Contains(body, `"kind":"best_grade"`) {
		t.Fatalf("ученик: %d %s", code, body)
	}
}
