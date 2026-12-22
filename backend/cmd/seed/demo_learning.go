package main

import (
	"encoding/json"
	"fmt"
	"time"
)

func containsInt(xs []int, v int) bool {
	for _, x := range xs {
		if x == v {
			return true
		}
	}
	return false
}

// buildLessons: занятия за 6 недель назад (проведены) и 2 недели вперёд (запланированы) с посещаемостью.
func (e *demoEnv) buildLessons() {
	for gi, g := range e.groups {
		k := 0
		for d := e.today.AddDate(0, 0, -42); !d.After(e.today.AddDate(0, 0, 14)); d = d.AddDate(0, 0, 1) {
			if e.err != nil {
				return
			}
			if !containsInt(g.Days, mondayIdx(d)) {
				continue
			}
			done := d.Before(e.today)
			status := "planned"
			var started, conducted any
			start := atTime(d, g.Start)
			if done {
				status = "conducted"
				started = start.Add(-3 * time.Minute)
				conducted = start.Add(time.Duration(g.Dur+5) * time.Minute)
			}
			lid := e.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, ad_hoc, started_at, conducted_at)
				VALUES (?, ?, ?, ?, ?, ?, ?, false, ?, ?) ON CONFLICT (group_id, date) DO NOTHING RETURNING id`,
				demoCenterID, g.ID, g.TeacherID, d, g.Start, g.Dur, status, started, conducted)
			if lid == 0 {
				continue
			}
			l := &demoLesson{id: lid, g: g, date: d, done: done, index: k}
			e.lessons = append(e.lessons, l)
			if done {
				e.attendance(l, gi, k)
			}
			k++
		}
	}
}

func (e *demoEnv) attendance(l *demoLesson, gi, k int) {
	for i, s := range l.g.Students {
		if s.Blocked || s.Joined.After(l.date) {
			continue
		}
		status, late := "present", 0
		switch (i*7 + k*3 + gi) % 12 {
		case 0:
			status = "absent"
		case 1:
			status = "excused"
		case 2, 3:
			status, late = "late", 5+((i+k)%4)*5
		}
		var grade *int
		tags := ""
		if status == "present" || status == "late" {
			if (i+k)%3 != 0 {
				v := 70 + ((i*13+k*7)%4)*10
				grade = &v
			}
			switch {
			case status == "late":
				tags = "Опоздание"
			case grade != nil && *grade == 100:
				tags = "Активность"
			case grade != nil && *grade == 70:
				tags = "Нужно повторить"
			}
		}
		e.exec(`INSERT INTO attendance (lesson_id, student_id, status, late_min, grade, tags) VALUES (?, ?, ?, ?, ?, ?)
			ON CONFLICT (lesson_id, student_id) DO NOTHING`, l.id, s.ID, status, late, grade, tags)
		l.att = append(l.att, demoAtt{student: s.ID, status: status, grade: grade})
	}
}

// buildPoints: бюджет баллов, начисления за занятия, лоты по месяцам; кэш students.coin = сумма лотов.
func (e *demoEnv) buildPoints() {
	type lotKey struct {
		student int64
		month   time.Time
	}
	type lotVal struct {
		amount int
		at     time.Time
	}
	lots := map[lotKey]*lotVal{}
	var order []lotKey
	totals := map[int64]int{}
	for _, g := range e.groups {
		e.exec(`INSERT INTO group_point_budgets (group_id, period, amount) VALUES (?, 'week', 60) ON CONFLICT (group_id) DO NOTHING`, g.ID)
	}
	for _, l := range e.lessons {
		if !l.done {
			continue
		}
		at := atTime(l.date, l.g.Start).Add(time.Duration(l.g.Dur+10) * time.Minute)
		for _, a := range l.att {
			if a.status != "present" && a.status != "late" {
				continue
			}
			grant := func(amount int, reason string) {
				e.exec(`INSERT INTO point_grants (center_id, group_id, student_id, lesson_id, amount, reason, at) VALUES (?, ?, ?, ?, ?, ?, ?)`,
					demoCenterID, l.g.ID, a.student, l.id, amount, reason, at)
				key := lotKey{a.student, monthStart(l.date, 0)}
				v := lots[key]
				if v == nil {
					v = &lotVal{}
					lots[key] = v
					order = append(order, key)
				}
				v.amount += amount
				v.at = at
				totals[a.student] += amount
			}
			if l.g.Visit > 0 {
				grant(l.g.Visit, "Посещение занятия")
			}
			if a.grade != nil && *a.grade >= 90 {
				grant(5, "Домашнее задание")
			}
		}
	}
	for _, key := range order {
		v := lots[key]
		e.exec(`INSERT INTO point_lots (center_id, student_id, amount, remaining, granted_at, expires_at, source, note)
			VALUES (?, ?, ?, ?, ?, ?, 'teacher', 'Баллы за занятия')`,
			demoCenterID, key.student, v.amount, v.amount, v.at, v.at.AddDate(0, 0, 180))
	}
	for sid, n := range totals {
		e.exec("UPDATE students SET coin = coin + ?, updated_at = now() WHERE id = ?", n, sid)
	}
	for _, g := range e.groups {
		for i := range g.Students {
			g.Students[i].Coin += totals[g.Students[i].ID]
		}
	}
}

type demoQuestion struct {
	Text    string   `json:"text"`
	Options []string `json:"options"`
	Correct int      `json:"correct"`
}

var testBanks = map[string][]demoQuestion{
	"Математика": {
		{"Чему равно значение выражения 3² + 4²?", []string{"7", "25", "49", "12"}, 1},
		{"Решите уравнение 2x + 6 = 14", []string{"x = 3", "x = 4", "x = 5", "x = 10"}, 1},
		{"Сколько процентов составляет 15 от 60?", []string{"15%", "20%", "25%", "30%"}, 2},
		{"Найдите периметр квадрата со стороной 7 см", []string{"14 см", "21 см", "28 см", "49 см"}, 2},
	},
	"Подготовка к НЦТ": {
		{"Продолжите ряд: 2, 6, 18, 54, ...", []string{"108", "162", "72", "216"}, 1},
		{"Какое слово лишнее: стол, стул, шкаф, яблоко?", []string{"стол", "стул", "шкаф", "яблоко"}, 3},
		{"Если 5 тетрадей стоят 40 сомони, сколько стоят 8 тетрадей?", []string{"56", "60", "64", "72"}, 2},
		{"Столица Таджикистана", []string{"Худжанд", "Душанбе", "Бохтар", "Куляб"}, 1},
		{"Чему равна половина от четверти числа 80?", []string{"5", "10", "20", "40"}, 1},
	},
	"default": {
		{"Выберите правильный вариант: I ___ a student.", []string{"is", "are", "am", "be"}, 2},
		{"Как переводится слово «teacher»?", []string{"ученик", "учитель", "школа", "урок"}, 1},
		{"Past Simple от глагола go", []string{"goed", "gone", "went", "going"}, 2},
	},
}

// buildTests: по два теста на группу; сдачи у большинства учеников.
func (e *demoEnv) buildTests() {
	for gi, g := range e.groups {
		bank := testBanks[g.Course]
		if bank == nil {
			bank = testBanks["default"]
		}
		qjson, err := json.Marshal(bank)
		if err != nil {
			e.err = fmt.Errorf("demo tests: %w", err)
			return
		}
		var doneLessons []*demoLesson
		for _, l := range e.lessons {
			if l.g == g && l.done {
				doneLessons = append(doneLessons, l)
			}
		}
		titles := []string{"Контрольная работа №1", "Итоговый тест месяца"}
		for ti, title := range titles {
			var lessonID any
			created := e.today.AddDate(0, 0, -30+ti*18)
			if ti == 0 && len(doneLessons) > 4 {
				lessonID = doneLessons[4].id
				created = atTime(doneLessons[4].date, g.Start)
			}
			tid := e.id(`INSERT INTO tests (center_id, group_id, lesson_id, title, questions, created_at) VALUES (?, ?, ?, ?, ?::jsonb, ?) RETURNING id`,
				demoCenterID, g.ID, lessonID, title, string(qjson), created)
			for i, s := range g.Students {
				if s.Blocked || (i+gi+ti)%4 == 3 || s.Joined.After(created) {
					continue
				}
				answers := make([]int, len(bank))
				correct := 0
				for j, q := range bank {
					if (int(s.ID)*5+j*3+int(tid))%7 < 5 {
						answers[j] = q.Correct
						correct++
					} else {
						answers[j] = (q.Correct + 1) % len(q.Options)
					}
				}
				ajson, err := json.Marshal(answers)
				if err != nil {
					e.err = fmt.Errorf("demo tests: %w", err)
					return
				}
				e.exec(`INSERT INTO test_submissions (test_id, student_id, answers, score_pct, graded_at) VALUES (?, ?, ?::jsonb, ?, ?)
					ON CONFLICT (test_id, student_id) DO NOTHING`,
					tid, s.ID, string(ajson), correct*100/len(bank), created.Add(time.Duration(2+i)*time.Hour))
			}
		}
	}
}
