package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/clock"
)

// Содержимое и видимость материала курса, «Кто открыл», напоминание (LRN-TCH-030, BR-065).

const b21Content = `{"modules":[{"id":1,"title":"Модуль","lessons":[{"id":2,"title":"Урок 1","materials":[
	{"id":3,"type":"plan","name":"Конспект","size":"","body":"Текст конспекта"},
	{"id":4,"type":"link","name":"Видео","size":"","url":"https://example.org/v"}]}]}]}`

type matFixture struct {
	*teacherEnv
	course int64
	gB     int64   // вторая группа с тем же курсом, её ведёт e.other
	studsA []int64 // ученики группы A (у обоих есть вход)
	studB  int64
	accA   []int64 // аккаунты учеников группы A
}

func newMatFixture(t *testing.T) *matFixture {
	t.Helper()
	f := &matFixture{teacherEnv: newTeacherEnv(t)}
	db := f.db
	if err := db.Raw(`INSERT INTO courses (title, direction, status, owner_center_id, content, content_seq)
		VALUES ('Курс центра', 'Математика', 'private', ?, ?::jsonb, 5) RETURNING id`, f.center, b21Content).Scan(&f.course).Error; err != nil {
		t.Fatal(err)
	}
	cab := newCabinet(db)
	in := groupInput(f.other, "Вт, Чт, Сб", "09:00")
	in.Name = "Группа Б"
	g, err := cab.GroupCreate(t.Context(), f.center, in)
	if err != nil {
		t.Fatal(err)
	}
	f.gB = g.ID
	f.studB = addStudent(t, cab, f.center, 40)
	if _, err := cab.AddStudentToGroup(t.Context(), f.center, f.gB, f.studB); err != nil {
		t.Fatal(err)
	}
	db.Exec(`UPDATE groups SET course_id = ? WHERE id IN (?, ?)`, f.course, f.gid, f.gB)
	db.Raw(`SELECT id FROM students WHERE group_id = ? ORDER BY id`, f.gid).Scan(&f.studsA)
	for i, sid := range f.studsA {
		var acc int64
		db.Raw(`INSERT INTO accounts (phone, display_name, locale, status) VALUES (?, ?, 'ru', 'active') RETURNING id`,
			"+99290077000"+strconv.Itoa(i), "Ученик "+strconv.Itoa(i)).Scan(&acc)
		db.Exec(`UPDATE students SET account_id = ? WHERE id = ?`, acc, sid)
		f.accA = append(f.accA, acc)
	}
	return f
}

func (f *matFixture) student(t *testing.T, sid int64) string {
	t.Helper()
	tok, _, err := f.tokens.IssueMembership(auth.Membership{TenantID: f.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000097", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	return tok
}

func (f *matFixture) mat(gid int64, mid int, suffix string) string {
	return gp(gid) + "/materials/" + strconv.Itoa(mid) + suffix
}

func dushanbeDay(offset int) string {
	return time.Now().In(clock.Dushanbe()).AddDate(0, 0, offset).Format("2006-01-02")
}

func TestBR065_VisibilityPerGroup(t *testing.T) {
	f := newMatFixture(t)
	teacherA := f.token(f.center, &f.tid)
	teacherB := f.token(f.center, &f.other)
	stA, stB := f.student(t, f.studsA[0]), f.student(t, f.studB)

	code, body := f.call(stA, http.MethodGet, "/me/materials", "")
	if code != 200 || !strings.Contains(body, "Конспект") || strings.Contains(body, "Текст конспекта") || !strings.Contains(body, `"hasContent":true`) {
		t.Fatalf("список ученика: материал виден без содержимого: %d %s", code, body)
	}
	if code, body = f.call(teacherA, http.MethodPut, f.mat(f.gid, 3, "/visibility"), `{"status":"draft","openAt":null}`); code != 200 {
		t.Fatalf("черновик: %d %s", code, body)
	}
	if _, body = f.call(stA, http.MethodGet, "/me/materials", ""); strings.Contains(body, "Конспект") {
		t.Fatalf("черновик виден ученику группы A: %s", body)
	}
	if _, body = f.call(stB, http.MethodGet, "/me/materials", ""); !strings.Contains(body, "Конспект") {
		t.Fatalf("группа Б не затронута: %s", body)
	}
	if code, _ = f.call(stA, http.MethodGet, "/me/materials/3", ""); code != http.StatusNotFound {
		t.Fatalf("скрытый материал — 404, получено %d", code)
	}
	if code, _ = f.call(teacherB, http.MethodPut, f.mat(f.gid, 3, "/visibility"), `{"status":"draft"}`); code != http.StatusNotFound {
		t.Fatalf("чужая группа — 404, получено %d", code)
	}
	if code, _ = f.call(teacherA, http.MethodPut, f.mat(f.gid, 99, "/visibility"), `{"status":"draft"}`); code != http.StatusNotFound {
		t.Fatalf("материал не из курса группы — 404, получено %d", code)
	}
	if code, _ = f.call(teacherA, http.MethodPut, f.mat(f.gid, 3, "/visibility"), `{"status":"hidden"}`); code != http.StatusBadRequest {
		t.Fatalf("неверный статус — 400, получено %d", code)
	}
	future := `{"status":"published","openAt":"` + dushanbeDay(30) + `"}`
	if code, body = f.call(teacherA, http.MethodPut, f.mat(f.gid, 3, "/visibility"), future); code != 200 {
		t.Fatalf("дата открытия: %d %s", code, body)
	}
	if _, body = f.call(stA, http.MethodGet, "/me/materials", ""); strings.Contains(body, "Конспект") {
		t.Fatalf("до даты открытия материал скрыт: %s", body)
	}
	past := `{"status":"published","openAt":"` + dushanbeDay(0) + `"}`
	f.call(teacherA, http.MethodPut, f.mat(f.gid, 3, "/visibility"), past)
	if code, body = f.call(stA, http.MethodGet, "/me/materials/3", ""); code != 200 || !strings.Contains(body, "Текст конспекта") {
		t.Fatalf("с даты открытия виден с содержимым: %d %s", code, body)
	}
}

func TestBR065_FirstOpenAndReminder(t *testing.T) {
	f := newMatFixture(t)
	teacher := f.token(f.center, &f.tid)
	st1 := f.student(t, f.studsA[0])

	if code, body := f.call(st1, http.MethodGet, "/me/materials/4", ""); code != 200 || !strings.Contains(body, "https://example.org/v") {
		t.Fatalf("открытие материала: %d %s", code, body)
	}
	var first time.Time
	f.db.Raw(`SELECT opened_at FROM material_views WHERE student_id = ?`, f.studsA[0]).Scan(&first)
	f.call(st1, http.MethodGet, "/me/materials/4", "")
	var n int64
	var again time.Time
	f.db.Raw(`SELECT count(*) FROM material_views WHERE student_id = ?`, f.studsA[0]).Scan(&n)
	f.db.Raw(`SELECT opened_at FROM material_views WHERE student_id = ?`, f.studsA[0]).Scan(&again)
	if n != 1 || !again.Equal(first) || first.IsZero() {
		t.Fatalf("первое открытие записывается один раз: n=%d first=%v again=%v", n, first, again)
	}

	code, body := f.call(teacher, http.MethodGet, gp(f.gid)+"/materials", "")
	if code != 200 || !strings.Contains(body, `"id":4,"type":"link","name":"Видео","status":"published","openAt":null,"visibleNow":true,"hasContent":true,"opened":1,"students":2`) {
		t.Fatalf("вкладка «Занятия»: %d %s", code, body)
	}
	code, body = f.call(teacher, http.MethodGet, f.mat(f.gid, 4, ""), "")
	if code != 200 || strings.Count(body, `"openedAt":null`) != 1 || !strings.Contains(body, "https://example.org/v") {
		t.Fatalf("«Кто открыл»: один открыл, один нет: %d %s", code, body)
	}

	if code, body = f.call(teacher, http.MethodPost, f.mat(f.gid, 4, "/remind"), ""); code != 200 || !strings.Contains(body, `"sent":1`) {
		t.Fatalf("напоминание не открывшему: %d %s", code, body)
	}
	var toSecond, toFirst int64
	f.db.Raw(`SELECT count(*) FROM notifications WHERE account_id = ? AND template_key = 'material.reminder'`, f.accA[1]).Scan(&toSecond)
	f.db.Raw(`SELECT count(*) FROM notifications WHERE account_id = ? AND template_key = 'material.reminder'`, f.accA[0]).Scan(&toFirst)
	if toSecond != 1 || toFirst != 0 {
		t.Fatalf("уведомления: не открывшему %d (ждали 1), открывшему %d (ждали 0)", toSecond, toFirst)
	}
	if code, _ = f.call(teacher, http.MethodPost, f.mat(f.gid, 4, "/remind"), ""); code != http.StatusConflict {
		t.Fatalf("повтор в тот же день — 409, получено %d", code)
	}
	f.call(teacher, http.MethodPut, f.mat(f.gid, 3, "/visibility"), `{"status":"draft"}`)
	if code, _ = f.call(teacher, http.MethodPost, f.mat(f.gid, 3, "/remind"), ""); code != http.StatusConflict {
		t.Fatalf("скрытый материал — 409, получено %d", code)
	}
}

func TestBR065_MaterialContent(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	code, body := e.call(teacher, http.MethodPost, "/me/teacher/courses", `{"title":"Личный курс","direction":"Математика"}`)
	if code != 200 {
		t.Fatalf("курс: %d %s", code, body)
	}
	var created struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &created)
	cid := strconv.FormatInt(created.ID, 10)
	var page struct {
		Content struct {
			Modules []struct {
				ID      int64 `json:"id"`
				Lessons []struct {
					ID        int64 `json:"id"`
					Materials []struct {
						ID int64 `json:"id"`
					} `json:"materials"`
				} `json:"lessons"`
			} `json:"modules"`
		} `json:"content"`
	}
	_, body = e.call(teacher, http.MethodPost, "/courses/"+cid+"/modules", `{"title":"Раздел"}`)
	decodeBody(t, []byte(body), &page)
	mod := strconv.FormatInt(page.Content.Modules[0].ID, 10)
	_, body = e.call(teacher, http.MethodPost, "/courses/"+cid+"/lessons", `{"moduleId":`+mod+`,"title":"Урок"}`)
	decodeBody(t, []byte(body), &page)
	les := strconv.FormatInt(page.Content.Modules[0].Lessons[0].ID, 10)
	_, body = e.call(teacher, http.MethodPost, "/courses/"+cid+"/materials", `{"lessonId":`+les+`,"type":"pdf","name":"Учебник"}`)
	decodeBody(t, []byte(body), &page)
	mat := "/courses/" + cid + "/materials/" + strconv.FormatInt(page.Content.Modules[0].Lessons[0].Materials[0].ID, 10)

	check := func(payload, field string) {
		t.Helper()
		code, body := e.call(teacher, http.MethodPatch, mat, payload)
		if code != http.StatusBadRequest || !strings.Contains(body, `"`+field+`"`) {
			t.Fatalf("%s: ждали 400 с полем %s, получено %d %s", payload, field, code, body)
		}
	}
	check(`{"url":"http://example.org"}`, "url")
	check(`{"body":"`+strings.Repeat("а", 20001)+`"}`, "body")
	var own, foreign int64
	e.db.Raw(`INSERT INTO files (center_id, kind, content_type, size_bytes, storage_key, status, name, staff_id)
		VALUES (?, 'material', 'application/pdf', 1000, 'k-own', 'uploaded', 'учебник.pdf', ?) RETURNING id`, e.center, e.tid).Scan(&own)
	e.db.Raw(`INSERT INTO files (center_id, kind, content_type, size_bytes, storage_key, status, name, staff_id)
		VALUES (?, 'material', 'application/pdf', 1000, 'k-foreign', 'uploaded', 'чужой.pdf', ?) RETURNING id`, e.center, e.other).Scan(&foreign)
	check(`{"fileId":`+strconv.FormatInt(foreign, 10)+`}`, "fileId")

	payload := `{"url":"https://example.org/book","body":"Глава 1","fileId":` + strconv.FormatInt(own, 10) + `}`
	if code, body = e.call(teacher, http.MethodPatch, mat, payload); code != 200 {
		t.Fatalf("содержимое: %d %s", code, body)
	}
	if _, body = e.call(teacher, http.MethodGet, "/courses/"+cid, ""); !strings.Contains(body, `"url":"https://example.org/book"`) ||
		!strings.Contains(body, `"body":"Глава 1"`) || !strings.Contains(body, `"fileName":"учебник.pdf"`) {
		t.Fatalf("содержимое в программе курса: %s", body)
	}
	if code, body = e.call(teacher, http.MethodPatch, mat, `{"url":"","fileId":0}`); code != 200 || strings.Contains(body, "example.org/book") || strings.Contains(body, "учебник.pdf") {
		t.Fatalf("очистка ссылки и файла: %d %s", code, body)
	}
}

func TestBR065_TeacherUpload(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	other := e.token(e.center, &e.other)
	code, body := e.call(teacher, http.MethodPost, "/me/teacher/files", `{"name":"big.pdf","contentType":"application/pdf","sizeBytes":`+strconv.Itoa(21<<20)+`}`)
	if code != http.StatusBadRequest || !strings.Contains(body, `"sizeBytes"`) {
		t.Fatalf("больше 20 МБ — 400 sizeBytes: %d %s", code, body)
	}
	code, body = e.call(teacher, http.MethodPost, "/me/teacher/files", `{"name":"ok.pdf","contentType":"application/pdf","sizeBytes":`+strconv.Itoa(15<<20)+`}`)
	if code != 200 || !strings.Contains(body, `"uploadUrl"`) {
		t.Fatalf("загрузка до 20 МБ: %d %s", code, body)
	}
	var up struct {
		FileID int64 `json:"fileId"`
	}
	decodeBody(t, []byte(body), &up)
	var kind string
	var staff int64
	if err := e.db.Raw(`SELECT kind, COALESCE(staff_id, 0) FROM files WHERE id = ?`, up.FileID).Row().Scan(&kind, &staff); err != nil {
		t.Fatal(err)
	}
	if kind != "material" || staff != e.tid {
		t.Fatalf("файл материала преподавателя: kind=%q staff=%d", kind, staff)
	}
	if code, _ = e.call(other, http.MethodPost, "/me/teacher/files/"+strconv.FormatInt(up.FileID, 10)+"/confirm", ""); code != http.StatusNotFound {
		t.Fatalf("чужой файл — 404, получено %d", code)
	}
}

func TestBR065_LessonTasksSource(t *testing.T) {
	f := newMatFixture(t)
	teacher := f.token(f.center, &f.tid)
	f.db.Exec(`INSERT INTO homeworks (center_id, group_id, title, mode, source_course_id, source_material_id)
		VALUES (?, ?, 'ДЗ из курса', 'teacher_mark', ?, 3)`, f.center, f.gid, f.course)
	if code, body := f.call(teacher, http.MethodGet, gp(f.gid)+"/homeworks", ""); code != 200 || !strings.Contains(body, `"sourceMaterialId":3`) {
		t.Fatalf("у задания урока — материал-источник: %d %s", code, body)
	}
}

// Файл, приложенный к материалу курса, не удаляется из хранилища центра (BR-065): 409, как у других ссылок.
func TestBR065_MaterialFileNotDeletable(t *testing.T) {
	e := newTeacherEnv(t)
	var fid int64
	e.db.Raw(`INSERT INTO files (center_id, kind, content_type, size_bytes, storage_key, status, name, staff_id)
		VALUES (?, 'material', 'application/pdf', 1000, 'k-del', 'uploaded', 'урок.pdf', ?) RETURNING id`, e.center, e.tid).Scan(&fid)
	content := `{"modules":[{"id":1,"title":"М","lessons":[{"id":2,"title":"У","materials":[{"id":3,"type":"pdf","name":"Урок","size":"","fileId":` +
		strconv.FormatInt(fid, 10) + `,"fileName":"урок.pdf"}]}]}]}`
	e.db.Exec(`INSERT INTO courses (title, direction, status, owner_center_id, content) VALUES ('С файлом', 'Математика', 'private', ?, ?::jsonb)`, e.center, content)
	owner, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleOwner, Name: "Владелец", Phone: "+992900000098"})
	if err != nil {
		t.Fatal(err)
	}
	path := "/centers/" + strconv.FormatInt(e.center, 10) + "/files/" + strconv.FormatInt(fid, 10)
	if code, body := e.call(owner, http.MethodDelete, path, ""); code != http.StatusConflict {
		t.Fatalf("файл материала — 409, получено %d %s", code, body)
	}
}
