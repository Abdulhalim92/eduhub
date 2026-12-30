package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/homework"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Шкала оценок центра (LRN-TCH-020, BR-057): 5 или 100, по умолчанию 5; меняет владелец;
// у оценки сохраняется шкала, по которой её поставили, старые оценки не пересчитываются.

func TestBR057_DefaultScaleAndRange(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	ctx := context.Background()
	if sc, err := e.svc.GradeScale(ctx, e.center); err != nil || sc.Scale != 5 {
		t.Fatalf("шкала по умолчанию 5: %+v / %v", sc, err)
	}
	_, err := e.svc.TeacherSetAttendance(ctx, e.center, e.tid, e.lesson,
		[]journal.AttendanceEntry{{StudentID: e.students[0], Status: journal.AttPresent, Grade: ptrInt(6)}})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["grade"] == "" {
		t.Fatalf("оценка 6 при шкале 5 — ошибка поля grade, got %+v", ae)
	}
	d, err := e.svc.TeacherSetAttendance(ctx, e.center, e.tid, e.lesson,
		[]journal.AttendanceEntry{{StudentID: e.students[0], Status: journal.AttPresent, Grade: ptrInt(5)}})
	if err != nil || d.GradeScale != 5 || d.Students[0].GradeScale == nil || *d.Students[0].GradeScale != 5 {
		t.Fatalf("оценка 5 из 5: %+v / %v", d, err)
	}
}

func TestBR057_ChangeKeepsOldGrades(t *testing.T) {
	e := newBR046Env(t)
	e.start()
	ctx := context.Background()
	if _, err := e.svc.TeacherSetAttendance(ctx, e.center, e.tid, e.lesson,
		[]journal.AttendanceEntry{{StudentID: e.students[0], Status: journal.AttPresent, Grade: ptrInt(4)}}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.SetGradeScale(ctx, actor(), e.center, 10); asAPIError(t, err).Fields["scale"] == "" {
		t.Fatal("шкала только 5 или 100")
	}
	if sc, err := e.svc.SetGradeScale(ctx, actor(), e.center, 100); err != nil || sc.Scale != 100 {
		t.Fatalf("смена шкалы: %+v / %v", sc, err)
	}
	if auditCount(t, e.db, "center.grade_scale_changed") != 1 {
		t.Fatal("смена шкалы пишет аудит")
	}
	d, err := e.svc.TeacherSetAttendance(ctx, e.center, e.tid, e.lesson,
		[]journal.AttendanceEntry{{StudentID: e.students[1], Status: journal.AttPresent, Grade: ptrInt(80)}})
	if err != nil || d.GradeScale != 100 {
		t.Fatalf("оценка 80 из 100: %+v / %v", d, err)
	}
	scales := map[int64]int{}
	for _, s := range d.Students {
		if s.GradeScale != nil {
			scales[s.StudentID] = *s.GradeScale
		}
	}
	if scales[e.students[0]] != 5 || scales[e.students[1]] != 100 {
		t.Fatalf("старая оценка остаётся по шкале 5, новая — по 100: %+v", scales)
	}
}

func TestBR057_HomeworkReviewUsesCenterScale(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(48*time.Hour)))
	if _, err := e.submit(e.students[0], hw.ID, "Ответ"); err != nil {
		t.Fatal(err)
	}
	_, err := e.svc.Review(ctx, e.center, e.tid, hw.ID, e.students[0], homework.ReviewRequest{Grade: ptrInt(6)})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["grade"] == "" {
		t.Fatalf("оценка ДЗ 6 при шкале 5 — ошибка, got %+v", ae)
	}
	r, err := e.svc.Review(ctx, e.center, e.tid, hw.ID, e.students[0], homework.ReviewRequest{Grade: ptrInt(5)})
	if err != nil || r.GradeScale == nil || *r.GradeScale != 5 {
		t.Fatalf("оценка ДЗ 5 из 5: %+v / %v", r, err)
	}
}
