package acquiring

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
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

// StudentCharge — сумма и оплачено по начислению ученика центра; found=false — нет.
func (r *Repository) StudentCharge(ctx context.Context, tx *gorm.DB, centerID, studentID, chargeID int64) (chargeDebt, bool, error) {
	var ch chargeDebt
	res := tx.WithContext(ctx).Table("charges").Select("total_somoni, paid_somoni").
		Where("id = ? AND center_id = ? AND student_id = ?", chargeID, centerID, studentID).Scan(&ch)
	if res.Error != nil {
		return ch, false, fmt.Errorf("acquiring: charge: %w", res.Error)
	}
	return ch, res.RowsAffected > 0, nil
}

// ActiveConnection — последнее активное подключение центра; nil — нет.
func (r *Repository) ActiveConnection(ctx context.Context, tx *gorm.DB, centerID int64) (*Connection, error) {
	var conn Connection
	err := tx.WithContext(ctx).Where("center_id = ? AND active", centerID).Order("id DESC").Take(&conn).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("acquiring: connection: %w", err)
	}
	return &conn, nil
}

// ExpireOpenIntents закрывает неоплаченные намерения плательщика по начислению как «Истекло».
func (r *Repository) ExpireOpenIntents(ctx context.Context, tx *gorm.DB, chargeID, accountID int64) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE acquiring_intents SET status = 'expired' WHERE charge_id = ? AND payer_account_id = ? AND status = 'created'`,
		chargeID, accountID).Error; err != nil {
		return fmt.Errorf("acquiring: expire previous: %w", err)
	}
	return nil
}

// CreateIntent сохраняет намерение оплаты.
func (r *Repository) CreateIntent(ctx context.Context, tx *gorm.DB, in *Intent) error {
	if err := tx.WithContext(ctx).Create(in).Error; err != nil {
		return fmt.Errorf("acquiring: create intent: %w", err)
	}
	return nil
}

// PayerIntent — намерение плательщика по ребёнку; nil — нет.
func (r *Repository) PayerIntent(ctx context.Context, accountID, studentID, intentID int64) (*Intent, error) {
	var in Intent
	err := r.db.WithContext(ctx).Where("id = ? AND student_id = ? AND payer_account_id = ?", intentID, studentID, accountID).Take(&in).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("acquiring: intent: %w", err)
	}
	return &in, nil
}

// ExpireIntent переводит неоплаченное намерение в «Истекло».
func (r *Repository) ExpireIntent(ctx context.Context, intentID int64) error {
	if err := r.db.WithContext(ctx).Model(&Intent{}).Where("id = ? AND status = 'created'", intentID).Update("status", IntentExpired).Error; err != nil {
		return fmt.Errorf("acquiring: expire intent: %w", err)
	}
	return nil
}

// PaymentURL — адрес страницы оплаты подключения.
func (r *Repository) PaymentURL(ctx context.Context, connectionID int64) (string, error) {
	var u string
	if err := r.db.WithContext(ctx).Table("acquiring_connections").Select("payment_url").Where("id = ?", connectionID).Scan(&u).Error; err != nil {
		return "", fmt.Errorf("acquiring: payment url: %w", err)
	}
	return u, nil
}

// IntentByOrderForUpdate — намерение центра по номеру заказа под блокировкой; nil — нет.
func (r *Repository) IntentByOrderForUpdate(ctx context.Context, tx *gorm.DB, centerID int64, orderRef string) (*Intent, error) {
	var in Intent
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).Where("order_ref = ? AND center_id = ?", orderRef, centerID).Take(&in).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("acquiring: intent by order: %w", err)
	}
	return &in, nil
}

// SaveIntent сохраняет изменённое намерение.
func (r *Repository) SaveIntent(ctx context.Context, tx *gorm.DB, in *Intent) error {
	if err := tx.WithContext(ctx).Save(in).Error; err != nil {
		return fmt.Errorf("acquiring: save intent: %w", err)
	}
	return nil
}
