package integration_test

import (
	"context"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Тема занятия (LRN-TCH-010, BR-059): свободный текст преподавателя у занятия, ставится в окне
// отметок BR-046 и попадает в LessonDTO.topic (сводка «указана ли тема» перед «Закончить урок»).

func (e *br046Env) setTopic(topic string) (string, error) {
	l, err := e.svc.TeacherSetTopic(context.Background(), e.center, e.tid, e.lesson, journal.TopicRequest{Topic: topic})
	return l.Topic, err
}

func TestBR059_TopicRejectedBeforeStart(t *testing.T) {
	e := newBR046Env(t)
	_, err := e.setTopic("Present Simple")
	e.wantConflict(err, "Сначала начните урок")
}

func TestBR059_TopicSavedAndShownInLesson(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	got, err := e.setTopic("  Present Simple: утвердительные предложения  ")
	if err != nil || got != "Present Simple: утвердительные предложения" {
		t.Fatalf("тема: %q / %v", got, err)
	}
	d, err := e.svc.TeacherLesson(context.Background(), e.center, e.tid, e.lesson)
	if err != nil || d.Lesson.Topic != got {
		t.Fatalf("тема в занятии: %+v / %v", d.Lesson, err)
	}
	// Пустая строка очищает тему.
	if got, err := e.setTopic("   "); err != nil || got != "" {
		t.Fatalf("очистка темы: %q / %v", got, err)
	}
}

func TestBR059_TopicTooLong(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	_, err := e.setTopic(strings.Repeat("я", 201))
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["topic"] == "" {
		t.Fatalf("ожидалась ошибка поля topic, got %+v", ae)
	}
	if _, err := e.setTopic(strings.Repeat("я", 200)); err != nil {
		t.Fatalf("200 символов допустимы: %v", err)
	}
}

func TestBR059_TopicWindowAfterFinish(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	e.finish()
	e.now = e.now.Add(59 * time.Minute)
	if _, err := e.setTopic("После урока"); err != nil {
		t.Fatalf("в течение часа после урока тема ставится: %v", err)
	}
	e.now = e.now.Add(2 * time.Hour)
	_, err := e.setTopic("Слишком поздно")
	e.wantConflict(err, "Журнал занятия закрыт")
}

func TestBR059_TopicForeignTeacher404(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	_, err := e.svc.TeacherSetTopic(context.Background(), e.center, e.tid+100000, e.lesson, journal.TopicRequest{Topic: "Чужое"})
	if asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужое занятие — NOT_FOUND, got %v", err)
	}
}

// courseProgram даёт группе занятия курс с программой: модуль 1 → уроки 11 «Алфавит», 12 «Приветствие».
func (e *br046Env) courseProgram() {
	e.t.Helper()
	err := e.db.Exec(`WITH c AS (
		INSERT INTO courses (title, direction, status, owner_center_id, content)
		VALUES ('Английский A1', 'Языки', 'private', ?, '{"modules":[{"id":1,"title":"Старт","lessons":[{"id":11,"title":"Алфавит","materials":[]},{"id":12,"title":"Приветствие","materials":[]}]}]}')
		RETURNING id)
		UPDATE groups SET course_id = (SELECT id FROM c) WHERE id = (SELECT group_id FROM lessons WHERE id = ?)`, e.center, e.lesson).Error
	if err != nil {
		e.t.Fatal(err)
	}
}

func TestBR059_TopicFromCourseItem(t *testing.T) {
	e := newBR046Env(t)
	e.courseProgram()
	e.start()
	item := int64(12)
	l, err := e.svc.TeacherSetTopic(context.Background(), e.center, e.tid, e.lesson, journal.TopicRequest{CourseItemID: &item})
	if err != nil || l.Topic != "Приветствие" || l.CourseItemID == nil || *l.CourseItemID != 12 {
		t.Fatalf("тема из программы: %+v / %v", l, err)
	}
	// Пункт не из программы курса группы — ошибка поля courseItemId.
	bad := int64(99)
	_, err = e.svc.TeacherSetTopic(context.Background(), e.center, e.tid, e.lesson, journal.TopicRequest{CourseItemID: &bad})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["courseItemId"] == "" {
		t.Fatalf("чужой пункт программы — ошибка поля courseItemId, got %+v", ae)
	}
	// Свободный текст снимает связь с программой.
	l, err = e.svc.TeacherSetTopic(context.Background(), e.center, e.tid, e.lesson, journal.TopicRequest{Topic: "Повторение"})
	if err != nil || l.Topic != "Повторение" || l.CourseItemID != nil {
		t.Fatalf("свободная тема: %+v / %v", l, err)
	}
}

func TestBR059_StudentSeesTopicAfterStart(t *testing.T) {
	e := newBR046Env(t)
	st := newStudent(e.db)
	topicOf := func() *string {
		t.Helper()
		r, err := st.ScheduleFor(context.Background(), e.students[0], e.center, mondayDate, mondayDate)
		if err != nil {
			t.Fatal(err)
		}
		for _, sl := range r.Lessons.Slots {
			if sl.LessonID != nil && *sl.LessonID == e.lesson {
				return sl.Topic
			}
		}
		t.Fatal("занятие не найдено в расписании ученика")
		return nil
	}
	// Тема, заданная до начала урока (например, администратором), ученику не видна.
	if err := e.db.Exec("UPDATE lessons SET topic = 'Секрет' WHERE id = ?", e.lesson).Error; err != nil {
		t.Fatal(err)
	}
	if got := topicOf(); got != nil {
		t.Fatalf("до начала урока тема скрыта, got %q", *got)
	}
	e.start()
	if _, err := e.setTopic("Present Simple"); err != nil {
		t.Fatal(err)
	}
	if got := topicOf(); got == nil || *got != "Present Simple" {
		t.Fatalf("после начала урока тема видна, got %v", got)
	}
}
