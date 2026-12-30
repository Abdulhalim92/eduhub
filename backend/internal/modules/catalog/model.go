// Package catalog — единый публичный каталог филиалов на карте (LRN-CAT-010) и заявки на пробный
// урок (CTR-CRM-010). Публикуются только прошедшие модерацию филиалы активных центров (BR-017).
// Заявка создаётся без аккаунта; центр ведёт её статус. Технологии как в проекте (GORM/PostgreSQL).
package catalog

import "time"

// Статусы заявки (воронка пробного урока, BR-056).
const (
	LeadNew         = "new"
	LeadContacted   = "contacted"
	LeadTrialBooked = "trial_booked"
	LeadCame        = "came"
	LeadNoShow      = "no_show"
	LeadEnrolled    = "enrolled"
	LeadLost        = "lost"
)

// Источники заявки (BR-056).
const (
	SourceCatalog = "catalog"
	SourceApp     = "app"
	SourceCall    = "call"
	SourceVisit   = "visit"
	SourceSocial  = "social"
)

var leadStatusLabels = map[string]string{
	LeadNew: "Новая", LeadContacted: "Связались", LeadTrialBooked: "Записан на пробный", LeadCame: "Пришёл",
	LeadNoShow: "Не пришёл", LeadEnrolled: "Зачислен", LeadLost: "Отказ",
}

var leadSourceLabels = map[string]string{
	SourceCatalog: "Каталог", SourceApp: "Приложение", SourceCall: "Звонок", SourceVisit: "Визит", SourceSocial: "Соцсети",
}

// Lead — заявка на пробный урок из каталога.
type Lead struct {
	ID         int64      `gorm:"column:id;primaryKey"`
	TenantID   int64      `gorm:"column:tenant_id"`
	GroupID    *int64     `gorm:"column:group_id"`
	Name       string     `gorm:"column:name"`        // имя ученика (ребёнка)
	ParentName string     `gorm:"column:parent_name"` // имя родителя
	Phone      string     `gorm:"column:phone"`       // телефон родителя
	Source     string     `gorm:"column:source"`
	Note       string     `gorm:"column:note"`
	Status     string     `gorm:"column:status"`
	TrialDate  *time.Time `gorm:"column:trial_date"`
	LostReason string     `gorm:"column:lost_reason"`
	AccountID  *int64     `gorm:"column:account_id"`         // заявка из Web-приложения
	StudentID  *int64     `gorm:"column:student_id"`         // ученик, созданный при зачислении
	Requests   int        `gorm:"column:requests;default:1"` // обращений, объединённых в заявку
	CreatedAt  time.Time  `gorm:"column:created_at"`
	UpdatedAt  time.Time  `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Lead) TableName() string { return "catalog_leads" }

// accountContact — телефон и имя аккаунта заявителя.
type accountContact struct {
	Phone string `gorm:"column:phone"`
	Name  string `gorm:"column:display_name"`
}

// myRequestRow — заявка родителя с названиями центра и группы.
type myRequestRow struct {
	ID        int64      `gorm:"column:id"`
	CenterID  int64      `gorm:"column:tenant_id"`
	Center    string     `gorm:"column:center_name"`
	GroupID   *int64     `gorm:"column:group_id"`
	Group     string     `gorm:"column:group_name"`
	Name      string     `gorm:"column:name"`
	Status    string     `gorm:"column:status"`
	TrialDate *time.Time `gorm:"column:trial_date"`
	CreatedAt time.Time  `gorm:"column:created_at"`
}
