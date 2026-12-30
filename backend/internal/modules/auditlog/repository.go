package auditlog

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"gorm.io/gorm"
)

// Repository читает неизменяемый журнал аудита (таблица audit_log; запись — пакет internal/audit).
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий чтения журнала.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// Filter — условия выборки записей журнала.
type Filter struct {
	Q          string
	Action     string
	EntityType string
	Since      *time.Time
	// Журнал центра (BR-060): CenterID > 0 сужает до записей центра; Actor — подстрока имени
	// исполнителя; Until — верхняя граница периода (не включительно).
	CenterID int64
	Actor    string
	Until    *time.Time
}

// Row — строка журнала из БД.
type Row struct {
	ID         int64           `gorm:"column:id"`
	At         time.Time       `gorm:"column:at"`
	ActorName  string          `gorm:"column:actor_name"`
	ActorRole  string          `gorm:"column:actor_role"`
	IP         *string         `gorm:"column:ip"`
	Device     *string         `gorm:"column:device"`
	Action     string          `gorm:"column:action"`
	EntityType string          `gorm:"column:entity_type"`
	EntityID   *string         `gorm:"column:entity_id"`
	EntityName string          `gorm:"column:entity_name"`
	Before     json.RawMessage `gorm:"column:before"`
	After      json.RawMessage `gorm:"column:after"`
	Reason     string          `gorm:"column:reason"`
}

func (r *Repository) filtered(ctx context.Context, f Filter) *gorm.DB {
	tx := r.db.WithContext(ctx).Table("audit_log")
	if f.Action != "" && f.Action != "all" {
		// Точное действие или его префикс: "invoice" матчит "invoice.paid", "invoice.created".
		tx = tx.Where("action = ? OR action LIKE ?", f.Action, f.Action+".%")
	}
	if f.EntityType != "" && f.EntityType != "all" {
		tx = tx.Where("entity_type = ?", f.EntityType)
	}
	if f.Q != "" {
		like := "%" + f.Q + "%"
		tx = tx.Where("(COALESCE(entity_name, '') ILIKE ? OR actor_name ILIKE ? OR COALESCE(reason, '') ILIKE ? OR action ILIKE ?)",
			like, like, like, like)
	}
	if f.Since != nil {
		tx = tx.Where("at >= ?", *f.Since)
	}
	if f.Until != nil {
		tx = tx.Where("at < ?", *f.Until)
	}
	if f.CenterID > 0 {
		tx = tx.Where("center_id = ?", f.CenterID)
	}
	if f.Actor != "" {
		tx = tx.Where("actor_name ILIKE ?", "%"+f.Actor+"%")
	}
	return tx
}

// List возвращает страницу записей (новые сверху) и общее число по фильтрам.
func (r *Repository) List(ctx context.Context, f Filter, limit, offset int) ([]Row, int64, error) {
	var total int64
	if err := r.filtered(ctx, f).Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("auditlog: count: %w", err)
	}
	var out []Row
	err := r.filtered(ctx, f).
		Select(`id, at, actor_name, actor_role, ip, device, action, entity_type, entity_id,
			COALESCE(entity_name, '') AS entity_name, before, after, COALESCE(reason, '') AS reason`).
		Order("at DESC, id DESC").Limit(limit).Offset(offset).Scan(&out).Error
	if err != nil {
		return nil, 0, fmt.Errorf("auditlog: list: %w", err)
	}
	return out, total, nil
}

// AllTotal — всего записей в журнале без фильтров.
func (r *Repository) AllTotal(ctx context.Context) (int64, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("audit_log").Count(&n).Error; err != nil {
		return 0, fmt.Errorf("auditlog: all total: %w", err)
	}
	return n, nil
}

// VerifyRow — результат SQL-функции audit_verify().
type VerifyRow struct {
	OK       bool   `gorm:"column:ok"`
	Checked  int64  `gorm:"column:checked"`
	BrokenID *int64 `gorm:"column:broken_id"`
}

// Verify проверяет целостность хеш-цепочки журнала средствами БД (единая канонизация).
func (r *Repository) Verify(ctx context.Context) (VerifyRow, error) {
	var row VerifyRow
	if err := r.db.WithContext(ctx).Raw("SELECT ok, checked, broken_id FROM audit_verify()").Scan(&row).Error; err != nil {
		return VerifyRow{}, fmt.Errorf("auditlog: verify: %w", err)
	}
	return row, nil
}

// DistinctActions — уникальные действия журнала по алфавиту (для выпадающего фильтра).
func (r *Repository) DistinctActions(ctx context.Context) ([]string, error) {
	var actions []string
	err := r.db.WithContext(ctx).Table("audit_log").Distinct("action").Order("action").Pluck("action", &actions).Error
	if err != nil {
		return nil, fmt.Errorf("auditlog: actions: %w", err)
	}
	return actions, nil
}

// CenterActions — уникальные действия журнала центра по алфавиту (выпадающий фильтр).
func (r *Repository) CenterActions(ctx context.Context, centerID int64) ([]string, error) {
	var actions []string
	err := r.db.WithContext(ctx).Table("audit_log").Where("center_id = ?", centerID).
		Distinct("action").Order("action").Pluck("action", &actions).Error
	if err != nil {
		return nil, fmt.Errorf("auditlog: center actions: %w", err)
	}
	return actions, nil
}
