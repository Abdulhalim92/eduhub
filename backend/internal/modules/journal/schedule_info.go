package journal

import (
	"context"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/modules/branches"
	"gorm.io/gorm"
)

// scheduleGroupInfo — сведения о группе для слота расписания преподавателя (CTR-SCH-020).
type scheduleGroupInfo struct {
	ID          int64  `gorm:"column:id"`
	TeacherID   *int64 `gorm:"column:teacher_id"`
	Branch      string `gorm:"column:branch"`
	Room        string `gorm:"column:room"`
	MainTeacher string `gorm:"column:main_teacher"`
}

// ScheduleGroupInfo читает филиал, аудиторию и основного преподавателя групп центра.
func (r *Repository) ScheduleGroupInfo(ctx context.Context, tx *gorm.DB, centerID int64, groupIDs []int64) (map[int64]scheduleGroupInfo, error) {
	out := make(map[int64]scheduleGroupInfo, len(groupIDs))
	if len(groupIDs) == 0 {
		return out, nil
	}
	var rows []scheduleGroupInfo
	err := tx.WithContext(ctx).Table("groups g").
		Select("g.id, g.teacher_id, "+branches.NameSQL("g")+" AS branch, COALESCE(rm.name, '') AS room, COALESCE(st.name, '') AS main_teacher").
		Joins("LEFT JOIN rooms rm ON rm.id = g.room_id AND rm.center_id = g.center_id").
		Joins("LEFT JOIN staff st ON st.id = g.teacher_id AND st.center_id = g.center_id").
		Where("g.center_id = ? AND g.id IN ?", centerID, groupIDs).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("journal: schedule group info: %w", err)
	}
	for _, row := range rows {
		out[row.ID] = row
	}
	return out, nil
}

// withGroupInfo дополняет слоты расписания преподавателя staffID филиалом, аудиторией и признаком замены:
// занятие чужой группы (основной преподаватель группы другой или не назначен) — замена.
func withGroupInfo(items []TeacherScheduleItem, info map[int64]scheduleGroupInfo, staffID int64) {
	for i := range items {
		g, ok := info[items[i].GroupID]
		if !ok {
			continue
		}
		items[i].Branch, items[i].Room = g.Branch, g.Room
		if g.TeacherID == nil || *g.TeacherID != staffID {
			items[i].Substitute = true
			items[i].MainTeacher = g.MainTeacher
		}
	}
}

// StoredLessonKeys возвращает ключи «группа|дата» сохранённых занятий групп центра в диапазоне, кто бы их ни вёл:
// сохранённое занятие заменяет слот расписания группы на эту дату.
func (r *Repository) StoredLessonKeys(ctx context.Context, tx *gorm.DB, centerID int64, groupIDs []int64, from, to time.Time) (map[string]bool, error) {
	out := map[string]bool{}
	if len(groupIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		GroupID int64     `gorm:"column:group_id"`
		Date    time.Time `gorm:"column:date"`
	}
	err := tx.WithContext(ctx).Table("lessons").Select("group_id, date").
		Where("center_id = ? AND group_id IN ? AND date >= ? AND date <= ?", centerID, groupIDs, from, to).Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("journal: stored lesson keys: %w", err)
	}
	for _, row := range rows {
		out[lessonKey(row.GroupID, row.Date.Format(dateLayout))] = true
	}
	return out, nil
}

func lessonKey(groupID int64, date string) string { return fmt.Sprintf("%d|%s", groupID, date) }
