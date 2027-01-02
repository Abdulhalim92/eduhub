package journal

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"gorm.io/gorm"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// IssueCourseTestRequest — выдача теста курса группе с настройками (BR-066, BR-048).
type IssueCourseTestRequest struct {
	MaterialID int64      `json:"materialId"`
	LessonID   *int64     `json:"lessonId"`
	Deadline   *time.Time `json:"deadline"`
	IsExam     bool       `json:"isExam"`
	TestSettings
}

// courseQuiz — тест курса в программе (JSONB courses.content): материал типа test с банком и набором.
type courseQuiz struct {
	ID   int64  `json:"id"`
	Type string `json:"type"`
	Name string `json:"name"`
	Quiz *struct {
		Questions []Question `json:"questions"`
		DrawCount *int       `json:"drawCount"`
	} `json:"quiz"`
}

// TeacherIssueCourseTest выдаёт тест курса, прикреплённого к своей группе: название, банк и набор копируются
// в тест группы, правки курса его потом не меняют (BR-066). Пишет аудит test.issued.
func (s *Service) TeacherIssueCourseTest(ctx context.Context, actor audit.Actor, centerID, staffID, groupID int64, req IssueCourseTestRequest) (TestDTO, error) {
	var out TestDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		if _, err := s.AuthorizeTeacherGroup(ctx, tx, centerID, staffID, groupID); err != nil {
			return err
		}
		courseID, content, err := s.repo.GroupCourseContent(ctx, tx, centerID, groupID)
		if err != nil {
			return err
		}
		m := findCourseQuiz(content, req.MaterialID)
		if courseID == 0 || m == nil {
			return apierr.NotFound("Тест курса не найден")
		}
		if m.Quiz == nil || len(m.Quiz.Questions) == 0 {
			return apierr.Conflict("В тесте курса нет вопросов: добавьте их в курсе")
		}
		if req.LessonID != nil {
			l, err := s.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, *req.LessonID, false)
			if err != nil {
				return err
			}
			if l.GroupID != groupID {
				return apierr.Field("Занятие не из этой группы", "lessonId", "Не совпадает с группой")
			}
		}
		gid, mid := groupID, req.MaterialID
		t, err := s.createTestTx(ctx, tx, centerID, CreateTestRequest{GroupID: &gid, LessonID: req.LessonID, Title: m.Name, IsExam: req.IsExam,
			Deadline: req.Deadline, Questions: m.Quiz.Questions, TestSettings: req.TestSettings, DrawCount: m.Quiz.DrawCount,
			sourceCourseID: &courseID, sourceMaterialID: &mid})
		if err != nil {
			return err
		}
		out = t
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "test.issued", EntityType: "test", EntityID: itoa(t.ID), EntityName: t.Title,
			After:  map[string]any{"group": groupID, "course": courseID, "material": mid, "maxAttempts": t.MaxAttempts},
			Reason: "Тест курса выдан группе",
		})
	})
	return out, err
}

func findCourseQuiz(content []byte, id int64) *courseQuiz {
	var p struct {
		Modules []struct {
			Lessons []struct {
				Materials []courseQuiz `json:"materials"`
			} `json:"lessons"`
		} `json:"modules"`
	}
	if len(content) == 0 || json.Unmarshal(content, &p) != nil {
		return nil
	}
	for _, m := range p.Modules {
		for _, l := range m.Lessons {
			for i := range l.Materials {
				if l.Materials[i].ID == id && l.Materials[i].Type == "test" {
					return &l.Materials[i]
				}
			}
		}
	}
	return nil
}

// GroupCourseContent — прикреплённый курс группы и его программа; 0 — курса нет.
func (r *Repository) GroupCourseContent(ctx context.Context, tx *gorm.DB, centerID, groupID int64) (int64, []byte, error) {
	var row struct {
		ID      int64
		Content []byte
	}
	err := tx.WithContext(ctx).Raw(`SELECT c.id, c.content FROM groups g JOIN courses c ON c.id = g.course_id
		WHERE g.id = ? AND g.center_id = ?`, groupID, centerID).Row().Scan(&row.ID, &row.Content)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return 0, nil, nil
		}
		return 0, nil, fmt.Errorf("journal: group course: %w", err)
	}
	return row.ID, row.Content, nil
}
