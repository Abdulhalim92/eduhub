package notify

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к данным уведомлений.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий уведомлений.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// Account — получатель: телефон и локаль (accounts).
type Account struct {
	ID     int64  `gorm:"column:id"`
	Phone  string `gorm:"column:phone"`
	Locale string `gorm:"column:locale"`
}

// FindAccount возвращает получателя или NOT_FOUND.
func (r *Repository) FindAccount(ctx context.Context, tx *gorm.DB, accountID int64) (*Account, error) {
	var a Account
	res := tx.WithContext(ctx).Table("accounts").Select("id, phone, locale").Where("id = ?", accountID).Scan(&a)
	if res.Error != nil {
		return nil, fmt.Errorf("notify: account: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Получатель не найден")
	}
	return &a, nil
}

// CreateIfAbsent вставляет уведомление идемпотентно по event_key. created=false — уже было (дедуп).
func (r *Repository) CreateIfAbsent(ctx context.Context, tx *gorm.DB, n *Notification) (created bool, err error) {
	res := tx.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(n)
	if res.Error != nil {
		return false, fmt.Errorf("notify: create: %w", res.Error)
	}
	return res.RowsAffected == 1, nil
}

// ByEventKey возвращает уведомление по ключу события.
func (r *Repository) ByEventKey(ctx context.Context, tx *gorm.DB, eventKey string) (*Notification, error) {
	var n Notification
	err := tx.WithContext(ctx).First(&n, "event_key = ?", eventKey).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Уведомление не найдено")
	}
	if err != nil {
		return nil, fmt.Errorf("notify: by event: %w", err)
	}
	return &n, nil
}

// Save сохраняет изменения уведомления.
func (r *Repository) Save(ctx context.Context, tx *gorm.DB, n *Notification) error {
	if err := tx.WithContext(ctx).Save(n).Error; err != nil {
		return fmt.Errorf("notify: save: %w", err)
	}
	return nil
}

// Failed возвращает неотправленные уведомления (для повтора).
func (r *Repository) Failed(ctx context.Context) ([]Notification, error) {
	var out []Notification
	err := r.db.WithContext(ctx).Where("status = ?", StatusFailed).Order("id").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("notify: failed: %w", err)
	}
	return out, nil
}

// ListByAccount возвращает уведомления получателя (новые сверху).
func (r *Repository) ListByAccount(ctx context.Context, accountID int64) ([]Notification, error) {
	var out []Notification
	err := r.db.WithContext(ctx).Where("account_id = ?", accountID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("notify: list: %w", err)
	}
	return out, nil
}
