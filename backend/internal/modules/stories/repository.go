package stories

import (
	"context"
	"fmt"

	"gorm.io/gorm"
)

// Repository — доступ к данным историй урока.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий историй.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// Upsert публикует или правит историю занятия (одна на занятие); возвращает id.
func (r *Repository) Upsert(ctx context.Context, tx *gorm.DB, centerID, lessonID, groupID, staffID int64, text string) (int64, error) {
	var id int64
	if err := tx.WithContext(ctx).Raw(`INSERT INTO lesson_stories (center_id, lesson_id, group_id, teacher_id, text)
		VALUES (?, ?, ?, ?, ?)
		ON CONFLICT (lesson_id) DO UPDATE SET text = EXCLUDED.text, teacher_id = EXCLUDED.teacher_id, updated_at = now()
		RETURNING id`, centerID, lessonID, groupID, staffID, text).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("stories: put: %w", err)
	}
	return id, nil
}

// IDByLesson — история занятия; found=false — не опубликована.
func (r *Repository) IDByLesson(ctx context.Context, centerID, lessonID int64) (int64, bool, error) {
	var id int64
	res := r.db.WithContext(ctx).Table("lesson_stories").Select("id").Where("lesson_id = ? AND center_id = ?", lessonID, centerID).Limit(1).Scan(&id)
	if res.Error != nil {
		return 0, false, fmt.Errorf("stories: teacher story: %w", res.Error)
	}
	return id, res.RowsAffected > 0, nil
}

// StudentGroup — группа ученика центра; found=false — ученика нет.
func (r *Repository) StudentGroup(ctx context.Context, centerID, studentID int64) (*int64, bool, error) {
	var st struct {
		GroupID *int64 `gorm:"column:group_id"`
	}
	res := r.db.WithContext(ctx).Table("students").Select("group_id").Where("id = ? AND center_id = ?", studentID, centerID).Limit(1).Scan(&st)
	if res.Error != nil {
		return nil, false, fmt.Errorf("stories: student: %w", res.Error)
	}
	return st.GroupID, res.RowsAffected > 0, nil
}

// ChildGroup — центр и группа ребёнка при активной опеке аккаунта; found=false — опеки нет.
func (r *Repository) ChildGroup(ctx context.Context, accountID, studentID int64) (int64, *int64, bool, error) {
	var st struct {
		CenterID int64  `gorm:"column:center_id"`
		GroupID  *int64 `gorm:"column:group_id"`
	}
	res := r.db.WithContext(ctx).Table("student_guardians g").Select("s.center_id, s.group_id").
		Joins("JOIN students s ON s.id = g.student_id AND s.center_id = g.tenant_id").
		Where("g.account_id = ? AND g.student_id = ? AND g.status = 'active'", accountID, studentID).Limit(1).Scan(&st)
	if res.Error != nil {
		return 0, nil, false, fmt.Errorf("stories: guardian: %w", res.Error)
	}
	return st.CenterID, st.GroupID, res.RowsAffected > 0, nil
}

// GroupPage — id историй группы (новые сначала) и общее число.
func (r *Repository) GroupPage(ctx context.Context, centerID, groupID int64, offset, limit int) ([]int64, int64, error) {
	q := r.db.WithContext(ctx).Table("lesson_stories").Where("center_id = ? AND group_id = ?", centerID, groupID)
	var total int64
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("stories: count: %w", err)
	}
	var ids []int64
	if err := q.Select("id").Order("created_at DESC, id DESC").Offset(offset).Limit(limit).Scan(&ids).Error; err != nil {
		return nil, 0, fmt.Errorf("stories: page: %w", err)
	}
	return ids, total, nil
}

// SetReaction ставит или меняет реакцию аккаунта.
func (r *Repository) SetReaction(ctx context.Context, storyID, accountID int64, reaction string) error {
	if err := r.db.WithContext(ctx).Exec(`INSERT INTO lesson_story_reactions (story_id, account_id, reaction) VALUES (?, ?, ?)
		ON CONFLICT (story_id, account_id) DO UPDATE SET reaction = EXCLUDED.reaction, created_at = now()`,
		storyID, accountID, reaction).Error; err != nil {
		return fmt.Errorf("stories: react: %w", err)
	}
	return nil
}

// DeleteReaction снимает реакцию аккаунта.
func (r *Repository) DeleteReaction(ctx context.Context, storyID, accountID int64) error {
	if err := r.db.WithContext(ctx).Exec(`DELETE FROM lesson_story_reactions WHERE story_id = ? AND account_id = ?`, storyID, accountID).Error; err != nil {
		return fmt.Errorf("stories: unreact: %w", err)
	}
	return nil
}

// Place — центр и группа истории; found=false — истории нет.
func (r *Repository) Place(ctx context.Context, storyID int64) (storyPlace, bool, error) {
	var st storyPlace
	res := r.db.WithContext(ctx).Table("lesson_stories").Select("center_id, group_id").Where("id = ?", storyID).Limit(1).Scan(&st)
	if res.Error != nil {
		return st, false, fmt.Errorf("stories: story: %w", res.Error)
	}
	return st, res.RowsAffected > 0, nil
}

// StudentInGroup — ученик центра состоит в группе.
func (r *Repository) StudentInGroup(ctx context.Context, studentID, centerID, groupID int64) (bool, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("students").Where("id = ? AND center_id = ? AND group_id = ?", studentID, centerID, groupID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("stories: viewer: %w", err)
	}
	return n > 0, nil
}

// GuardianOfGroup — у аккаунта активная опека над учеником группы центра.
func (r *Repository) GuardianOfGroup(ctx context.Context, accountID, centerID, groupID int64) (bool, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("student_guardians g").Joins("JOIN students s ON s.id = g.student_id").
		Where("g.account_id = ? AND g.status = 'active' AND g.tenant_id = ? AND s.center_id = ? AND s.group_id = ?",
			accountID, centerID, centerID, groupID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("stories: viewer: %w", err)
	}
	return n > 0, nil
}

// Stories — истории по id (без порядка).
func (r *Repository) Stories(ctx context.Context, ids []int64) ([]storyRow, error) {
	var rows []storyRow
	if err := r.db.WithContext(ctx).Table("lesson_stories ls").
		Select("ls.id, ls.lesson_id, l.date AS lesson_date, ls.group_id, g.name AS group_name, st.name AS teacher_name, ls.text, ls.created_at, ls.updated_at").
		Joins("JOIN lessons l ON l.id = ls.lesson_id").
		Joins("JOIN groups g ON g.id = ls.group_id").
		Joins("JOIN staff st ON st.id = ls.teacher_id").
		Where("ls.id IN ?", ids).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("stories: load: %w", err)
	}
	return rows, nil
}

// ReactionCounts — число реакций каждого вида на истории.
func (r *Repository) ReactionCounts(ctx context.Context, ids []int64) ([]reactionCount, error) {
	var counts []reactionCount
	if err := r.db.WithContext(ctx).Table("lesson_story_reactions").Select("story_id, reaction, count(*) AS n").
		Where("story_id IN ?", ids).Group("story_id, reaction").Scan(&counts).Error; err != nil {
		return nil, fmt.Errorf("stories: reactions: %w", err)
	}
	return counts, nil
}

// MyReactions — реакции аккаунта на истории: story_id → реакция.
func (r *Repository) MyReactions(ctx context.Context, ids []int64, accountID int64) (map[int64]string, error) {
	var my []struct {
		StoryID  int64  `gorm:"column:story_id"`
		Reaction string `gorm:"column:reaction"`
	}
	if err := r.db.WithContext(ctx).Table("lesson_story_reactions").Select("story_id, reaction").
		Where("story_id IN ? AND account_id = ?", ids, accountID).Scan(&my).Error; err != nil {
		return nil, fmt.Errorf("stories: my reactions: %w", err)
	}
	out := make(map[int64]string, len(my))
	for _, m := range my {
		out[m.StoryID] = m.Reaction
	}
	return out, nil
}
