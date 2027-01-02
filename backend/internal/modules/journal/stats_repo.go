package journal

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// Запросы статистики журнала группы (BR-062). Учитываются только отметки проведённых занятий этой группы.

// gradePctSQL — оценка в процентах своей шкалы; у оценки без шкалы (поставлена до BR-057) шкала по значению.
const gradePctSQL = `a.grade * 100.0 / COALESCE(a.grade_scale, CASE WHEN a.grade > 5 THEN 100 ELSE 5 END)`

// GroupMarks — агрегаты отметок по ученикам группы; studentID > 0 — только этот ученик.
func (r *Repository) GroupMarks(ctx context.Context, centerID, groupID, studentID int64) ([]studentMarks, error) {
	q := r.db.WithContext(ctx).Table("attendance a").
		Select(`a.student_id,
			COUNT(*) FILTER (WHERE a.status <> 'excused') AS marked,
			COUNT(*) FILTER (WHERE a.status IN ('present', 'late')) AS attended,
			COUNT(*) FILTER (WHERE a.status = 'absent') AS absences,
			ROUND(AVG(`+gradePctSQL+`) FILTER (WHERE a.grade IS NOT NULL))::int AS avg_grade_pct`).
		Joins("JOIN lessons l ON l.id = a.lesson_id").
		Where("l.center_id = ? AND l.group_id = ? AND l.status = ?", centerID, groupID, LessonConducted).
		Group("a.student_id")
	if studentID > 0 {
		q = q.Where("a.student_id = ?", studentID)
	}
	var out []studentMarks
	if err := q.Scan(&out).Error; err != nil {
		return nil, fmt.Errorf("journal: group marks: %w", err)
	}
	return out, nil
}

// GroupPointsByStudent — сумма баллов, начисленных ученикам в группе.
func (r *Repository) GroupPointsByStudent(ctx context.Context, centerID, groupID int64) (map[int64]int, error) {
	var rows []struct {
		StudentID int64 `gorm:"column:student_id"`
		Sum       int   `gorm:"column:sum"`
	}
	err := r.db.WithContext(ctx).Table("point_grants").Select("student_id, SUM(amount) AS sum").
		Where("center_id = ? AND group_id = ?", centerID, groupID).Group("student_id").Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("journal: group points: %w", err)
	}
	out := make(map[int64]int, len(rows))
	for _, row := range rows {
		out[row.StudentID] = row.Sum
	}
	return out, nil
}

// GroupStudent — ученик, если он состоит в группе центра.
func (r *Repository) GroupStudent(ctx context.Context, centerID, groupID, studentID int64) (Roster, bool, error) {
	var out Roster
	res := r.db.WithContext(ctx).Table("students").Select("id, name, status").
		Where("id = ? AND center_id = ? AND group_id = ?", studentID, centerID, groupID).Scan(&out)
	if res.Error != nil {
		return Roster{}, false, fmt.Errorf("journal: group student: %w", res.Error)
	}
	return out, res.RowsAffected > 0, nil
}

// StudentLastLessons — последние проведённые занятия группы с отметкой ученика, новые первыми.
func (r *Repository) StudentLastLessons(ctx context.Context, centerID, groupID, studentID int64, limit int) ([]StudentLessonDTO, error) {
	out := []StudentLessonDTO{}
	err := r.db.WithContext(ctx).Table("attendance a").
		Select("l.id AS lesson_id, to_char(l.date, 'YYYY-MM-DD') AS date, l.start_time, a.status, a.late_min, a.grade, a.grade_scale, a.tags, a.comment").
		Joins("JOIN lessons l ON l.id = a.lesson_id").
		Where("l.center_id = ? AND l.group_id = ? AND l.status = ? AND a.student_id = ?", centerID, groupID, LessonConducted, studentID).
		Order("l.date DESC, l.start_time DESC, l.id DESC").Limit(limit).Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("journal: student last lessons: %w", err)
	}
	return out, nil
}

// StudentParents — активные опекуны ученика в центре (у опекуна всегда свой вход), без телефонов.
func (r *Repository) StudentParents(ctx context.Context, centerID, studentID int64) ([]StudentParentDTO, error) {
	out := []StudentParentDTO{}
	err := r.db.WithContext(ctx).Table("student_guardians sg").
		Select("sg.account_id, COALESCE(NULLIF(acc.display_name, ''), '') AS name, sg.relation").
		Joins("JOIN accounts acc ON acc.id = sg.account_id").
		Where("sg.tenant_id = ? AND sg.student_id = ? AND sg.status = 'active'", centerID, studentID).
		Order("acc.display_name, sg.account_id").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("journal: student parents: %w", err)
	}
	return out, nil
}

// GroupPointGrants — начисления баллов в группе, новые первыми, постранично.
func (r *Repository) GroupPointGrants(ctx context.Context, centerID, groupID int64, page httpx.Page) ([]PointGrantDTO, int, error) {
	base := r.db.WithContext(ctx).Table("point_grants pg").Where("pg.center_id = ? AND pg.group_id = ?", centerID, groupID)
	var total int64
	if err := base.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("journal: point grants count: %w", err)
	}
	out := []PointGrantDTO{}
	err := base.Session(&gorm.Session{}).
		Select(`pg.id, pg.student_id, s.name AS student_name, pg.amount, pg.reason, pg.lesson_id,
			to_char(pg.at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"') AS at`).
		Joins("JOIN students s ON s.id = pg.student_id").
		Order("pg.at DESC, pg.id DESC").Limit(page.PageSize).Offset(page.Offset()).Scan(&out).Error
	if err != nil {
		return nil, 0, fmt.Errorf("journal: point grants: %w", err)
	}
	return out, int(total), nil
}
