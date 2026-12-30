package feedback

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// Repository — доступ к данным оценок.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий оценок.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// StudentInCenter — ученик принадлежит центру.
func (r *Repository) StudentInCenter(ctx context.Context, centerID, studentID int64) (bool, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("students").Where("id = ? AND center_id = ?", studentID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("feedback: student: %w", err)
	}
	return n > 0, nil
}

// StudentGroup — группа ученика (nil — без группы).
func (r *Repository) StudentGroup(ctx context.Context, studentID int64) (*int64, error) {
	var groupID *int64
	if err := r.db.WithContext(ctx).Table("students").Select("group_id").Where("id = ?", studentID).Scan(&groupID).Error; err != nil {
		return nil, fmt.Errorf("feedback: student group: %w", err)
	}
	return groupID, nil
}

// GroupLesson — занятие группы центра; found=false — нет.
func (r *Repository) GroupLesson(ctx context.Context, centerID int64, groupID *int64, lessonID int64) (lessonRow, bool, error) {
	var row lessonRow
	res := r.db.WithContext(ctx).Table("lessons l").Select("l.status, l.date, g.name AS group_name").
		Joins("JOIN groups g ON g.id = l.group_id").
		Where("l.id = ? AND l.center_id = ? AND l.group_id = ?", lessonID, centerID, groupID).Scan(&row)
	if res.Error != nil {
		return row, false, fmt.Errorf("feedback: lesson: %w", res.Error)
	}
	return row, res.RowsAffected > 0, nil
}

// GroupCourseTitle — название курса, прикреплённого к группе; found=false — курс не группы.
func (r *Repository) GroupCourseTitle(ctx context.Context, groupID *int64, courseID int64) (string, bool, error) {
	var title string
	res := r.db.WithContext(ctx).Table("groups g").Select("c.title").Joins("JOIN courses c ON c.id = g.course_id").
		Where("g.id = ? AND g.course_id = ?", groupID, courseID).Scan(&title)
	if res.Error != nil {
		return "", false, fmt.Errorf("feedback: course: %w", res.Error)
	}
	return title, res.RowsAffected > 0, nil
}

// Insert сохраняет оценку; inserted=false — автор уже оценил объект (UNIQUE).
func (r *Repository) Insert(ctx context.Context, n newRating) (id int64, createdAt time.Time, inserted bool, err error) {
	row := r.db.WithContext(ctx).Raw(`INSERT INTO ratings (center_id, author_account_id, author_role, student_id, object_kind, object_id, stars, comment)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT (author_account_id, student_id, object_kind, object_id) DO NOTHING
		RETURNING id, created_at`, n.CenterID, n.AccountID, n.AuthorRole, n.StudentID, n.ObjectKind, n.ObjectID, n.Stars, n.Comment).Row()
	if err := row.Scan(&id, &createdAt); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return 0, time.Time{}, false, nil
		}
		return 0, time.Time{}, false, fmt.Errorf("feedback: rate: %w", err)
	}
	return id, createdAt, true, nil
}

// OwnerAccounts — аккаунты активных владельцев центра.
func (r *Repository) OwnerAccounts(ctx context.Context, centerID int64) ([]int64, error) {
	var owners []int64
	if err := r.db.WithContext(ctx).Table("memberships").Where("tenant_id = ? AND role = 'owner' AND status = 'active'", centerID).
		Pluck("account_id", &owners).Error; err != nil {
		return nil, fmt.Errorf("feedback: owners: %w", err)
	}
	return owners, nil
}

// AuthorRatings — оценки автора по ученику.
func (r *Repository) AuthorRatings(ctx context.Context, accountID, studentID int64) ([]ratingRow, error) {
	var out []ratingRow
	err := r.db.WithContext(ctx).Table("ratings").
		Select("id, student_id, object_kind, object_id, stars, comment, created_at").
		Where("author_account_id = ? AND student_id = ?", accountID, studentID).Order("created_at DESC, id DESC").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("feedback: my ratings: %w", err)
	}
	return out, nil
}

// CenterRatings — оценки центра в области роли (администратор — ученики своего филиала, BR-038); objectKind
// пусто — все объекты, lowOnly — только 1–3 звезды. Число и среднее — по всему отфильтрованному набору.
// branchID — область роли (access.BranchFilter: nil — весь центр).
func (r *Repository) CenterRatings(ctx context.Context, centerID int64, branchID *int64, objectKind string, lowOnly bool, p httpx.Page) (int64, *float64, []centerRatingRow, error) {
	base := func() *gorm.DB {
		q := r.db.WithContext(ctx).Table("ratings r").Joins("JOIN students st ON st.id = r.student_id").Where("r.center_id = ?", centerID)
		q = access.StudentsIn(q, branchID, "st.")
		if objectKind != "" {
			q = q.Where("r.object_kind = ?", objectKind)
		}
		if lowOnly {
			q = q.Where("r.stars <= ?", lowThreshold)
		}
		return q
	}
	var agg struct {
		N   int64    `gorm:"column:n"`
		Avg *float64 `gorm:"column:avg"`
	}
	if err := base().Select("count(*) AS n, round(avg(r.stars), 2) AS avg").Scan(&agg).Error; err != nil {
		return 0, nil, nil, fmt.Errorf("feedback: center aggregate: %w", err)
	}
	var items []centerRatingRow
	err := base().Select(`r.id, r.object_kind, r.object_id, r.stars, r.comment, r.author_role, r.student_id, st.name AS student_name, r.created_at,
			CASE r.object_kind
				WHEN 'lesson' THEN (SELECT 'Занятие ' || to_char(l.date, 'DD.MM.YYYY') || ', ' || g.name FROM lessons l JOIN groups g ON g.id = l.group_id WHERE l.id = r.object_id)
				WHEN 'course' THEN (SELECT 'Курс «' || c.title || '»' FROM courses c WHERE c.id = r.object_id)
				ELSE 'Центр' END AS object_title`).
		Order("r.created_at DESC, r.id DESC").Limit(p.PageSize).Offset(p.Offset()).Scan(&items).Error
	if err != nil {
		return 0, nil, nil, fmt.Errorf("feedback: center ratings: %w", err)
	}
	return agg.N, agg.Avg, items, nil
}

// TeacherLessonsAvg — средняя по занятиям, которые вёл преподаватель.
func (r *Repository) TeacherLessonsAvg(ctx context.Context, centerID, staffID int64) (avgRow, error) {
	var out avgRow
	if err := r.db.WithContext(ctx).Table("ratings r").Select("round(avg(r.stars), 2) AS avg, count(*) AS count").
		Joins("JOIN lessons l ON l.id = r.object_id").
		Where("r.object_kind = 'lesson' AND r.center_id = ? AND l.teacher_id = ?", centerID, staffID).Scan(&out).Error; err != nil {
		return out, fmt.Errorf("feedback: teacher lessons: %w", err)
	}
	return out, nil
}

// TeacherCoursesAvg — средние по курсам групп преподавателя.
func (r *Repository) TeacherCoursesAvg(ctx context.Context, centerID, staffID int64) ([]courseAvgRow, error) {
	var out []courseAvgRow
	if err := r.db.WithContext(ctx).Table("ratings r").Select("c.id AS course_id, c.title, round(avg(r.stars), 2) AS avg, count(*) AS count").
		Joins("JOIN courses c ON c.id = r.object_id").
		Where("r.object_kind = 'course' AND r.center_id = ? AND c.id IN (SELECT course_id FROM groups WHERE center_id = ? AND teacher_id = ? AND course_id IS NOT NULL)",
			centerID, centerID, staffID).Group("c.id, c.title").Order("c.title").Scan(&out).Error; err != nil {
		return nil, fmt.Errorf("feedback: teacher courses: %w", err)
	}
	return out, nil
}
