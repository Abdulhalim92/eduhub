package settings

import (
	"context"
	"errors"
	"fmt"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Row — строка таблицы platform_settings.
type Row struct {
	Key   string `gorm:"column:key;primaryKey"`
	Value string `gorm:"column:value"`
}

// TableName задаёт имя таблицы для GORM.
func (Row) TableName() string { return "platform_settings" }

// Repository хранит настройки платформы (ключ-значение).
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий настроек.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// All возвращает сохранённые значения настроек (ключ → значение).
func (r *Repository) All(ctx context.Context) (map[string]string, error) {
	var rows []Row
	if err := r.db.WithContext(ctx).Find(&rows).Error; err != nil {
		return nil, fmt.Errorf("settings: all: %w", err)
	}
	out := make(map[string]string, len(rows))
	for _, row := range rows {
		out[row.Key] = row.Value
	}
	return out, nil
}

// Value возвращает сохранённое значение настройки и признак наличия.
func (r *Repository) Value(ctx context.Context, key string) (string, bool, error) {
	var row Row
	err := r.db.WithContext(ctx).First(&row, "key = ?", key).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return "", false, nil
	}
	if err != nil {
		return "", false, fmt.Errorf("settings: value: %w", err)
	}
	return row.Value, true, nil
}

// UpsertTx сохраняет значение настройки (вставка или обновление по ключу) в транзакции.
func (r *Repository) UpsertTx(ctx context.Context, tx *gorm.DB, key, value string) error {
	err := tx.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "key"}},
		DoUpdates: clause.Assignments(map[string]any{"value": value, "updated_at": gorm.Expr("now()")}),
	}).Create(&Row{Key: key, Value: value}).Error
	if err != nil {
		return fmt.Errorf("settings: upsert: %w", err)
	}
	return nil
}
