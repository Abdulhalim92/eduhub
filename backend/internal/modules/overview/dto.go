package overview

// KPIDTO — сводные показатели платформы (PLT-DSH-010).
type KPIDTO struct {
	Centers      int `json:"centers"`
	ActiveSubs   int `json:"activeSubs"`
	Overdraft    int `json:"overdraft"`
	SMSRemaining int `json:"smsRemaining"`
}

// AttentionDTO — виджет «Требует внимания»: число по каждой очереди и общая сумма.
// Blocked — число заблокированных центров (отдельный индикатор, в Total не входит).
type AttentionDTO struct {
	ModerationPending int `json:"moderationPending"`
	Expiring          int `json:"expiring"`
	Churn             int `json:"churn"`
	NearLimit         int `json:"nearLimit"`
	Blocked           int `json:"blocked"`
	Total             int `json:"total"`
}

// DashboardDTO — ответ GET /dashboard.
type DashboardDTO struct {
	KPI       KPIDTO       `json:"kpi"`
	Attention AttentionDTO `json:"attention"`
}
