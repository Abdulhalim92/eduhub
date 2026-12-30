// Package stories — история урока (LRN-TCH-060): короткий текст преподавателя о занятии в окне отметок
// (BR-046) и реакции учеников группы и их родителей. Фото и вложений нет (BR-050).
package stories

import "time"

// Набор реакций фиксирован (Q-048); тот же список — в CHECK таблицы lesson_story_reactions.
const (
	ReactionLike  = "like"
	ReactionLove  = "love"
	ReactionClap  = "clap"
	ReactionSmile = "smile"
	ReactionWow   = "wow"
)

// Reactions — допустимые реакции в порядке показа.
var Reactions = []string{ReactionLike, ReactionLove, ReactionClap, ReactionSmile, ReactionWow}

const maxTextRunes = 2000

// storyRow — история с датой занятия, группой и преподавателем.
type storyRow struct {
	ID          int64     `gorm:"column:id"`
	LessonID    int64     `gorm:"column:lesson_id"`
	LessonDate  time.Time `gorm:"column:lesson_date"`
	GroupID     int64     `gorm:"column:group_id"`
	GroupName   string    `gorm:"column:group_name"`
	TeacherName string    `gorm:"column:teacher_name"`
	Text        string    `gorm:"column:text"`
	CreatedAt   time.Time `gorm:"column:created_at"`
	UpdatedAt   time.Time `gorm:"column:updated_at"`
}

// reactionCount — число реакций вида на историю.
type reactionCount struct {
	StoryID  int64  `gorm:"column:story_id"`
	Reaction string `gorm:"column:reaction"`
	N        int    `gorm:"column:n"`
}

// storyPlace — центр и группа истории.
type storyPlace struct {
	CenterID int64 `gorm:"column:center_id"`
	GroupID  int64 `gorm:"column:group_id"`
}
