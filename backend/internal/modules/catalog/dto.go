package catalog

import "time"

// BranchDTO — карточка филиала в каталоге.
type BranchDTO struct {
	CenterID   int64    `json:"centerId"`
	Center     string   `json:"center"`
	Branch     string   `json:"branch"`
	City       string   `json:"city"`
	District   string   `json:"district"`
	Address    string   `json:"address"`
	Phone      string   `json:"phone"`
	Lat        float64  `json:"lat"`
	Lng        float64  `json:"lng"`
	DescRu     string   `json:"descRu"`
	DescTj     string   `json:"descTj"`
	Direction  string   `json:"direction"`
	DistanceKm *float64 `json:"distanceKm,omitempty"`
}

// FiltersDTO — доступные значения фильтров каталога.
type FiltersDTO struct {
	Directions []string `json:"directions"`
	Cities     []string `json:"cities"`
}

// LeadDTO — заявка на пробный урок.
type LeadDTO struct {
	ID          int64     `json:"id"`
	TenantID    int64     `json:"tenantId"`
	GroupID     *int64    `json:"groupId,omitempty"`
	Name        string    `json:"name"`
	ParentName  string    `json:"parentName"`
	Phone       string    `json:"phone"`
	Source      string    `json:"source"`
	Note        string    `json:"note"`
	Status      string    `json:"status"`
	StatusLabel string    `json:"statusLabel"`
	SourceLabel string    `json:"sourceLabel"`
	TrialDate   *string   `json:"trialDate"`
	LostReason  string    `json:"lostReason"`
	StudentID   *int64    `json:"studentId"`
	Requests    int       `json:"requests"`
	CreatedAt   time.Time `json:"createdAt"`
	UpdatedAt   time.Time `json:"updatedAt"`
}

func leadToDTO(l *Lead) LeadDTO {
	d := LeadDTO{
		ID: l.ID, TenantID: l.TenantID, GroupID: l.GroupID, Name: l.Name, ParentName: l.ParentName, Phone: l.Phone,
		Source: l.Source, Note: l.Note, Status: l.Status, StatusLabel: leadStatusLabels[l.Status], SourceLabel: leadSourceLabels[l.Source],
		LostReason: l.LostReason, StudentID: l.StudentID, Requests: l.Requests, CreatedAt: l.CreatedAt, UpdatedAt: l.UpdatedAt,
	}
	if l.TrialDate != nil {
		v := l.TrialDate.Format("2006-01-02")
		d.TrialDate = &v
	}
	return d
}

// LeadActionInput — данные перехода: группа и дата пробного для «trial», причина для «decline».
type LeadActionInput struct {
	GroupID   *int64 `json:"groupId"`
	TrialDate string `json:"trialDate"`
	Reason    string `json:"reason"`
}

// ManualLeadInput — обращение, введённое администратором (звонок, визит, соцсети). С группой и датой пробного
// заявка сразу получает статус «Записан на пробный».
type ManualLeadInput struct {
	Name       string `json:"name"`
	ParentName string `json:"parentName"`
	Phone      string `json:"phone"`
	GroupID    *int64 `json:"groupId"`
	Source     string `json:"source"`
	Note       string `json:"note"`
	TrialDate  string `json:"trialDate"`
}

// AppRequestInput — заявка родителя из Web-приложения: телефон и имя родителя берутся из аккаунта.
type AppRequestInput struct {
	CenterID  int64  `json:"centerId"`
	GroupID   *int64 `json:"groupId"`
	ChildName string `json:"childName"`
	Note      string `json:"note"`
}

// MyRequestDTO — заявка родителя в Web-приложении.
type MyRequestDTO struct {
	ID          int64     `json:"id"`
	CenterID    int64     `json:"centerId"`
	CenterName  string    `json:"centerName"`
	GroupID     *int64    `json:"groupId"`
	GroupName   string    `json:"groupName"`
	ChildName   string    `json:"childName"`
	Status      string    `json:"status"`
	StatusLabel string    `json:"statusLabel"`
	TrialDate   *string   `json:"trialDate"`
	CreatedAt   time.Time `json:"createdAt"`
}

// CreateLeadInput — тело публичной заявки на пробный урок.
type CreateLeadInput struct {
	TenantID   int64  `json:"tenantId"`
	GroupID    *int64 `json:"groupId"`
	Name       string `json:"name"`       // имя ученика (ребёнка)
	ParentName string `json:"parentName"` // имя родителя, опционально в публичной форме
	Phone      string `json:"phone"`      // телефон родителя
	Note       string `json:"note"`
}

func myRequestToDTO(r myRequestRow) MyRequestDTO {
	d := MyRequestDTO{ID: r.ID, CenterID: r.CenterID, CenterName: r.Center, GroupID: r.GroupID, GroupName: r.Group, ChildName: r.Name,
		Status: r.Status, StatusLabel: leadStatusLabels[r.Status], CreatedAt: r.CreatedAt}
	if r.TrialDate != nil {
		v := r.TrialDate.Format("2006-01-02")
		d.TrialDate = &v
	}
	return d
}
