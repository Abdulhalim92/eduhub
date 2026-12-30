package achievements

// AchievementDTO — достижение в ответах.
type AchievementDTO struct {
	Kind        string  `json:"kind"`
	Title       string  `json:"title"`
	Period      string  `json:"period"`
	GroupID     int64   `json:"groupId"`
	GroupName   string  `json:"groupName"`
	StudentID   int64   `json:"studentId"`
	StudentName string  `json:"studentName"`
	Value       float64 `json:"value"` // средний балл, процент, доля или число отметок — в зависимости от вида
}

func achievementToDTO(r achievementRow) AchievementDTO {
	return AchievementDTO{Kind: r.Kind, Title: titles[r.Kind], Period: r.Period, GroupID: r.GroupID, GroupName: r.GroupName,
		StudentID: r.StudentID, StudentName: r.StudentName, Value: r.Value}
}
