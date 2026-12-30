package main

// demo_homework — домашние задания демо-группы A (LRN-TCH-050): онлайн-сдача со сроком и задание с отметкой
// преподавателя, одна сдача ученика. Идемпотентно: задания ищутся по названию.

const (
	demoHomeworkOnline = "Эссе: мой день"
	demoHomeworkMark   = "Выучить слова урока 1"
)

func (e *demoEnv) buildHomework() {
	if e.err != nil || e.teacherID == 0 {
		return
	}
	gid := e.id(`SELECT COALESCE(min(id), 0) FROM groups WHERE center_id = ? AND name = ?`, demoCenterID, demoGroupA)
	if gid == 0 || e.id(`SELECT count(*) FROM homeworks WHERE group_id = ? AND title IN (?, ?)`, gid, demoHomeworkOnline, demoHomeworkMark) > 0 {
		return
	}
	deadline := e.today.AddDate(0, 0, 3).Add(18 * 3600 * 1e9) // через 3 дня, 18:00 UTC
	hw := e.id(`INSERT INTO homeworks (center_id, group_id, title, body, mode, deadline, created_by_staff_id)
		VALUES (?, ?, ?, 'Напишите 5–7 предложений о своём дне.', 'online', ?, ?) RETURNING id`,
		demoCenterID, gid, demoHomeworkOnline, deadline, e.teacherID)
	e.exec(`INSERT INTO homeworks (center_id, group_id, title, body, mode, created_by_staff_id)
		VALUES (?, ?, ?, 'Слова из конспекта урока, проверка на занятии.', 'teacher_mark', ?)`,
		demoCenterID, gid, demoHomeworkMark, e.teacherID)
	student := e.id(`SELECT COALESCE(min(id), 0) FROM students WHERE center_id = ? AND group_id = ?`, demoCenterID, gid)
	if student != 0 {
		e.exec(`INSERT INTO homework_submissions (homework_id, student_id, status, text, submitted_at)
			VALUES (?, ?, 'submitted', 'I get up at seven. I go to school...', ?)`, hw, student, e.now)
	}
}

const demoExamTitle = "Экзамен: четверть 1"

const demoExamQuestions = `[` +
	`{"type":"single","text":"How are you?","options":["I'm fine","I'm five"],"correct":0},` +
	`{"type":"multi","text":"Выберите глаголы","options":["run","red","read","rose"],"correct":0,"correctMulti":[0,2]},` +
	`{"type":"short","text":"Переведите: кошка","correct":0,"answers":["cat"]}]`

// buildExam — экзамен демо-группы A с вопросами трёх типов (BR-048). Идемпотентно по названию.
func (e *demoEnv) buildExam() {
	if e.err != nil {
		return
	}
	gid := e.id(`SELECT COALESCE(min(id), 0) FROM groups WHERE center_id = ? AND name = ?`, demoCenterID, demoGroupA)
	if gid == 0 || e.id(`SELECT count(*) FROM tests WHERE group_id = ? AND title = ?`, gid, demoExamTitle) > 0 {
		return
	}
	e.exec(`INSERT INTO tests (center_id, group_id, title, questions, is_exam, deadline) VALUES (?, ?, ?, ?::jsonb, true, ?)`,
		demoCenterID, gid, demoExamTitle, demoExamQuestions, e.today.AddDate(0, 0, 7))
}

// buildAchievements — достижения первого ученика демо-группы A за прошлый месяц (BR-052). Идемпотентно (UNIQUE).
func (e *demoEnv) buildAchievements() {
	if e.err != nil {
		return
	}
	gid := e.id(`SELECT COALESCE(min(id), 0) FROM groups WHERE center_id = ? AND name = ?`, demoCenterID, demoGroupA)
	student := e.id(`SELECT COALESCE(min(id), 0) FROM students WHERE center_id = ? AND group_id = ?`, demoCenterID, gid)
	if gid == 0 || student == 0 {
		return
	}
	period := e.today.AddDate(0, -1, 0).Format("2006-01")
	for kind, value := range map[string]float64{"best_grade": 4.8, "no_absences": 8} {
		e.exec(`INSERT INTO student_achievements (center_id, group_id, student_id, kind, period, value) VALUES (?, ?, ?, ?, ?, ?)
			ON CONFLICT (group_id, student_id, kind, period) DO NOTHING`, demoCenterID, gid, student, kind, period, value)
	}
}

// buildRatings — оценки родителя демо-ученика: проведённое занятие и центр (BR-051). Идемпотентно (UNIQUE).
func (e *demoEnv) buildRatings() {
	if e.err != nil {
		return
	}
	var row struct {
		StudentID int64 `gorm:"column:student_id"`
		AccountID int64 `gorm:"column:account_id"`
		LessonID  int64 `gorm:"column:lesson_id"`
	}
	e.scan(&row, `SELECT sg.student_id, sg.account_id,
			(SELECT l.id FROM lessons l JOIN students st ON st.group_id = l.group_id WHERE st.id = sg.student_id AND l.status = 'conducted' ORDER BY l.date DESC LIMIT 1) AS lesson_id
		FROM student_guardians sg WHERE sg.tenant_id = ? AND sg.status = 'active' ORDER BY sg.id LIMIT 1`, demoCenterID)
	if row.StudentID == 0 {
		return
	}
	ins := `INSERT INTO ratings (center_id, author_account_id, author_role, student_id, object_kind, object_id, stars, comment)
		VALUES (?, ?, 'parent', ?, ?, ?, ?, ?) ON CONFLICT (author_account_id, student_id, object_kind, object_id) DO NOTHING`
	if row.LessonID != 0 {
		e.exec(ins, demoCenterID, row.AccountID, row.StudentID, "lesson", row.LessonID, 5, "Ребёнку понравилось")
	}
	e.exec(ins, demoCenterID, row.AccountID, row.StudentID, "center", demoCenterID, 4, "")
}

// buildTransfers — заявка родителя демо-ученика о переводе в статусе «Ожидает подтверждения» (CTR-FIN-065).
// Идемпотентно по номеру транзакции.
func (e *demoEnv) buildTransfers() {
	if e.err != nil || e.id(`SELECT count(*) FROM transfer_requests WHERE center_id = ? AND tx_no = 'DEMO-P2P-0001'`, demoCenterID) > 0 {
		return
	}
	var row struct {
		StudentID int64  `gorm:"column:student_id"`
		AccountID int64  `gorm:"column:account_id"`
		GroupID   int64  `gorm:"column:group_id"`
		Period    string `gorm:"column:period"`
	}
	e.scan(&row, `SELECT sg.student_id, sg.account_id, c.group_id, to_char(c.period, 'YYYY-MM-DD') AS period
		FROM student_guardians sg JOIN charges c ON c.student_id = sg.student_id AND c.center_id = sg.tenant_id
		WHERE sg.tenant_id = ? AND sg.status = 'active' AND c.paid_somoni < c.total_somoni ORDER BY sg.id, c.period DESC LIMIT 1`, demoCenterID)
	if row.StudentID == 0 {
		return
	}
	e.exec(`INSERT INTO transfer_requests (center_id, student_id, group_id, period, amount_somoni, tx_no, card_last4, transferred_on, status, parent_account_id)
		VALUES (?, ?, ?, ?, 150, 'DEMO-P2P-0001', '4821', ?, 'pending', ?)`,
		demoCenterID, row.StudentID, row.GroupID, row.Period, e.today.Format("2006-01-02"), row.AccountID)
}
