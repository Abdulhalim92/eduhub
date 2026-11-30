package acquiring

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Repository — доступ к данным эквайринга.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий эквайринга.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// CenterExists проверяет, что центр существует (NOT_FOUND иначе).
func (r *Repository) CenterExists(ctx context.Context, centerID int64) error {
	var n int64
	if err := r.db.WithContext(ctx).Table("centers").Where("id = ?", centerID).Count(&n).Error; err != nil {
		return fmt.Errorf("acquiring: center: %w", err)
	}
	if n == 0 {
		return apierr.NotFound("Центр не найден")
	}
	return nil
}

// CreateConnection вставляет подключение.
func (r *Repository) CreateConnection(ctx context.Context, c *Connection) error {
	if err := r.db.WithContext(ctx).Create(c).Error; err != nil {
		return fmt.Errorf("acquiring: create connection: %w", err)
	}
	return nil
}

// ByToken возвращает активное подключение по токену или NOT_FOUND (без раскрытия причины).
func (r *Repository) ByToken(ctx context.Context, token string) (*Connection, error) {
	var c Connection
	err := r.db.WithContext(ctx).First(&c, "conn_token = ? AND active", token).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Подключение не найдено")
	}
	if err != nil {
		return nil, fmt.Errorf("acquiring: by token: %w", err)
	}
	return &c, nil
}

// ListConnections возвращает подключения центра (без секрета).
func (r *Repository) ListConnections(ctx context.Context, centerID int64) ([]Connection, error) {
	var out []Connection
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("acquiring: list connections: %w", err)
	}
	return out, nil
}

// InsertUnmatched пишет неразобранный платёж в переданной транзакции.
func (r *Repository) InsertUnmatched(ctx context.Context, tx *gorm.DB, u *Unmatched) error {
	if err := tx.WithContext(ctx).Create(u).Error; err != nil {
		return fmt.Errorf("acquiring: insert unmatched: %w", err)
	}
	return nil
}

// ListUnmatched возвращает неразобранные платежи центра (новые сверху).
func (r *Repository) ListUnmatched(ctx context.Context, centerID int64) ([]Unmatched, error) {
	var out []Unmatched
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("acquiring: list unmatched: %w", err)
	}
	return out, nil
}
