package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"gorm.io/gorm"
)

// lessonTeacher возвращает staff id преподавателя занятия (заменяющий, иначе преподаватель группы).
func lessonTeacher(t *testing.T, db *gorm.DB, center, lessonID int64) int64 {
	t.Helper()
	var id int64
	err := db.Raw(`SELECT COALESCE(l.teacher_id, g.teacher_id) FROM lessons l JOIN groups g ON g.id = l.group_id
		WHERE l.id = ? AND l.center_id = ?`, lessonID, center).Scan(&id).Error
	if err != nil || id == 0 {
		t.Fatalf("преподаватель занятия %d: %v", lessonID, err)
	}
	return id
}

// markAs — «Начать урок» (идемпотентно) и отметки преподавателем занятия (BR-046).
func markAs(t *testing.T, db *gorm.DB, svc *journal.Service, center, lessonID int64, entries []journal.AttendanceEntry) {
	t.Helper()
	ctx := context.Background()
	tid := lessonTeacher(t, db, center, lessonID)
	if _, err := svc.StartLesson(ctx, center, tid, lessonID); err != nil {
		t.Fatalf("начать урок: %v", err)
	}
	if len(entries) == 0 {
		return
	}
	if _, err := svc.TeacherSetAttendance(ctx, center, tid, lessonID, entries); err != nil {
		t.Fatalf("отметки: %v", err)
	}
}

// conductAs проводит занятие через кабинет преподавателя: начать → отметки → закончить.
func conductAs(t *testing.T, db *gorm.DB, svc *journal.Service, center, lessonID int64, entries []journal.AttendanceEntry) journal.LessonDTO {
	t.Helper()
	markAs(t, db, svc, center, lessonID, entries)
	return finishAs(t, db, svc, center, lessonID)
}

// finishAs — «Закончить урок» преподавателем занятия.
func finishAs(t *testing.T, db *gorm.DB, svc *journal.Service, center, lessonID int64) journal.LessonDTO {
	t.Helper()
	out, err := svc.FinishLesson(context.Background(), actor(), center, lessonTeacher(t, db, center, lessonID), lessonID)
	if err != nil {
		t.Fatalf("закончить урок: %v", err)
	}
	return out
}
