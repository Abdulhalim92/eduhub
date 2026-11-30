package inventory

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Repository — доступ к данным инвентаря.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий инвентаря.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// ModuleEnabled сообщает, включён ли модуль инвентаря тарифом центра. Нет центра → NOT_FOUND.
func (r *Repository) ModuleEnabled(ctx context.Context, tx *gorm.DB, centerID int64) (bool, error) {
	var row struct {
		On bool `gorm:"column:module_inventory"`
	}
	res := tx.WithContext(ctx).Raw(
		"SELECT p.module_inventory FROM centers c JOIN plans p ON p.id = c.plan_id WHERE c.id = ?", centerID).Scan(&row)
	if res.Error != nil {
		return false, fmt.Errorf("inventory: module flag: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return false, apierr.NotFound("Центр не найден")
	}
	return row.On, nil
}

// HolderInCenter проверяет, что держатель (ученик или сотрудник) принадлежит центру.
func (r *Repository) HolderInCenter(ctx context.Context, tx *gorm.DB, centerID int64, kind string, holderID int64) (bool, error) {
	table := "students"
	if kind == HolderStaff {
		table = "staff"
	}
	var n int64
	if err := tx.WithContext(ctx).Table(table).Where("id = ? AND center_id = ?", holderID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("inventory: holder: %w", err)
	}
	return n > 0, nil
}

// CreateAsset вставляет актив.
func (r *Repository) CreateAsset(ctx context.Context, tx *gorm.DB, a *Asset) error {
	if err := tx.WithContext(ctx).Create(a).Error; err != nil {
		return fmt.Errorf("inventory: create asset: %w", err)
	}
	return nil
}

// FindAsset возвращает актив центра или NOT_FOUND.
func (r *Repository) FindAsset(ctx context.Context, tx *gorm.DB, centerID, id int64) (*Asset, error) {
	var a Asset
	err := tx.WithContext(ctx).First(&a, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Актив не найден")
	}
	if err != nil {
		return nil, fmt.Errorf("inventory: find asset: %w", err)
	}
	return &a, nil
}

// SaveAsset сохраняет изменения актива.
func (r *Repository) SaveAsset(ctx context.Context, tx *gorm.DB, a *Asset) error {
	if err := tx.WithContext(ctx).Save(a).Error; err != nil {
		return fmt.Errorf("inventory: save asset: %w", err)
	}
	return nil
}

// ListAssets возвращает активы центра (новые сверху).
func (r *Repository) ListAssets(ctx context.Context, centerID int64) ([]Asset, error) {
	var out []Asset
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("inventory: list assets: %w", err)
	}
	return out, nil
}

// CreateIssue вставляет выдачу.
func (r *Repository) CreateIssue(ctx context.Context, tx *gorm.DB, i *AssetIssue) error {
	if err := tx.WithContext(ctx).Create(i).Error; err != nil {
		return fmt.Errorf("inventory: create issue: %w", err)
	}
	return nil
}

// FindIssue возвращает выдачу центра или NOT_FOUND.
func (r *Repository) FindIssue(ctx context.Context, tx *gorm.DB, centerID, id int64) (*AssetIssue, error) {
	var i AssetIssue
	err := tx.WithContext(ctx).First(&i, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Выдача не найдена")
	}
	if err != nil {
		return nil, fmt.Errorf("inventory: find issue: %w", err)
	}
	return &i, nil
}

// SaveIssue сохраняет изменения выдачи.
func (r *Repository) SaveIssue(ctx context.Context, tx *gorm.DB, i *AssetIssue) error {
	if err := tx.WithContext(ctx).Save(i).Error; err != nil {
		return fmt.Errorf("inventory: save issue: %w", err)
	}
	return nil
}

// Outstanding возвращает невозвращённые выдачи центра (контроль возврата).
func (r *Repository) Outstanding(ctx context.Context, centerID int64) ([]AssetIssue, error) {
	var out []AssetIssue
	err := r.db.WithContext(ctx).Where("center_id = ? AND status = ?", centerID, IssueActive).Order("id").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("inventory: outstanding: %w", err)
	}
	return out, nil
}
