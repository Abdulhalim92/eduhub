package main

import (
	"bytes"
	"context"
	"io"
	"strings"
	"sync"
	"testing"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
)

// memStore — хранилище в памяти: проверяет, что сидер кладёт каждый файл.
type memStore struct {
	mu      sync.Mutex
	objects map[string][]byte
	bucket  bool
}

func (m *memStore) EnsureBucket(context.Context) error { m.bucket = true; return nil }

func (m *memStore) Put(_ context.Context, key string, r io.Reader, size int64, _ string) error {
	b, err := io.ReadAll(r)
	if err != nil {
		return err
	}
	if int64(len(b)) != size {
		return io.ErrShortWrite
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	m.objects[key] = bytes.Clone(b)
	return nil
}

func TestMobileStudentNames(t *testing.T) {
	// Тот же алгоритм, что SeedPeople.student в mobile/: чётный индекс — мальчик, нечётный — девочка.
	if got := mobileStudentName(0, 10); got != "Мухаммад Каримов" {
		t.Fatalf("имя 0: %q", got)
	}
	if got := mobileStudentName(1, 10); !strings.HasSuffix(got, "а") {
		t.Fatalf("женская фамилия: %q", got)
	}
}

func TestMobileQuestionsConvert(t *testing.T) {
	qs := mobileQuestions([]mq{
		{kind: "single", text: "a", options: []string{"x", "y"}, correct: []int{1}},
		{kind: "multi", text: "b", options: []string{"x", "y", "z"}, correct: []int{0, 2}},
		{kind: "bool", text: "c", truth: false},
		{kind: "short", text: "d", answers: []string{"print"}},
		{kind: "match", text: "e"},
		{kind: "essay", text: "f"},
	})
	if len(qs) != 4 {
		t.Fatalf("вопросов %d, нужно 4 (сопоставление и эссе пропускаются, BR-048)", len(qs))
	}
	if qs[2].Type != "single" || qs[2].Options[qs[2].Correct] != "Неверно" {
		t.Fatalf("верно/неверно → single: %+v", qs[2])
	}
	if qs[1].Type != "multi" || len(qs[1].CorrectMulti) != 2 || qs[3].Type != "short" {
		t.Fatalf("типы: %+v", qs)
	}
}

func TestSeedMobileWorld(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	baseSeed(t, db)
	cfg := config.Config{Env: "dev", BcryptCost: bcrypt.MinCost}
	if err := seedDemo(ctx, db, cfg); err != nil {
		t.Fatal(err)
	}
	store := &memStore{objects: map[string][]byte{}}
	if err := seedMobileWorld(ctx, db, cfg, store); err != nil {
		t.Fatal(err)
	}
	if !store.bucket || len(store.objects) != len(mediaAssets) {
		t.Fatalf("в хранилище %d объектов из %d (бакет %v)", len(store.objects), len(mediaAssets), store.bucket)
	}
	tid := count(t, db, "SELECT owner_id FROM access_credentials WHERE owner_kind = 'staff' AND login = 'demo_teacher'")
	if n := count(t, db, "SELECT count(*) FROM groups WHERE teacher_id = ? AND name = 'Python Junior A2'", tid); n != 1 {
		t.Fatalf("группы mobile у преподавателя: %d", n)
	}
	// Замены — настоящие (CTR-SCH-010): группа другого преподавателя, demo_teacher ведёт её на период по исключению
	// расписания; занятия периода проведены им и начислены ему как замена, раньше — основным преподавателем.
	for _, name := range []string{"Web Frontend Start", "English B1"} {
		gid := count(t, db, "SELECT id FROM groups WHERE center_id = 1 AND name = ?", name)
		if gid == 0 || count(t, db, "SELECT count(*) FROM groups WHERE id = ? AND teacher_id <> ?", gid, tid) != 1 {
			t.Fatalf("%s: группа другого преподавателя", name)
		}
		if count(t, db, `SELECT count(*) FROM schedule_exceptions WHERE group_id = ? AND kind = 'substitute' AND substitute_teacher_id = ?
			AND date <= CURRENT_DATE AND date_to >= CURRENT_DATE`, gid, tid) != 1 {
			t.Fatalf("%s: нет замены на сегодня", name)
		}
		if count(t, db, "SELECT count(*) FROM lessons WHERE group_id = ? AND status = 'conducted' AND teacher_id = ?", gid, tid) == 0 ||
			count(t, db, "SELECT count(*) FROM lessons WHERE group_id = ? AND status = 'conducted' AND teacher_id <> ?", gid, tid) == 0 {
			t.Fatalf("%s: занятия и замены, и основного преподавателя", name)
		}
		if n := count(t, db, `SELECT count(*) FROM salary_accruals a JOIN lessons l ON l.id = a.lesson_id
			WHERE l.group_id = ? AND a.teacher_id = ? AND l.teacher_id <> ?`, gid, tid, tid); n != 0 {
			t.Fatalf("%s: начислено за чужие занятия: %d", name, n)
		}
	}
	if n := count(t, db, "SELECT count(*) FROM groups WHERE name LIKE '%(Замена)%'"); n != 0 {
		t.Fatalf("«(Замена)» в названии группы: %d", n)
	}
	if n := count(t, db, "SELECT count(*) FROM courses WHERE cover_file_id IS NOT NULL AND owner_center_id = 1"); n != int64(len(mobileCourses)) {
		t.Fatalf("курсов с обложкой %d, нужно %d", n, len(mobileCourses))
	}
	if n := count(t, db, "SELECT count(*) FROM courses WHERE owner_staff_id = ? AND tests > 0", tid); n == 0 {
		t.Fatal("в личных курсах нет тестов в программе")
	}
	if n := count(t, db, "SELECT count(*) FROM rewards WHERE center_id = 1 AND image_file_id IS NOT NULL"); n < 4 {
		t.Fatalf("наград с картинкой %d", n)
	}
	if n := count(t, db, `SELECT count(*) FROM files f WHERE f.center_id = 1 AND f.status = 'uploaded' AND f.storage_key LIKE 'demo/%'`); n != int64(len(mediaAssets)) {
		t.Fatalf("файлов демо %d", n)
	}
	for _, q := range []string{
		"SELECT count(*) FROM lessons l JOIN groups g ON g.id = l.group_id WHERE g.name = 'Python Junior A2' AND l.status = 'conducted' AND l.topic <> ''",
		"SELECT count(*) FROM attendance a JOIN lessons l ON l.id = a.lesson_id JOIN groups g ON g.id = l.group_id WHERE g.name = 'Python Kids' AND a.grade BETWEEN 3 AND 5",
		"SELECT count(*) FROM tests t JOIN groups g ON g.id = t.group_id WHERE g.name = 'Python Junior A2'",
		"SELECT count(*) FROM homework_submissions s JOIN homeworks h ON h.id = s.homework_id JOIN groups g ON g.id = h.group_id WHERE g.name = 'English A1–A2'",
		"SELECT count(*) FROM lesson_stories s JOIN groups g ON g.id = s.group_id WHERE g.name = 'Робототехника Arduino'",
		"SELECT count(*) FROM salary_schemes s JOIN groups g ON g.id = s.group_id WHERE g.name = 'Алгебра 9-класс Профи'",
		"SELECT count(*) FROM student_guardians sg JOIN students s ON s.id = sg.student_id JOIN groups g ON g.id = s.group_id WHERE g.name = 'Web Frontend Start'",
		"SELECT count(*) FROM group_point_budgets b JOIN groups g ON g.id = b.group_id WHERE g.name = 'Python Junior A2' AND b.period = 'week' AND b.amount = 400",
	} {
		if count(t, db, q) == 0 {
			t.Fatalf("пусто: %s", q)
		}
	}
	months := count(t, db, "SELECT count(DISTINCT date_trunc('month', at)) FROM salary_accruals WHERE teacher_id = ?", tid)
	if months < 6 {
		t.Fatalf("начисления зарплаты за %d мес., нужно 6", months)
	}
	if n := count(t, db, "SELECT count(*) FROM dialogs d JOIN accounts a ON a.id IN (d.account_a, d.account_b) WHERE a.display_name LIKE '%(родитель)%'"); n == 0 {
		t.Fatal("нет чатов преподавателя с родителями групп mobile")
	}

	tables := append(append([]string{}, demoTables...), "courses", "files", "rewards", "homeworks", "homework_submissions", "lesson_stories", "dialogs", "messages")
	before := map[string]int64{}
	for _, tb := range tables {
		before[tb] = count(t, db, "SELECT count(*) FROM "+tb)
	}
	if err := seedMobileWorld(ctx, db, cfg, store); err != nil {
		t.Fatal(err)
	}
	for _, tb := range tables {
		if after := count(t, db, "SELECT count(*) FROM "+tb); after != before[tb] {
			t.Fatalf("повторный запуск изменил %s: %d -> %d", tb, before[tb], after)
		}
	}
}
