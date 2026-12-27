package journal

import (
	"testing"
	"time"
)

func TestBR046_MarksWindow(t *testing.T) {
	at := func(h, m int) *time.Time {
		v := time.Date(2026, 1, 5, h, m, 0, 0, time.UTC)
		return &v
	}
	tests := []struct {
		name      string
		lesson    Lesson
		now       time.Time
		wantOpen  bool
		wantUntil *time.Time
	}{
		{"не начато", Lesson{Status: LessonPlanned}, *at(10, 0), false, nil},
		{"начато, не завершено", Lesson{Status: LessonPlanned, StartedAt: at(14, 0)}, *at(18, 0), true, nil},
		{"завершено, 40 минут спустя", Lesson{Status: LessonConducted, StartedAt: at(14, 0), ConductedAt: at(15, 0)}, *at(15, 40), true, at(16, 0)},
		{"завершено, 65 минут спустя", Lesson{Status: LessonConducted, StartedAt: at(14, 0), ConductedAt: at(15, 0)}, *at(16, 5), false, at(16, 0)},
		{"ровно через час", Lesson{Status: LessonConducted, StartedAt: at(14, 0), ConductedAt: at(15, 0)}, *at(16, 0), false, at(16, 0)},
		{"проведено без ConductedAt", Lesson{Status: LessonConducted, StartedAt: at(14, 0)}, *at(15, 0), false, nil},
		{"проведено без StartedAt", Lesson{Status: LessonConducted, ConductedAt: at(15, 0)}, *at(15, 10), false, nil},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			open, until := MarksWindow(tc.lesson, tc.now)
			if open != tc.wantOpen {
				t.Fatalf("open = %v, want %v", open, tc.wantOpen)
			}
			if (until == nil) != (tc.wantUntil == nil) || (until != nil && !until.Equal(*tc.wantUntil)) {
				t.Fatalf("until = %v, want %v", until, tc.wantUntil)
			}
		})
	}
}
