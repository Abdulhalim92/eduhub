package schedule

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"gorm.io/gorm"
)

// Repository — доступ к данным аудиторий и исключений расписания.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий расписания.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// BranchInCenter — филиал принадлежит центру.
func (r *Repository) BranchInCenter(ctx context.Context, tx *gorm.DB, centerID, branchID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("branches").Where("id = ? AND center_id = ?", branchID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("schedule: branch: %w", err)
	}
	return n > 0, nil
}

// Rooms — аудитории центра; branchID не nil — только этого филиала.
func (r *Repository) Rooms(ctx context.Context, centerID int64, branchID *int64) ([]roomRow, error) {
	q := roomSelect + ` WHERE r.center_id = ?`
	args := []any{centerID}
	if branchID != nil {
		q += ` AND r.branch_id = ?`
		args = append(args, *branchID)
	}
	var out []roomRow
	if err := r.db.WithContext(ctx).Raw(q+` ORDER BY b.name, r.name, r.id`, args...).Scan(&out).Error; err != nil {
		return nil, fmt.Errorf("schedule: rooms: %w", err)
	}
	return out, nil
}

// Room — аудитория центра; found=false — нет.
func (r *Repository) Room(ctx context.Context, tx *gorm.DB, centerID, id int64) (roomRow, bool, error) {
	var room roomRow
	res := tx.WithContext(ctx).Raw(roomSelect+` WHERE r.id = ? AND r.center_id = ?`, id, centerID).Scan(&room)
	if res.Error != nil {
		return roomRow{}, false, fmt.Errorf("schedule: room: %w", res.Error)
	}
	return room, res.RowsAffected > 0, nil
}

// InsertRoom сохраняет аудиторию; возвращает id. Дубль названия в филиале — ошибка uq_rooms_branch_name.
func (r *Repository) InsertRoom(ctx context.Context, tx *gorm.DB, centerID, branchID int64, name string, capacity int) (int64, error) {
	var id int64
	if err := tx.WithContext(ctx).Raw(`INSERT INTO rooms (center_id, branch_id, name, capacity) VALUES (?, ?, ?, ?) RETURNING id`,
		centerID, branchID, name, capacity).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("schedule: insert room: %w", err)
	}
	return id, nil
}

// LockRoom блокирует строку аудитории.
func (r *Repository) LockRoom(ctx context.Context, tx *gorm.DB, roomID int64) error {
	if err := tx.WithContext(ctx).Exec(`SELECT 1 FROM rooms WHERE id = ? FOR UPDATE`, roomID).Error; err != nil {
		return fmt.Errorf("schedule: lock room: %w", err)
	}
	return nil
}

// UpdateRoom сохраняет название, вместимость и статус аудитории. Дубль названия — ошибка uq_rooms_branch_name.
func (r *Repository) UpdateRoom(ctx context.Context, tx *gorm.DB, roomID int64, name string, capacity int, status string) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE rooms SET name = ?, capacity = ?, status = ?, updated_at = now() WHERE id = ?`,
		name, capacity, status, roomID).Error; err != nil {
		return fmt.Errorf("schedule: update room: %w", err)
	}
	return nil
}

// Exceptions — исключения центра, пересекающие период, и переносы на дни периода.
func (r *Repository) Exceptions(ctx context.Context, centerID int64, from, to time.Time) ([]exceptionRow, error) {
	var rows []exceptionRow
	if err := r.db.WithContext(ctx).Raw(exceptionSelect+` WHERE e.center_id = ? AND ((e.date <= ? AND e.date_to >= ?) OR (e.kind = 'move' AND e.new_date BETWEEN ? AND ?))
		ORDER BY e.date, e.id`, centerID, to, from, from, to).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("schedule: exceptions: %w", err)
	}
	return rows, nil
}

// Exception — исключение центра; nil — нет.
func (r *Repository) Exception(ctx context.Context, tx *gorm.DB, centerID, id int64) (*exceptionRow, error) {
	var row exceptionRow
	err := tx.WithContext(ctx).Raw(exceptionSelect+` WHERE e.id = ? AND e.center_id = ?`, id, centerID).Take(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("schedule: exception: %w", err)
	}
	return &row, nil
}

// LockGroup блокирует группу центра (переносы и замены группы сериализуются); found=false — нет.
func (r *Repository) LockGroup(ctx context.Context, tx *gorm.DB, centerID, groupID int64) (journal.GroupRow, bool, error) {
	var g journal.GroupRow
	res := tx.WithContext(ctx).Raw(`SELECT id, center_id, name, status, teacher_id, days, start_time, duration_min, starts_at, ends_at,
		branch_id, room_id FROM groups WHERE id = ? AND center_id = ? FOR UPDATE`, groupID, centerID).Scan(&g)
	if res.Error != nil {
		return g, false, fmt.Errorf("schedule: group: %w", res.Error)
	}
	return g, res.RowsAffected > 0, nil
}

// LessonExists — у группы есть занятие в журнале на дату.
func (r *Repository) LessonExists(ctx context.Context, tx *gorm.DB, groupID int64, date time.Time) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("lessons").Where("group_id = ? AND date = ?", groupID, date).Count(&n).Error; err != nil {
		return false, fmt.Errorf("schedule: lesson exists: %w", err)
	}
	return n > 0, nil
}

// ActiveTeacherExists — активный преподаватель центра.
func (r *Repository) ActiveTeacherExists(ctx context.Context, tx *gorm.DB, centerID, staffID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("staff").Where("id = ? AND center_id = ? AND role = 'teacher' AND status = 'active'", staffID, centerID).
		Count(&n).Error; err != nil {
		return false, fmt.Errorf("schedule: substitute: %w", err)
	}
	return n > 0, nil
}

// SubstituteOverlaps — у группы есть замена, пересекающая период.
func (r *Repository) SubstituteOverlaps(ctx context.Context, tx *gorm.DB, groupID int64, from, to time.Time) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("schedule_exceptions").
		Where("kind = 'substitute' AND group_id = ? AND date <= ? AND date_to >= ?", groupID, to, from).Count(&n).Error; err != nil {
		return false, fmt.Errorf("schedule: overlapping substitutes: %w", err)
	}
	return n > 0, nil
}

// InsertException сохраняет исключение; возвращает id. Повторный перенос дня — ошибка uq_schedule_exceptions_move.
func (r *Repository) InsertException(ctx context.Context, tx *gorm.DB, e newException) (int64, error) {
	var id int64
	if err := tx.WithContext(ctx).Raw(`INSERT INTO schedule_exceptions (center_id, kind, branch_id, group_id, date, date_to, new_date, new_start_time,
			substitute_teacher_id, reason, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
		e.CenterID, e.Kind, e.BranchID, e.GroupID, e.Date, e.DateTo, e.NewDate, e.NewStartTime, e.SubstituteID, e.Reason, e.CreatedBy).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("schedule: insert exception: %w", err)
	}
	return id, nil
}

// LockException блокирует исключение центра.
func (r *Repository) LockException(ctx context.Context, tx *gorm.DB, centerID, id int64) error {
	if err := tx.WithContext(ctx).Exec(`SELECT 1 FROM schedule_exceptions WHERE id = ? AND center_id = ? FOR UPDATE`, id, centerID).Error; err != nil {
		return fmt.Errorf("schedule: lock exception: %w", err)
	}
	return nil
}

// DeleteException удаляет исключение.
func (r *Repository) DeleteException(ctx context.Context, tx *gorm.DB, id int64) error {
	if err := tx.WithContext(ctx).Exec(`DELETE FROM schedule_exceptions WHERE id = ?`, id).Error; err != nil {
		return fmt.Errorf("schedule: delete exception: %w", err)
	}
	return nil
}
