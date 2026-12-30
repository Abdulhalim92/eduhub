package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
)

// GET /me/materials: программа курса группы ученика (LRN-STU, BR-042) — по прикреплённому курсу и по названию.

func (e *teacherEnv) studentToken(t *testing.T) string {
	t.Helper()
	var sid int64
	if err := e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid).Error; err != nil || sid == 0 {
		t.Fatalf("ученик группы: %v", err)
	}
	tok, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик",
		Phone: "+992900000096", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	return tok
}

// Прикреплённый к группе курс отдаётся ученику с программой (раньше — 500 при чтении jsonb content).
func TestStudentMaterials_AttachedCourse(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	code, body := e.call(teacher, http.MethodPost, "/me/teacher/courses", `{"title":"Алгебра 7","direction":"Математика"}`)
	if code != http.StatusOK {
		t.Fatalf("личный курс: %d %s", code, body)
	}
	var created struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &created)
	cid := strconv.FormatInt(created.ID, 10)
	if code, body = e.call(teacher, http.MethodPost, "/courses/"+cid+"/modules", `{"title":"Дроби"}`); code != http.StatusOK {
		t.Fatalf("раздел курса: %d %s", code, body)
	}
	if code, body = e.call(teacher, http.MethodPut, gp(e.gid)+"/course", `{"courseId":`+cid+`}`); code != http.StatusOK {
		t.Fatalf("прикрепление курса: %d %s", code, body)
	}

	code, body = e.call(e.studentToken(t), http.MethodGet, "/me/materials", "")
	if code != http.StatusOK {
		t.Fatalf("материалы ученика: %d %s", code, body)
	}
	if !strings.Contains(body, `"course":"Алгебра 7"`) || !strings.Contains(body, "Дроби") {
		t.Fatalf("в ответе нет курса группы и его раздела: %s", body)
	}
}

// Группа без прикреплённого курса: программа находится по названию курса группы.
func TestStudentMaterials_CourseByTitle(t *testing.T) {
	e := newTeacherEnv(t)
	if err := e.db.Exec(`INSERT INTO courses (title, direction, status, owner_center_id, content)
		VALUES ('Базовый курс', 'Языки', 'private', ?, '{"modules":[{"id":1,"title":"Знакомство","lessons":[]}]}'::jsonb)`, e.center).Error; err != nil {
		t.Fatalf("курс центра: %v", err)
	}

	code, body := e.call(e.studentToken(t), http.MethodGet, "/me/materials", "")
	if code != http.StatusOK {
		t.Fatalf("материалы ученика: %d %s", code, body)
	}
	if !strings.Contains(body, `"course":"Базовый курс"`) || !strings.Contains(body, "Знакомство") {
		t.Fatalf("в ответе нет программы курса по названию: %s", body)
	}
}
