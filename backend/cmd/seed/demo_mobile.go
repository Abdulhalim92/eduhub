// Демо-мир преподавателя из моков мобильного приложения: обложки курсов и картинки наград в хранилище центра 1
// (ADR 0019), 13 курсов с программой и тестами, 7 групп с учениками и родителями, история занятий за полгода,
// зарплата, ДЗ, истории уроков и чаты с родителями. Дополняет seedDemo: прежние группы и учётки не меняются.
// Идемпотентно: файлы — по ключу хранилища, награды — по названию, остальное — один раз (по наличию групп mobile).

package main

import (
	"bytes"
	"context"
	"embed"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"path"
	"sort"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

//go:embed assets/*.jpg assets/*.png
var mediaFS embed.FS

// mediaAssets — имена встроенных картинок (обложки cover_*, награды reward_*).
var mediaAssets = func() []string {
	entries, err := mediaFS.ReadDir("assets")
	if err != nil {
		panic(err)
	}
	var out []string
	for _, e := range entries {
		out = append(out, e.Name())
	}
	sort.Strings(out)
	return out
}()

// mediaStore — хранилище, в которое сидер кладёт картинки (filestore.S3Storage); nil — только записи files.
type mediaStore interface {
	EnsureBucket(ctx context.Context) error
	Put(ctx context.Context, key string, r io.Reader, size int64, contentType string) error
}

const mobileMarkerGroup = "Python Junior A2"

// mobileMainTeacherPhone — телефон основного преподавателя групп с заменой.
const mobileMainTeacherPhone = "+992900000031"

func mediaKey(name string) string {
	if strings.HasPrefix(name, "reward_") {
		return "demo/rewards/" + name
	}
	return "demo/covers/" + name
}

func mediaContentType(name string) string {
	if path.Ext(name) == ".png" {
		return "image/png"
	}
	return "image/jpeg"
}

// uploadMedia кладёт картинки в хранилище. Повтор перезаписывает те же ключи тем же содержимым.
func uploadMedia(ctx context.Context, store mediaStore) error {
	if err := store.EnsureBucket(ctx); err != nil {
		return fmt.Errorf("media: bucket: %w", err)
	}
	for _, name := range mediaAssets {
		b, err := mediaFS.ReadFile("assets/" + name)
		if err != nil {
			return err
		}
		if err := store.Put(ctx, mediaKey(name), bytes.NewReader(b), int64(len(b)), mediaContentType(name)); err != nil {
			return fmt.Errorf("media: put %s: %w", name, err)
		}
	}
	return nil
}

func seedMobileWorld(ctx context.Context, db *gorm.DB, cfg config.Config, store mediaStore) error {
	if cfg.IsProd() {
		return nil
	}
	if store != nil {
		if err := uploadMedia(ctx, store); err != nil {
			return err
		}
	} else {
		slog.Info("demo media: storage not configured, files recorded without upload")
	}
	now := time.Now().UTC()
	loc := now.In(tjt)
	err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		e := &demoEnv{ctx: ctx, tx: tx, now: now, accounts: map[string]int64{}, shifts: map[string]int64{},
			today: time.Date(loc.Year(), loc.Month(), loc.Day(), 0, 0, 0, 0, time.UTC)}
		e.teacherID = e.id(`SELECT COALESCE(max(owner_id), 0) FROM access_credentials WHERE owner_kind = 'staff' AND login = 'demo_teacher'`)
		if e.err != nil || e.teacherID == 0 {
			return e.err
		}
		e.accounts[demoTeacherPhone] = e.id(`SELECT COALESCE(account_id, 0) FROM staff WHERE id = ?`, e.teacherID)
		files := e.mediaFiles()
		e.mobileRewardsBuild(files)
		if e.id(`SELECT count(*) FROM groups WHERE center_id = ? AND name = ?`, demoCenterID, mobileMarkerGroup) > 0 {
			return e.err
		}
		courses := e.mobileCoursesBuild(files)
		for gi := range mobileGroups {
			e.mobileGroupBuild(gi, courses)
		}
		e.mobileSalaryEntries()
		e.mobilePayouts()
		return e.err
	})
	if err != nil {
		return fmt.Errorf("seed mobile world: %w", err)
	}
	slog.Info("demo mobile world seeded", "centerId", demoCenterID)
	return nil
}

// mobileMainTeacher — основной преподаватель групп с заменой: свой преподаватель центра без других групп,
// поэтому свободен в их время (BR-024). Повторный вызов возвращает того же.
func (e *demoEnv) mobileMainTeacher() int64 {
	if id := e.id(`SELECT COALESCE(max(id), 0) FROM staff WHERE center_id = ? AND phone = ?`, demoCenterID, mobileMainTeacherPhone); id > 0 || e.err != nil {
		return id
	}
	return e.id(`INSERT INTO staff (center_id, name, role, phone, status) VALUES (?, 'Фарход Назаров', 'teacher', ?, 'active') RETURNING id`,
		demoCenterID, mobileMainTeacherPhone)
}

// mediaFiles — записи files центра 1 для картинок; имя → id.
func (e *demoEnv) mediaFiles() map[string]int64 {
	out := map[string]int64{}
	for _, name := range mediaAssets {
		b, err := mediaFS.ReadFile("assets/" + name)
		if err != nil {
			e.err = err
			return out
		}
		key := mediaKey(name)
		kind := "cover"
		if strings.HasPrefix(name, "reward_") {
			kind = "reward"
		}
		e.exec(`INSERT INTO files (center_id, kind, content_type, size_bytes, storage_key, status) VALUES (?, ?, ?, ?, ?, 'uploaded')
			ON CONFLICT (storage_key) DO NOTHING`, demoCenterID, kind, mediaContentType(name), len(b), key)
		out[name] = e.id(`SELECT id FROM files WHERE storage_key = ?`, key)
	}
	return out
}

// mobileRewardsBuild — награды витрины mobile/ с картинками; прежним наградам без картинки — картинка по категории.
func (e *demoEnv) mobileRewardsBuild(files map[string]int64) {
	for _, r := range mobileRewards {
		e.exec(`INSERT INTO rewards (center_id, name, category, price, status, description, image_file_id, remaining)
			SELECT ?, ?, ?, ?, 'active', ?, ?, ? WHERE NOT EXISTS (SELECT 1 FROM rewards WHERE center_id = ? AND name = ?)`,
			demoCenterID, r.name, r.category, r.price, r.desc, files[r.image], r.stock, demoCenterID, r.name)
	}
	for cat, img := range rewardCategoryImage {
		e.exec(`UPDATE rewards SET image_file_id = ?, updated_at = now() WHERE center_id = ? AND category = ? AND image_file_id IS NULL`,
			files[img], demoCenterID, cat)
	}
}

// mobileProgram — программа курса: модули mobile/ → модули, материалы с типами бэкенда.
func mobileProgram(mods []mmod) (marketplace.Program, int64, int, int) {
	typ := map[string]string{"note": "plan", "quiz": "test"}
	var seq int64 = 1
	next := func() int64 { id := seq; seq++; return id }
	p := marketplace.Program{Modules: []marketplace.Module{}}
	lessons, tests := 0, 0
	for _, m := range mods {
		mod := marketplace.Module{ID: next(), Title: m.title, Lessons: []marketplace.Lesson{}}
		for _, l := range m.lessons {
			les := marketplace.Lesson{ID: next(), Title: l.title, Materials: []marketplace.Material{}}
			lessons++
			for _, mt := range l.mats {
				t := mt.typ
				if v, ok := typ[t]; ok {
					t = v
				}
				if t == "test" {
					tests++
				}
				size := ""
				if i := strings.Index(mt.meta, "· "); i >= 0 {
					size = strings.TrimSpace(mt.meta[i+len("· "):])
				}
				if t == "link" {
					size = ""
				}
				les.Materials = append(les.Materials, marketplace.Material{ID: next(), Type: t, Name: mt.name, Size: size})
			}
			mod.Lessons = append(mod.Lessons, les)
		}
		p.Modules = append(p.Modules, mod)
	}
	return p, seq, lessons, tests
}

// mobileCoursesBuild создаёт курсы; ключ курса → id.
func (e *demoEnv) mobileCoursesBuild(files map[string]int64) map[string]int64 {
	out := map[string]int64{}
	for _, c := range mobileCourses {
		prog, seq, lessons, tests := mobileProgram(c.modules)
		content, err := json.Marshal(prog)
		if err != nil {
			e.err = err
			return out
		}
		var staff any
		note := "Курс центра"
		if c.personal {
			staff, note = e.teacherID, "Личный курс преподавателя"
		}
		out[c.key] = e.id(`INSERT INTO courses (title, direction, description, note, status, owner_center_id, owner_staff_id, lessons, tests,
			content, content_seq, cover_file_id) VALUES (?, ?, ?, ?, 'private', ?, ?, ?, ?, ?::jsonb, ?, ?) RETURNING id`,
			c.title, c.direction, c.desc, note, demoCenterID, staff, lessons, tests, string(content), seq, files[c.cover])
		if c.allowed {
			e.exec(`INSERT INTO course_permissions (center_id, course_id, staff_id) VALUES (?, ?, ?)
				ON CONFLICT (center_id, course_id, staff_id) DO NOTHING`, demoCenterID, out[c.key], e.teacherID)
		}
	}
	return out
}

// mobileQuestions — вопросы mobile/ в формате журнала (BR-048): «верно/неверно» — один вариант из двух,
// сопоставление и развёрнутый ответ без автопроверки пропускаются.
func mobileQuestions(qs []mq) []journal.Question {
	var out []journal.Question
	for _, q := range qs {
		switch q.kind {
		case "single":
			out = append(out, journal.Question{Type: journal.QuestionSingle, Text: q.text, Options: q.options, Correct: q.correct[0]})
		case "multi":
			out = append(out, journal.Question{Type: journal.QuestionMulti, Text: q.text, Options: q.options, CorrectMulti: q.correct})
		case "bool":
			c := 1
			if q.truth {
				c = 0
			}
			out = append(out, journal.Question{Type: journal.QuestionSingle, Text: q.text, Options: []string{"Верно", "Неверно"}, Correct: c})
		case "short":
			out = append(out, journal.Question{Type: journal.QuestionShort, Text: q.text, Answers: q.answers})
		}
	}
	return out
}

// mobileStudentName — SeedPeople.student из mobile/.
func mobileStudentName(i, salt int) string {
	female := i%2 == 1
	j := i / 2
	pool := mobileMale
	shift := 0
	if female {
		pool, shift = mobileFemale, 3
	}
	first := pool[(j*7+salt)%len(pool)]
	last := mobileLast[(j*11+salt*5+shift)%len(mobileLast)]
	if female {
		last += "а"
	}
	return first + " " + last
}

// mobileParentName — SeedPeople.parentOf из mobile/.
func mobileParentName(child string, i int) string {
	parts := strings.Fields(child)
	base := strings.TrimSuffix(parts[len(parts)-1], "а")
	initial := []rune(mobileMale[(i*3)%len(mobileMale)])[0]
	return fmt.Sprintf("%s %c. (родитель)", base, initial)
}

// mobileSalt — идентификаторы групп в mobile/ (сдвиг имён учеников).
var mobileSalt = []int{10, 11, 12, 20, 21, 30, 31}

type mobileLesson struct {
	id      int64
	date    time.Time
	topic   [2]string
	att     []demoAtt
	teacher int64 // кто провёл занятие: при замене — заменяющий
}

func (e *demoEnv) mobileGroupBuild(gi int, courses map[string]int64) {
	if e.err != nil {
		return
	}
	spec := mobileGroups[gi]
	var course mcourse
	for _, c := range mobileCourses {
		if c.key == spec.course {
			course = c
		}
	}
	// Группа с заменой принадлежит другому преподавателю; demo_teacher ведёт её с subFrom по subTo.
	mainTeacher := e.teacherID
	subFrom, subTo := e.today.AddDate(0, 0, -28), e.today.AddDate(0, 0, 28)
	if spec.substitution {
		mainTeacher = e.mobileMainTeacher()
	}
	lessonTeacher := func(d time.Time) int64 {
		if spec.substitution && (d.Before(subFrom) || d.After(subTo)) {
			return mainTeacher
		}
		return e.teacherID
	}
	gid := e.id(`INSERT INTO groups (center_id, name, course, branch_id, teacher_id, status, days, start_time, duration_min, hw_points,
		visit_points, exam_day, exam_points, capacity, starts_at, ends_at, price_somoni, course_id)
		VALUES (?, ?, ?, (SELECT min(id) FROM branches WHERE center_id = ?), ?, 'active', ?, ?, ?, 5, 1, 5, 50, ?, ?, ?, ?, ?) RETURNING id`,
		demoCenterID, spec.name, course.title, demoCenterID, mainTeacher, spec.days, spec.start, spec.dur, spec.size+3,
		e.today.AddDate(0, 0, -190), e.today.AddDate(0, 0, 120), money.FromSomoni(spec.priceSomoni), courses[spec.course])
	if spec.substitution {
		e.exec(`INSERT INTO schedule_exceptions (center_id, kind, group_id, date, date_to, substitute_teacher_id, reason, created_by)
			VALUES (?, 'substitute', ?, ?, ?, ?, ?, 'seed')`, demoCenterID, gid, subFrom, subTo, e.teacherID,
			"Основной преподаватель в отпуске")
	}

	// Бюджет баллов — как SeedGroups.budget в mobile/: чётный id группы — неделя, нечётный — месяц.
	period, amount := "month", 1000+(mobileSalt[gi]%4)*200
	if mobileSalt[gi]%2 == 0 {
		period, amount = "week", 400+(mobileSalt[gi]%5)*100
	}
	e.exec(`INSERT INTO group_point_budgets (group_id, period, amount) VALUES (?, ?, ?) ON CONFLICT (group_id) DO NOTHING`, gid, period, amount)

	// Ученики и родители.
	type st struct {
		id, parent int64
		name       string
	}
	var students []st
	seen := map[string]bool{}
	for k := 0; len(students) < spec.size && k < 500; k++ {
		name := mobileStudentName(k, mobileSalt[gi])
		if seen[name] {
			continue
		}
		seen[name] = true
		idx := len(students)
		sid := e.id(`INSERT INTO students (center_id, name, phone, status, group_id, joined_at, coin, birth_date)
			VALUES (?, ?, ?, 'active', ?, ?, 0, ?) RETURNING id`,
			demoCenterID, name, fmt.Sprintf("+992 93 %03d %02d %02d", 100+gi*10+idx, 30+idx, 40+gi), gid,
			e.today.AddDate(0, 0, -185), time.Date(2008+idx%7, time.Month(1+idx%12), 1+(idx*5)%27, 0, 0, 0, 0, time.UTC))
		pname := mobileParentName(name, idx)
		acc := e.account(fmt.Sprintf("+99293%02d%05d", gi, 10000+idx), pname)
		e.membership(acc, "parent")
		e.guardian(sid, acc, "Родитель")
		students = append(students, st{id: sid, parent: acc, name: name})
	}

	// Занятия: проведённые за полгода (до вчера) и запланированные на две недели вперёд.
	topics := mobileTopics[spec.subject]
	var done []*mobileLesson
	n := 0
	for d := e.today.AddDate(0, 0, -182); !d.After(e.today.AddDate(0, 0, 14)); d = d.AddDate(0, 0, 1) {
		if e.err != nil {
			return
		}
		if !containsInt(parseDays(spec.days), mondayIdx(d)) {
			continue
		}
		start := atTime(d, spec.start)
		if !d.Before(e.today) {
			e.exec(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, ad_hoc)
				VALUES (?, ?, ?, ?, ?, ?, 'planned', false) ON CONFLICT (group_id, date) DO NOTHING`,
				demoCenterID, gid, lessonTeacher(d), d, spec.start, spec.dur)
			continue
		}
		topic := topics[n%len(topics)]
		lid := e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, ad_hoc, started_at, conducted_at, topic)
			VALUES (?, ?, ?, ?, ?, ?, 'conducted', false, ?, ?, ?) RETURNING id`,
			demoCenterID, gid, lessonTeacher(d), d, spec.start, spec.dur, start.Add(-2*time.Minute), start.Add(time.Duration(spec.dur)*time.Minute), topic[0])
		l := &mobileLesson{id: lid, date: d, topic: topic, teacher: lessonTeacher(d)}
		for k, s := range students {
			// Посещаемость и оценки — как SeedLessons в mobile/ (шкала 5).
			h := (k*7 + n*13 + mobileSalt[gi]) % 100
			status := "present"
			switch {
			case h >= 92:
				status = "excused"
			case h >= 82:
				status = "absent"
			case h >= 70:
				status = "late"
			}
			var grade *int
			late, tags := 0, ""
			if status == "present" || status == "late" {
				v := 3 + h%3
				grade = &v
				if v == 5 && h%3 == 0 {
					tags = "Отличная работа"
				}
			}
			if status == "late" {
				late = 5 + h%10
			}
			e.exec(`INSERT INTO attendance (lesson_id, student_id, status, late_min, grade, tags) VALUES (?, ?, ?, ?, ?, ?)`,
				lid, s.id, status, late, grade, tags)
			l.att = append(l.att, demoAtt{student: s.id, status: status, grade: grade})
		}
		done = append(done, l)
		n++
	}

	// Зарплата: схема группы и начисление за каждое проведённое занятие.
	sc := spec.scheme
	e.exec(`INSERT INTO salary_schemes (center_id, teacher_id, group_id, type, rate_somoni, percent, lesson_price_somoni)
		VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`,
		demoCenterID, e.teacherID, gid, sc.typ, money.FromDirams(sc.rate), sc.percent, money.FromDirams(sc.lessonPrice))
	for _, l := range done {
		if l.teacher != e.teacherID {
			continue // занятия основного преподавателя группы с заменой начисляются не demo_teacher
		}
		present := 0
		for _, a := range l.att {
			if a.status == "present" || a.status == "late" {
				present++
			}
		}
		var amount int64
		var detail string
		switch sc.typ {
		case "fixed":
			amount, detail = sc.rate, "Фиксированная ставка за занятие"
		case "perhead":
			amount, detail = sc.rate*int64(present), fmt.Sprintf("%d присутствовало × %d сомони", present, sc.rate/100)
		default:
			amount = money.FromDirams(sc.lessonPrice).Percent(int64(sc.percent)).MulRatio(int64(present), 1).Dirams()
			detail = fmt.Sprintf("%d%% от оплаты занятия, присутствовало %d", sc.percent, present)
		}
		at := atTime(l.date, spec.start).Add(time.Duration(spec.dur+5) * time.Minute)
		e.exec(`INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, amount_somoni, scheme_type, detail, at)
			VALUES (?, ?, ?, ?, ?, ?, ?)`, demoCenterID, e.teacherID, l.id, money.FromDirams(amount), sc.typ, detail, at)
	}
	if len(done) < 6 {
		return
	}

	// Тест курса группы: привязан к занятию пять недель назад, сдачи у большинства учеников.
	if course.test != nil {
		qs := mobileQuestions(course.test.qs)
		qjson, err := json.Marshal(qs)
		if err != nil {
			e.err = err
			return
		}
		tl := done[len(done)-6]
		created := atTime(tl.date, spec.start)
		tid := e.id(`INSERT INTO tests (center_id, group_id, lesson_id, title, questions, created_at) VALUES (?, ?, ?, ?, ?::jsonb, ?) RETURNING id`,
			demoCenterID, gid, tl.id, course.test.title, string(qjson), created)
		for i, s := range students {
			if i%4 == 3 {
				continue
			}
			answers := make([]journal.Answer, len(qs))
			correct := 0
			for j, q := range qs {
				right := (i*5+j*3)%7 < 5
				if right {
					correct++
				}
				switch q.Type {
				case journal.QuestionMulti:
					if right {
						answers[j] = journal.MultiAnswer(q.CorrectMulti...)
					} else {
						answers[j] = journal.MultiAnswer(q.CorrectMulti[0])
					}
				case journal.QuestionShort:
					if right {
						answers[j] = journal.TextAnswer(q.Answers[0])
					} else {
						answers[j] = journal.TextAnswer("не знаю")
					}
				default:
					c := q.Correct
					if !right {
						c = (c + 1) % len(q.Options)
					}
					answers[j] = journal.SingleAnswer(c)
				}
			}
			ajson, err := json.Marshal(answers)
			if err != nil {
				e.err = err
				return
			}
			e.exec(`INSERT INTO test_submissions (test_id, student_id, answers, score_pct, graded_at) VALUES (?, ?, ?::jsonb, ?, ?)`,
				tid, s.id, string(ajson), correct*100/len(qs), created.Add(time.Duration(26+i)*time.Hour))
		}
	}

	// ДЗ: онлайн-сдача по теме недельной давности (часть проверена) и отметка преподавателя по прошлой теме.
	hwLesson := done[len(done)-3]
	deadline := atTime(hwLesson.date.AddDate(0, 0, 5), "23:59")
	hw := e.id(`INSERT INTO homeworks (center_id, group_id, lesson_id, title, body, mode, deadline, created_by_staff_id, created_at)
		VALUES (?, ?, ?, ?, ?, 'online', ?, ?, ?) RETURNING id`, demoCenterID, gid, hwLesson.id, "ДЗ: "+hwLesson.topic[0],
		hwLesson.topic[1], deadline, e.teacherID, atTime(hwLesson.date, spec.start).Add(time.Duration(spec.dur)*time.Minute))
	for i, s := range students {
		sub := atTime(hwLesson.date.AddDate(0, 0, 1+i%4), "19:30")
		switch i % 4 {
		case 0, 1:
			e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, text, submitted_at, grade, grade_scale, comment, reviewed_by_staff_id, reviewed_at)
				VALUES (?, ?, 'reviewed', ?, ?, ?, 5, ?, ?, ?)`, hw, s.id, "Готово, решение во вложении.", sub, 4+i%2,
				"Хорошая работа, проверь оформление.", e.teacherID, sub.Add(20*time.Hour))
		case 2:
			e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, text, submitted_at) VALUES (?, ?, 'submitted', ?, ?)`,
				hw, s.id, "Сделал задание, прошу проверить.", sub)
		}
	}
	markLesson := done[len(done)-5]
	hm := e.id(`INSERT INTO homeworks (center_id, group_id, lesson_id, title, body, mode, created_by_staff_id, created_at)
		VALUES (?, ?, ?, ?, ?, 'teacher_mark', ?, ?) RETURNING id`, demoCenterID, gid, markLesson.id, "ДЗ: "+markLesson.topic[0],
		markLesson.topic[1], e.teacherID, atTime(markLesson.date, spec.start).Add(time.Duration(spec.dur)*time.Minute))
	for i, s := range students {
		e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, passed, reviewed_by_staff_id, reviewed_at)
			VALUES (?, ?, 'marked', ?, ?, ?)`, hm, s.id, i%5 != 4, e.teacherID, atTime(markLesson.date.AddDate(0, 0, 2), spec.start))
	}

	// Истории двух последних занятий.
	for _, l := range done[len(done)-2:] {
		at := atTime(l.date, spec.start).Add(time.Duration(spec.dur+10) * time.Minute)
		e.exec(`INSERT INTO lesson_stories (center_id, lesson_id, group_id, teacher_id, text, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)`,
			demoCenterID, l.id, gid, e.teacherID,
			fmt.Sprintf("Сегодня разобрали тему «%s». Ребята хорошо поработали, задание на дом: %s", l.topic[0], l.topic[1]), at, at)
	}

	// Чат с родителем первого ученика в трёх первых группах.
	teacherAcc := e.accounts[demoTeacherPhone]
	if gi < len(mobileChatLines) && teacherAcc != 0 && len(students) > 0 {
		peer := students[0].parent
		did := e.id(`INSERT INTO dialogs (account_a, account_b) VALUES (?, ?) ON CONFLICT (account_a, account_b) DO NOTHING RETURNING id`,
			min(teacherAcc, peer), max(teacherAcc, peer))
		for _, m := range mobileChatLines[gi] {
			sender := peer
			if m.fromTeacher {
				sender = teacherAcc
			}
			at := e.now.Add(-time.Duration(m.minutesAgo) * time.Minute)
			e.exec(`INSERT INTO messages (dialog_id, sender_account_id, text, created_at) VALUES (?, ?, ?, ?)`, did, sender, m.text, at)
			e.exec(`UPDATE dialogs SET last_message_at = ? WHERE id = ?`, at, did)
		}
	}
}

// mobileSalaryEntries — премии, штрафы и аванс за 3–5 месяцев назад (как корректировки в mobile/).
func (e *demoEnv) mobileSalaryEntries() {
	for _, en := range []struct {
		kind   string
		amount int64
		reason string
		mo     int
	}{
		{"bonus", 10000, "Премия за подготовку команды к олимпиаде по программированию", -3},
		{"fine", 3000, "Журнал занятия заполнен с опозданием", -4},
		{"advance", 15000, "Аванс за первую половину месяца", -5},
		{"bonus", 5000, "Премия за открытый урок для родителей", -5},
	} {
		e.exec(`INSERT INTO salary_entries (center_id, teacher_id, kind, amount_somoni, reason, period, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)`,
			demoCenterID, e.teacherID, en.kind, money.FromDirams(en.amount), en.reason, monthStart(e.today, en.mo), demoAdminName)
	}
}

// mobilePayouts закрывает прошлые месяцы: выплата = начисления + премии − штрафы − авансы за месяц.
// Если выплата за месяц уже есть (seedDemo), она пересчитывается целиком по тем же правилам.
func (e *demoEnv) mobilePayouts() {
	for mo := -6; mo <= -1; mo++ {
		period := monthStart(e.today, mo)
		next := monthStart(e.today, mo+1)
		var acc, net money.Somoni
		e.scan(&acc, `SELECT COALESCE(sum(amount_somoni), 0) FROM salary_accruals WHERE center_id = ? AND teacher_id = ? AND at >= ? AND at < ?`,
			demoCenterID, e.teacherID, period, next)
		e.scan(&net, `SELECT COALESCE(sum(CASE WHEN kind = 'bonus' THEN amount_somoni ELSE -amount_somoni END), 0)
			FROM salary_entries WHERE center_id = ? AND teacher_id = ? AND period = ?`, demoCenterID, e.teacherID, period)
		amount := acc.Add(net)
		if amount <= 0 {
			continue
		}
		if e.id(`SELECT count(*) FROM salary_payouts WHERE center_id = ? AND teacher_id = ? AND period = ?`, demoCenterID, e.teacherID, period) > 0 {
			e.exec(`UPDATE salary_payouts SET amount_somoni = ? WHERE center_id = ? AND teacher_id = ? AND period = ?`,
				amount, demoCenterID, e.teacherID, period)
			continue
		}
		e.exec(`INSERT INTO salary_payouts (center_id, teacher_id, period, amount_somoni, paid_by, paid_at) VALUES (?, ?, ?, ?, ?, ?)`,
			demoCenterID, e.teacherID, period, amount, demoAdminName, atTime(next.AddDate(0, 0, 4), "11:00"))
	}
}
