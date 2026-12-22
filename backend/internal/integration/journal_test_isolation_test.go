package integration_test

import (
	"errors"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

func TestAdminCreateTestCenterIsolation(t *testing.T) {
	db, _ := freshDB(t)
	cab, centerA, groupA, teacherA, _ := journalGroup(t, db)
	svc := newJournal(db)
	ctx := t.Context()

	lessonA, err := svc.OpenLesson(ctx, centerA, groupA, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}
	group2A, err := cab.GroupCreate(ctx, centerA, groupInput(teacherA, "Вт, Чт, Сб", "09:00"))
	if err != nil {
		t.Fatal(err)
	}

	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	teacherB, err := cab.AddStaff(ctx, actor(), centerB, staffReq(3, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	groupB, err := cab.GroupCreate(ctx, centerB, groupInput(teacherB.Staff.ID, "Пн, Ср, Пт", "09:00"))
	if err != nil {
		t.Fatal(err)
	}
	lessonB, err := svc.OpenLesson(ctx, centerB, groupB.ID, journal.OpenLessonRequest{Date: mondayDate})
	if err != nil {
		t.Fatal(err)
	}

	qs := []journal.Question{{Text: "2+2?", Options: []string{"3", "4"}, Correct: 1}}
	ptr := func(v int64) *int64 { return &v }
	const missing = int64(999999)

	cases := []struct {
		name     string
		req      journal.CreateTestRequest
		wantCode string
	}{
		{"группа чужого центра", journal.CreateTestRequest{GroupID: ptr(groupB.ID)}, apierr.CodeNotFound},
		{"занятие чужого центра", journal.CreateTestRequest{LessonID: ptr(lessonB.ID)}, apierr.CodeNotFound},
		{"несуществующая группа", journal.CreateTestRequest{GroupID: ptr(missing)}, apierr.CodeNotFound},
		{"несуществующее занятие", journal.CreateTestRequest{LessonID: ptr(missing)}, apierr.CodeNotFound},
		{"занятие не той группы", journal.CreateTestRequest{GroupID: ptr(group2A.ID), LessonID: ptr(lessonA.ID)}, apierr.CodeValidation},
		{"своя группа", journal.CreateTestRequest{GroupID: ptr(groupA)}, ""},
		{"своё занятие", journal.CreateTestRequest{LessonID: ptr(lessonA.ID)}, ""},
		{"своя группа и занятие", journal.CreateTestRequest{GroupID: ptr(groupA), LessonID: ptr(lessonA.ID)}, ""},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			req := c.req
			req.Title = "Контрольная"
			req.Questions = qs
			got, err := svc.CreateTest(ctx, centerA, req)
			if c.wantCode == "" {
				if err != nil || got.ID == 0 {
					t.Fatalf("ожидалось создание: %v", err)
				}
				return
			}
			var ae *apierr.Error
			if !errors.As(err, &ae) || ae.Code != c.wantCode {
				t.Fatalf("ожидался %s, получено %v", c.wantCode, err)
			}
		})
	}
	if n := countOf(t, db, "SELECT count(*) FROM tests WHERE center_id = ?", centerA); n != 3 {
		t.Fatalf("в центре A должно быть 3 теста, есть %d", n)
	}
}
