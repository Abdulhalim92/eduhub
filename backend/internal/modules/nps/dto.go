package nps

import "time"

// SubmitRequest — тело оценки качества (ставит ученик о себе или родитель о ребёнке).
type SubmitRequest struct {
	Kind    string `json:"kind"`  // monthly | trial
	Stars   int    `json:"stars"` // 1..5
	Comment string `json:"comment"`
}

// ResponseDTO — одна оценка (для стороны директора и ответа на отправку).
type ResponseDTO struct {
	ID        int64     `json:"id"`
	StudentID int64     `json:"studentId"`
	Student   string    `json:"student,omitempty"` // имя ученика (в списке директора)
	Kind      string    `json:"kind"`
	Period    *string   `json:"period"` // YYYY-MM для monthly, null для trial
	Stars     int       `json:"stars"`
	Comment   string    `json:"comment"`
	Alert     bool      `json:"alert"` // оценка ≤ 3 — тревожный сигнал директору (CTR-ANL-010)
	CreatedAt time.Time `json:"createdAt"`
}

// SummaryDTO — агрегат оценок центра (с учётом фильтров kind/period, без alertOnly).
type SummaryDTO struct {
	Count        int     `json:"count"`
	AvgStars     float64 `json:"avgStars"`
	Distribution [5]int  `json:"distribution"` // индекс 0 → 1 звезда … индекс 4 → 5 звёзд
	AlertCount   int     `json:"alertCount"`
}

// ListResponse — ответ директору: оценки, сводка и общее число (с учётом фильтров).
type ListResponse struct {
	Items   []ResponseDTO `json:"items"`
	Summary SummaryDTO    `json:"summary"`
	Total   int64         `json:"total"`
}

// StatusDTO — состояние NPS ученика для клиентов /me/*.
type StatusDTO struct {
	SubmittedThisMonth bool `json:"submittedThisMonth"`
}
