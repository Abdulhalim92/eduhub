package integration_test

import (
	"context"
	"testing"
)

// W10 (LRN-PRN-040, BR-051): курс группы оценивают по его id — расписание ученика и родителя отдаёт courseId
// и courseTitle прикреплённого курса группы (BR-042); без курса — null и пустое название.
func TestBR051_ScheduleGroupCourseID(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newStudent(db)
	ctx := context.Background()

	res, err := svc.ScheduleFor(ctx, students[0], center, "2026-01-01", "2026-01-07")
	if err != nil || res.Group == nil {
		t.Fatalf("расписание: %v %+v", err, res.Group)
	}
	if res.Group.CourseID != nil {
		t.Fatalf("без курса courseId = null, получено %d", *res.Group.CourseID)
	}
	var course int64
	if err := db.Raw(`INSERT INTO courses (title, direction, status, owner_center_id) VALUES ('Алгебра', 'Математика', 'private', ?) RETURNING id`, center).Scan(&course).Error; err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, db, `UPDATE groups SET course_id = ? WHERE id = ?`, course, gid)
	res, err = svc.ScheduleFor(ctx, students[0], center, "2026-01-01", "2026-01-07")
	if err != nil || res.Group == nil || res.Group.CourseID == nil || *res.Group.CourseID != course || res.Group.CourseTitle != "Алгебра" {
		t.Fatalf("courseId и courseTitle курса группы = %d «Алгебра»: %v %+v", course, err, res.Group)
	}
}
