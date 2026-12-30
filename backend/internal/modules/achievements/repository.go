package achievements

import (
	"context"
	"fmt"
	"time"

	"gorm.io/gorm"
)

// Repository — доступ к данным достижений.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий достижений.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// GroupIDs — все группы центра.
func (r *Repository) GroupIDs(ctx context.Context, centerID int64) ([]int64, error) {
	var ids []int64
	if err := r.db.WithContext(ctx).Table("groups").Where("center_id = ?", centerID).Order("id").Pluck("id", &ids).Error; err != nil {
		return nil, fmt.Errorf("achievements: groups: %w", err)
	}
	return ids, nil
}

const inGroup = "student_id IN (SELECT id FROM students WHERE group_id = ?)"

// Scores — показатели учеников группы за период [from, to) для вида достижения.
func (r *Repository) Scores(ctx context.Context, kind string, groupID int64, from, to time.Time) ([]scoreRow, error) {
	fromDate, toDate := from.Format("2006-01-02"), to.Format("2006-01-02")
	var sql string
	var args []any
	switch kind {
	case KindBestGrade:
		sql = `SELECT a.student_id, avg(a.grade) AS value FROM attendance a JOIN lessons l ON l.id = a.lesson_id
			WHERE l.group_id = ? AND l.date >= ? AND l.date < ? AND a.grade IS NOT NULL AND a.` + inGroup + ` GROUP BY a.student_id`
		args = []any{groupID, fromDate, toDate, groupID}
	case KindBestTests:
		sql = `SELECT ts.student_id, avg(ts.score_pct) AS value FROM test_submissions ts JOIN tests t ON t.id = ts.test_id
			WHERE t.group_id = ? AND ts.graded_at >= ? AND ts.graded_at < ? AND ts.` + inGroup + ` GROUP BY ts.student_id`
		args = []any{groupID, from, to, groupID}
	case KindBestExams:
		sql = `SELECT ts.student_id, avg(ts.score_pct) AS value FROM test_submissions ts JOIN tests t ON t.id = ts.test_id
			WHERE t.group_id = ? AND t.is_exam AND ts.graded_at >= ? AND ts.graded_at < ? AND ts.` + inGroup + ` GROUP BY ts.student_id`
		args = []any{groupID, from, to, groupID}
	case KindNoAbsences:
		sql = `SELECT a.student_id, count(*) AS value FROM attendance a JOIN lessons l ON l.id = a.lesson_id
			WHERE l.group_id = ? AND l.date >= ? AND l.date < ? AND a.` + inGroup + `
			GROUP BY a.student_id HAVING count(*) FILTER (WHERE a.status = 'absent') = 0`
		args = []any{groupID, fromDate, toDate, groupID}
	case KindBestHomework:
		sql = `SELECT st.id AS student_id,
				100.0 * count(hs.id) FILTER (WHERE (h.mode = 'online' AND hs.submitted_at IS NOT NULL AND hs.submitted_at <= h.deadline)
					OR (h.mode = 'teacher_mark' AND hs.passed)) / count(h.id) AS value
			FROM homeworks h JOIN students st ON st.group_id = h.group_id
			LEFT JOIN homework_submissions hs ON hs.homework_id = h.id AND hs.student_id = st.id
			WHERE h.group_id = ? AND h.created_at >= ? AND h.created_at < ? GROUP BY st.id`
		args = []any{groupID, from, to}
	default:
		return nil, fmt.Errorf("achievements: unknown kind %q", kind)
	}
	var rows []scoreRow
	if err := r.db.WithContext(ctx).Raw(sql, args...).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("achievements: %s: %w", kind, err)
	}
	return rows, nil
}

// Insert сохраняет достижение; повтор ничего не дублирует (UNIQUE и ON CONFLICT DO NOTHING). Возвращает 1, если
// достижение новое.
func (r *Repository) Insert(ctx context.Context, centerID, groupID, studentID int64, kind, period string, value float64) (int, error) {
	res := r.db.WithContext(ctx).Exec(`INSERT INTO student_achievements (center_id, group_id, student_id, kind, period, value)
		VALUES (?, ?, ?, ?, ?, round(?::numeric, 2)) ON CONFLICT (group_id, student_id, kind, period) DO NOTHING`,
		centerID, groupID, studentID, kind, period, value)
	if res.Error != nil {
		return 0, fmt.Errorf("achievements: insert: %w", res.Error)
	}
	return int(res.RowsAffected), nil
}

// list — достижения с названиями группы и ученика; filter сужает выборку (условия собираются только в этом файле).
func (r *Repository) list(ctx context.Context, filter func(*gorm.DB) *gorm.DB) ([]achievementRow, error) {
	var rows []achievementRow
	q := r.db.WithContext(ctx).Table("student_achievements sa").
		Select("sa.kind, sa.period, sa.group_id, g.name AS group_name, sa.student_id, st.name AS student_name, sa.value").
		Joins("JOIN groups g ON g.id = sa.group_id").Joins("JOIN students st ON st.id = sa.student_id")
	err := filter(q).Order("sa.period DESC, sa.kind, st.name").Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("achievements: list: %w", err)
	}
	return rows, nil
}

// StudentAchievements — достижения ученика центра.
func (r *Repository) StudentAchievements(ctx context.Context, centerID, studentID int64) ([]achievementRow, error) {
	return r.list(ctx, func(q *gorm.DB) *gorm.DB {
		return q.Where("sa.center_id = ? AND sa.student_id = ?", centerID, studentID)
	})
}

// GroupAchievements — достижения группы; period пусто — за все месяцы.
func (r *Repository) GroupAchievements(ctx context.Context, groupID int64, period string) ([]achievementRow, error) {
	return r.list(ctx, func(q *gorm.DB) *gorm.DB {
		q = q.Where("sa.group_id = ?", groupID)
		if period != "" {
			q = q.Where("sa.period = ?", period)
		}
		return q
	})
}

// TeacherGroupExists — группа центра принадлежит преподавателю.
func (r *Repository) TeacherGroupExists(ctx context.Context, centerID, staffID, groupID int64) (bool, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("groups").Where("id = ? AND center_id = ? AND teacher_id = ?", groupID, centerID, staffID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("achievements: teacher group: %w", err)
	}
	return n > 0, nil
}
