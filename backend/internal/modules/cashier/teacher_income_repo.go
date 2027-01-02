package cashier

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/internal/modules/branches"
)

// accrualLesson — занятие начисления: группа, курс, филиал, дата и признак замены (CTR-PAY-010).
type accrualLesson struct {
	LessonID     int64  `gorm:"column:lesson_id"`
	GroupID      int64  `gorm:"column:group_id"`
	GroupName    string `gorm:"column:group_name"`
	Course       string `gorm:"column:course"`
	Branch       string `gorm:"column:branch"`
	LessonDate   string `gorm:"column:lesson_date"`
	Substitution bool   `gorm:"column:substitution"`
}

// AccrualLessons читает занятия начислений центра; замена — занятие вёл не текущий основной преподаватель группы.
func (r *Repository) AccrualLessons(ctx context.Context, centerID int64, lessonIDs []int64) (map[int64]accrualLesson, error) {
	out := make(map[int64]accrualLesson, len(lessonIDs))
	if len(lessonIDs) == 0 {
		return out, nil
	}
	var rows []accrualLesson
	err := r.db.WithContext(ctx).Table("lessons l").
		Select(`l.id AS lesson_id, g.id AS group_id, g.name AS group_name,
			COALESCE(NULLIF(c.title, ''), g.course) AS course, `+branches.NameSQL("g")+` AS branch,
			to_char(l.date, 'YYYY-MM-DD') AS lesson_date,
			(l.teacher_id IS NOT NULL AND l.teacher_id IS DISTINCT FROM g.teacher_id) AS substitution`).
		Joins("JOIN groups g ON g.id = l.group_id AND g.center_id = l.center_id").
		Joins("LEFT JOIN courses c ON c.id = g.course_id").
		Where("l.center_id = ? AND l.id IN ?", centerID, lessonIDs).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: accrual lessons: %w", err)
	}
	for _, row := range rows {
		out[row.LessonID] = row
	}
	return out, nil
}

// ActiveStudents возвращает число активных учеников в группах центра (BR-064).
func (r *Repository) ActiveStudents(ctx context.Context, centerID int64, groupIDs []int64) (map[int64]int64, error) {
	out := make(map[int64]int64, len(groupIDs))
	if len(groupIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		GroupID int64 `gorm:"column:group_id"`
		N       int64 `gorm:"column:n"`
	}
	if err := r.db.WithContext(ctx).Table("students").Select("group_id, count(*) AS n").
		Where("center_id = ? AND status = 'active' AND group_id IN ?", centerID, groupIDs).
		Group("group_id").Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("cashier: active students: %w", err)
	}
	for _, row := range rows {
		out[row.GroupID] = row.N
	}
	return out, nil
}
