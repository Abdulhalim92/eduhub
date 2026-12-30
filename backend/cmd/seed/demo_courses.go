package main

// demo_courses — личный курс демо-преподавателя, разрешение на курс каталога центра и курс демо-группы
// (LRN-TCH-030, BR-042, BR-043). Идемпотентно: повторный запуск ничего не дублирует.

const demoPersonalCourse = "Английский A1: мой курс"

const demoPersonalContent = `{"modules":[{"id":1,"title":"Знакомство","lessons":[{"id":2,"title":"Приветствия","materials":[` +
	`{"id":3,"type":"plan","name":"Конспект урока","size":"1,2 МБ"},` +
	`{"id":4,"type":"video","name":"Видео: Hello!","size":"24 МБ"},` +
	`{"id":5,"type":"homework","name":"ДЗ: представься","size":"0,3 МБ"},` +
	`{"id":6,"type":"audio","name":"Аудио: песенка","size":"3 МБ"},` +
	`{"id":7,"type":"link","name":"Словарь онлайн","size":""}]}]}]}`

func (e *demoEnv) buildCourses() {
	if e.err != nil || e.teacherID == 0 {
		return
	}
	e.exec(`INSERT INTO courses (title, direction, description, note, status, owner_center_id, owner_staff_id, lessons, tests, content, content_seq)
		VALUES (?, 'Языки', 'Разговорный английский для начинающих: приветствия, знакомство, повседневные фразы.', 'Личный курс преподавателя', 'private', ?, ?, 1, 0, ?::jsonb, 8)
		ON CONFLICT (owner_staff_id, lower(title)) WHERE owner_staff_id IS NOT NULL DO NOTHING`,
		demoPersonalCourse, demoCenterID, e.teacherID, demoPersonalContent)
	personal := e.id(`SELECT id FROM courses WHERE owner_staff_id = ? AND lower(title) = lower(?)`, e.teacherID, demoPersonalCourse)

	// Разрешение на первый курс каталога центра, если он есть.
	var centerCourse int64
	e.scan(&centerCourse, `SELECT COALESCE(min(id), 0) FROM courses WHERE owner_center_id = ? AND owner_staff_id IS NULL`, demoCenterID)
	if centerCourse != 0 {
		e.exec(`INSERT INTO course_permissions (center_id, course_id, staff_id) VALUES (?, ?, ?)
			ON CONFLICT (center_id, course_id, staff_id) DO NOTHING`, demoCenterID, centerCourse, e.teacherID)
	}

	// Курс демо-группы A — личный курс её преподавателя, если курс ещё не выбран.
	e.exec(`UPDATE groups SET course_id = ? WHERE center_id = ? AND name = ? AND teacher_id = ? AND course_id IS NULL`,
		personal, demoCenterID, demoGroupA, e.teacherID)
}
