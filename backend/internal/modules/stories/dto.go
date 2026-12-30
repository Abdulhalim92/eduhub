package stories

import "time"

// StoryDTO — история урока с реакциями. Reactions содержит все реакции набора (0 — никто не поставил);
// MyReaction — реакция текущего аккаунта, пусто — нет.
type StoryDTO struct {
	ID          int64          `json:"id"`
	LessonID    int64          `json:"lessonId"`
	LessonDate  string         `json:"lessonDate"`
	GroupID     int64          `json:"groupId"`
	GroupName   string         `json:"groupName"`
	TeacherName string         `json:"teacherName"`
	Text        string         `json:"text"`
	Reactions   map[string]int `json:"reactions"`
	MyReaction  string         `json:"myReaction"`
	CreatedAt   time.Time      `json:"createdAt"`
	UpdatedAt   time.Time      `json:"updatedAt"`
}

// StoriesListResponse — страница ленты историй.
type StoriesListResponse struct {
	Items    []StoryDTO `json:"items"`
	Total    int64      `json:"total"`
	Page     int        `json:"page"`
	PageSize int        `json:"pageSize"`
}

// PutStoryRequest — текст истории урока.
type PutStoryRequest struct {
	Text string `json:"text"`
}

// ReactionRequest — реакция на историю.
type ReactionRequest struct {
	Reaction string `json:"reaction"`
}

func storyToDTO(r storyRow, myReaction string) StoryDTO {
	re := make(map[string]int, len(Reactions))
	for _, x := range Reactions {
		re[x] = 0
	}
	return StoryDTO{ID: r.ID, LessonID: r.LessonID, LessonDate: r.LessonDate.Format("2006-01-02"), GroupID: r.GroupID,
		GroupName: r.GroupName, TeacherName: r.TeacherName, Text: r.Text, Reactions: re, MyReaction: myReaction,
		CreatedAt: r.CreatedAt, UpdatedAt: r.UpdatedAt}
}
