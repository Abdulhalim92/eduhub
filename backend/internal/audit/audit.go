// Package audit пишет неизменяемый журнал аудита (BR-010, NFR-SEC-020):
// денежные, тарифные и правовые действия фиксируются с «было → стало» и причиной.
// Запись идёт в переданный *gorm.DB — для денежных операций это транзакция вызова (money.md).
package audit

import (
	"context"
	"encoding/json"
	"fmt"
	"strconv"
	"time"

	"gorm.io/gorm"
)

// Entry — строка журнала аудита (таблица audit_log, только добавление).
type Entry struct {
	ID         int64           `gorm:"column:id;primaryKey"`
	At         time.Time       `gorm:"column:at"`
	ActorName  string          `gorm:"column:actor_name"`
	ActorRole  string          `gorm:"column:actor_role"`
	IP         *string         `gorm:"column:ip"`
	Device     *string         `gorm:"column:device"`
	Action     string          `gorm:"column:action"`
	EntityType string          `gorm:"column:entity_type"`
	EntityID   *string         `gorm:"column:entity_id"`
	EntityName *string         `gorm:"column:entity_name"`
	Before     json.RawMessage `gorm:"column:before;type:jsonb"`
	After      json.RawMessage `gorm:"column:after;type:jsonb"`
	Reason     *string         `gorm:"column:reason"`
	CenterID   *int64          `gorm:"column:center_id"`
}

// TableName задаёт имя таблицы для GORM.
func (Entry) TableName() string { return "audit_log" }

// Actor — кто совершил действие (ФИО, роль, IP, устройство). UID — идентификатор пользователя;
// по нему определяется авторство действий (например, самосверка платежа, BR-040). 0 — актор без
// учётной записи (система, публичный вызов).
type Actor struct {
	Name   string
	Role   string
	IP     string
	Device string
	UID    int64
}

// Event — описание аудируемого действия.
type Event struct {
	Actor      Actor
	Action     string // напр. plan.created, plan.updated, center.manager_changed
	EntityType string // plan | center | user
	EntityID   string
	EntityName string
	Before     any
	After      any
	Reason     string
	// CenterID — центр записи (журнал центра, BR-060); 0 — определить автоматически: из сущности
	// «центр» (EntityID), иначе из контекста запроса (WithCenter), иначе запись платформы без центра.
	CenterID int64
}

type centerKey struct{}

// WithCenter кладёт в контекст центр запроса: записи аудита без явного центра относятся к нему.
func WithCenter(ctx context.Context, centerID int64) context.Context {
	return context.WithValue(ctx, centerKey{}, centerID)
}

// CenterFrom читает центр запроса из контекста; ok=false — центра нет.
func CenterFrom(ctx context.Context) (int64, bool) {
	id, ok := ctx.Value(centerKey{}).(int64)
	return id, ok && id > 0
}

// resolveCenter определяет центр записи: явный, из сущности «центр», из контекста.
func resolveCenter(ctx context.Context, ev Event) *int64 {
	if ev.CenterID > 0 {
		id := ev.CenterID
		return &id
	}
	if ev.EntityType == "center" {
		if id, err := strconv.ParseInt(ev.EntityID, 10, 64); err == nil && id > 0 {
			return &id
		}
	}
	if id, ok := CenterFrom(ctx); ok {
		return &id
	}
	return nil
}

// Recorder пишет события в журнал.
type Recorder struct{}

// New создаёт Recorder.
func New() *Recorder { return &Recorder{} }

// Log добавляет запись в журнал. db может быть транзакцией вызывающей операции.
func (r *Recorder) Log(ctx context.Context, db *gorm.DB, ev Event) error {
	before, err := marshal(ev.Before)
	if err != nil {
		return fmt.Errorf("audit: before: %w", err)
	}
	after, err := marshal(ev.After)
	if err != nil {
		return fmt.Errorf("audit: after: %w", err)
	}
	entry := Entry{
		At:         time.Now().UTC(),
		ActorName:  ev.Actor.Name,
		ActorRole:  ev.Actor.Role,
		IP:         ptr(ev.Actor.IP),
		Device:     ptr(ev.Actor.Device),
		Action:     ev.Action,
		EntityType: ev.EntityType,
		EntityID:   ptr(ev.EntityID),
		EntityName: ptr(ev.EntityName),
		Before:     before,
		After:      after,
		Reason:     ptr(ev.Reason),
		CenterID:   resolveCenter(ctx, ev),
	}
	// Для событий центра без явного имени подставляем название центра из той же транзакции,
	// чтобы лента активности (GET /centers/activity) показывала его единообразно со всеми
	// событиями (balance.*, invoice.*, integration.toggled имя не передают). Имя фиксируется
	// в строке журнала на момент события (журнал неизменяем, BR-010).
	if entry.EntityName == nil && ev.EntityType == "center" && ev.EntityID != "" {
		name, err := centerName(ctx, db, ev.EntityID)
		if err != nil {
			return fmt.Errorf("audit: center name: %w", err)
		}
		if name != "" {
			entry.EntityName = &name
		}
	}
	if err := db.WithContext(ctx).Create(&entry).Error; err != nil {
		return fmt.Errorf("audit: insert: %w", err)
	}
	return nil
}

// centerName читает название центра по строковому id. Нечисловой id или отсутствие центра —
// пустая строка без ошибки (имя просто не подставляется).
func centerName(ctx context.Context, db *gorm.DB, entityID string) (string, error) {
	id, err := strconv.ParseInt(entityID, 10, 64)
	if err != nil {
		return "", nil
	}
	var name string
	res := db.WithContext(ctx).Table("centers").Select("name").Where("id = ?", id).Limit(1).Scan(&name)
	if res.Error != nil {
		return "", res.Error
	}
	return name, nil
}

func marshal(v any) (json.RawMessage, error) {
	if v == nil {
		return nil, nil
	}
	b, err := json.Marshal(v)
	if err != nil {
		return nil, err
	}
	return b, nil
}

func ptr(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}
