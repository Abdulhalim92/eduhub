package auditlog

import (
	"encoding/json"
	"time"
)

// ActorDTO — исполнитель действия.
type ActorDTO struct {
	Name string `json:"name"`
	Role string `json:"role"`
}

// EntityDTO — объект действия (центр, тариф, курс, пакет SMS и т.п.).
type EntityDTO struct {
	Type string  `json:"type"`
	ID   *string `json:"id"`
	Name string  `json:"name"`
}

// EntryDTO — одна запись журнала (форма зеркалит контракт прототипа api.audit.list).
type EntryDTO struct {
	ID     int64           `json:"id"`
	At     time.Time       `json:"at"`
	Actor  ActorDTO        `json:"actor"`
	IP     *string         `json:"ip"`
	Device *string         `json:"device"`
	Action string          `json:"action"`
	Entity EntityDTO       `json:"entity"`
	Before json.RawMessage `json:"before"`
	After  json.RawMessage `json:"after"`
	Reason string          `json:"reason"`
}

// ListResponse — страница журнала, счётчики и список действий для фильтра.
type ListResponse struct {
	Items    []EntryDTO `json:"items"`
	Total    int64      `json:"total"`    // число записей по текущим фильтрам
	AllTotal int64      `json:"allTotal"` // всего записей в журнале (без фильтров)
	Page     int        `json:"page"`
	PageSize int        `json:"pageSize"`
	Actions  []string   `json:"actions"` // уникальные действия, по алфавиту
}

// VerifyResult — результат проверки целостности хеш-цепочки журнала (POST /audit/verify).
// Ok — цепочка цела; Checked — сколько записей проверено; BrokenID — id первой расходящейся записи.
type VerifyResult struct {
	OK       bool   `json:"ok"`
	Checked  int64  `json:"checked"`
	BrokenID *int64 `json:"brokenId"`
}

// ListQuery — разобранные параметры запроса GET /audit.
type ListQuery struct {
	Q          string // поиск по центру/сотруднику/причине/действию
	Action     string // "" | "all" — без фильтра; иначе точное действие или префикс "action.*"
	EntityType string // "" | "all" — без фильтра; иначе тип объекта
	Days       int    // 0 — за всё время; N — последние N дней
	Page       int
	PageSize   int
}

// CenterQuery — параметры GET /centers/{id}/audit (журнал центра, BR-060).
type CenterQuery struct {
	Action   string // точное действие или префикс; "" | "all" — без фильтра
	Actor    string // подстрока имени исполнителя
	From     string // YYYY-MM-DD, включительно (Душанбе)
	To       string // YYYY-MM-DD, включительно (Душанбе)
	Page     int
	PageSize int
}

// CenterListResponse — страница журнала центра и действия для фильтра.
type CenterListResponse struct {
	Items    []EntryDTO `json:"items"`
	Total    int64      `json:"total"`
	Page     int        `json:"page"`
	PageSize int        `json:"pageSize"`
	Actions  []string   `json:"actions"`
}
