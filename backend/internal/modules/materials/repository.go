// Package materials — видимость материалов курса в группе, «Кто открыл» и напоминания (LRN-TCH-030, BR-065).
package materials

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"gorm.io/gorm"

	"github.com/line/eduhub-backend/internal/modules/marketplace"
)

// Repository — доступ к таблицам материалов группы.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// groupCourse — группа преподавателя и её прикреплённый курс.
type groupCourse struct {
	GroupName   string
	CourseID    *int64
	CourseTitle string
}

// TeacherGroup возвращает группу центра, которую ведёт staffID; nil — нет такой группы.
func (r *Repository) TeacherGroup(ctx context.Context, centerID, staffID, groupID int64) (*groupCourse, error) {
	var rows []groupCourse
	err := r.db.WithContext(ctx).Raw(`SELECT g.name AS group_name, g.course_id, COALESCE(c.title, '') AS course_title
		FROM groups g LEFT JOIN courses c ON c.id = g.course_id
		WHERE g.id = ? AND g.center_id = ? AND g.teacher_id = ?`, groupID, centerID, staffID).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("materials: teacher group: %w", err)
	}
	if len(rows) == 0 {
		return nil, nil
	}
	return &rows[0], nil
}

// Program читает программу курса; false — курса нет.
func (r *Repository) Program(ctx context.Context, courseID int64) (marketplace.Program, bool, error) {
	var raw []byte
	err := r.db.WithContext(ctx).Raw(`SELECT content FROM courses WHERE id = ?`, courseID).Row().Scan(&raw)
	if errors.Is(err, sql.ErrNoRows) {
		return marketplace.Program{}, false, nil
	}
	if err != nil {
		return marketplace.Program{}, false, fmt.Errorf("materials: program: %w", err)
	}
	var p marketplace.Program
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &p); err != nil {
			return marketplace.Program{}, false, fmt.Errorf("materials: decode program: %w", err)
		}
	}
	return p, true, nil
}

// visibility — настройка материала в группе.
type visibility struct {
	MaterialID int64
	Status     string
	OpenAt     *time.Time
}

// Visibility — настройки материалов курса в группе по id материала.
func (r *Repository) Visibility(ctx context.Context, groupID, courseID int64) (map[int64]visibility, error) {
	var rows []visibility
	if err := r.db.WithContext(ctx).Raw(`SELECT material_id, status, open_at FROM material_visibility
		WHERE group_id = ? AND course_id = ?`, groupID, courseID).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("materials: visibility: %w", err)
	}
	out := make(map[int64]visibility, len(rows))
	for _, v := range rows {
		out[v.MaterialID] = v
	}
	return out, nil
}

// SaveVisibility записывает настройку материала в группе.
func (r *Repository) SaveVisibility(ctx context.Context, centerID, groupID, courseID, materialID, staffID int64, status string, openAt *time.Time) error {
	err := r.db.WithContext(ctx).Exec(`INSERT INTO material_visibility (center_id, group_id, course_id, material_id, status, open_at, updated_by, updated_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, now())
		ON CONFLICT (group_id, course_id, material_id) DO UPDATE SET status = EXCLUDED.status, open_at = EXCLUDED.open_at,
			updated_by = EXCLUDED.updated_by, updated_at = now()`,
		centerID, groupID, courseID, materialID, status, openAt, staffID).Error
	if err != nil {
		return fmt.Errorf("materials: save visibility: %w", err)
	}
	return nil
}

// student — активный ученик группы.
type student struct {
	ID        int64
	Name      string
	AccountID *int64
}

// ActiveStudents — активные ученики группы по имени.
func (r *Repository) ActiveStudents(ctx context.Context, centerID, groupID int64) ([]student, error) {
	var rows []student
	if err := r.db.WithContext(ctx).Raw(`SELECT id, name, account_id FROM students
		WHERE center_id = ? AND group_id = ? AND status = 'active' ORDER BY name, id`, centerID, groupID).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("materials: students: %w", err)
	}
	return rows, nil
}

// view — первое открытие материала учеником.
type view struct {
	StudentID  int64
	MaterialID int64
	OpenedAt   time.Time
}

// Views — первые открытия материалов курса указанными учениками.
func (r *Repository) Views(ctx context.Context, courseID int64, studentIDs []int64) ([]view, error) {
	if len(studentIDs) == 0 {
		return nil, nil
	}
	var rows []view
	if err := r.db.WithContext(ctx).Raw(`SELECT student_id, material_id, opened_at FROM material_views
		WHERE course_id = ? AND student_id IN ?`, courseID, studentIDs).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("materials: views: %w", err)
	}
	return rows, nil
}

// RecordView записывает первое открытие; повтор ничего не меняет.
func (r *Repository) RecordView(ctx context.Context, centerID, studentID, courseID, materialID int64) error {
	if err := r.db.WithContext(ctx).Exec(`INSERT INTO material_views (center_id, student_id, course_id, material_id)
		VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING`, centerID, studentID, courseID, materialID).Error; err != nil {
		return fmt.Errorf("materials: record view: %w", err)
	}
	return nil
}

// ClaimReminder занимает напоминание по материалу группы на день; false — уже отправлялось.
func (r *Repository) ClaimReminder(ctx context.Context, centerID, groupID, courseID, materialID, staffID int64, day time.Time, sent int) (bool, error) {
	res := r.db.WithContext(ctx).Exec(`INSERT INTO material_reminders (center_id, group_id, course_id, material_id, day, sent, staff_id)
		VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`, centerID, groupID, courseID, materialID, day, sent, staffID)
	if res.Error != nil {
		return false, fmt.Errorf("materials: claim reminder: %w", res.Error)
	}
	return res.RowsAffected == 1, nil
}

// UpdateReminderSent уточняет число отправленных напоминаний.
func (r *Repository) UpdateReminderSent(ctx context.Context, groupID, courseID, materialID int64, day time.Time, sent int) error {
	if err := r.db.WithContext(ctx).Exec(`UPDATE material_reminders SET sent = ? WHERE group_id = ? AND course_id = ? AND material_id = ? AND day = ?`,
		sent, groupID, courseID, materialID, day).Error; err != nil {
		return fmt.Errorf("materials: reminder sent: %w", err)
	}
	return nil
}
