package rewards

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к данным заказов наград.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий заказов наград.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// StudentInCenter — ученик принадлежит центру.
func (r *Repository) StudentInCenter(ctx context.Context, centerID, studentID int64) (bool, error) {
	var n int64
	if err := r.db.WithContext(ctx).Table("students").Where("id = ? AND center_id = ?", studentID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("rewards: student: %w", err)
	}
	return n > 0, nil
}

// RewardForUpdate — награда центра под блокировкой; nil — нет.
func (r *Repository) RewardForUpdate(ctx context.Context, tx *gorm.DB, centerID, rewardID int64) (*rewardRow, error) {
	var row rewardRow
	err := tx.WithContext(ctx).Table("rewards").Clauses(clause.Locking{Strength: "UPDATE"}).
		Where("id = ? AND center_id = ?", rewardID, centerID).Take(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("rewards: reward: %w", err)
	}
	return &row, nil
}

// AdjustStock меняет остаток награды с ограниченным количеством на delta.
func (r *Repository) AdjustStock(ctx context.Context, tx *gorm.DB, rewardID int64, delta int) error {
	if err := tx.WithContext(ctx).Exec("UPDATE rewards SET remaining = remaining + ?, updated_at = now() WHERE id = ? AND remaining IS NOT NULL",
		delta, rewardID).Error; err != nil {
		return fmt.Errorf("rewards: stock: %w", err)
	}
	return nil
}

// CreateOrder сохраняет заказ.
func (r *Repository) CreateOrder(ctx context.Context, tx *gorm.DB, o *Order) error {
	if err := tx.WithContext(ctx).Create(o).Error; err != nil {
		return fmt.Errorf("rewards: create order: %w", err)
	}
	return nil
}

// SaveOrder сохраняет изменённый заказ.
func (r *Repository) SaveOrder(ctx context.Context, tx *gorm.DB, o *Order) error {
	if err := tx.WithContext(ctx).Save(o).Error; err != nil {
		return fmt.Errorf("rewards: save order: %w", err)
	}
	return nil
}

// CenterOrderForUpdate — заказ центра под блокировкой в области роли (администратор — ученики своего филиала,
// BR-038) и название награды; nil — нет. branchID — область роли (access.BranchFilter: nil — весь центр).
func (r *Repository) CenterOrderForUpdate(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, orderID int64) (*Order, string, error) {
	var o Order
	q := tx.WithContext(ctx).Table("reward_orders").Select("reward_orders.*").
		Joins("JOIN students st ON st.id = reward_orders.student_id").
		Where("reward_orders.id = ? AND reward_orders.center_id = ?", orderID, centerID)
	q = access.StudentsIn(q, branchID, "st.")
	err := q.Clauses(clause.Locking{Strength: "UPDATE", Table: clause.Table{Name: "reward_orders"}}).Take(&o).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, "", nil
	}
	if err != nil {
		return nil, "", fmt.Errorf("rewards: order: %w", err)
	}
	var name string
	if err := tx.WithContext(ctx).Table("rewards").Select("name").Where("id = ?", o.RewardID).Scan(&name).Error; err != nil {
		return nil, "", fmt.Errorf("rewards: reward name: %w", err)
	}
	return &o, name, nil
}

// PointsBalance — действующие баллы ученика в центре.
func (r *Repository) PointsBalance(ctx context.Context, centerID, studentID int64) (int, error) {
	var n int
	if err := r.db.WithContext(ctx).Table("point_lots").Select("COALESCE(sum(remaining), 0)").
		Where("center_id = ? AND student_id = ? AND remaining > 0 AND (expires_at IS NULL OR expires_at > now())", centerID, studentID).
		Scan(&n).Error; err != nil {
		return 0, fmt.Errorf("rewards: balance: %w", err)
	}
	return n, nil
}

// ActiveRewards — активные награды центра с ненулевым остатком, по цене.
func (r *Repository) ActiveRewards(ctx context.Context, centerID int64) ([]rewardRow, error) {
	var rows []rewardRow
	if err := r.db.WithContext(ctx).Table("rewards").
		Where("center_id = ? AND status = 'active' AND (remaining IS NULL OR remaining > 0)", centerID).Order("price, id").Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("rewards: catalog: %w", err)
	}
	return rows, nil
}

// StudentOrders — заказы ученика, новые сверху.
func (r *Repository) StudentOrders(ctx context.Context, studentID int64) ([]orderRow, error) {
	var rows []orderRow
	if err := r.db.WithContext(ctx).Table("reward_orders o").Select("o.*, r.name AS reward_name, '' AS student_name").
		Joins("JOIN rewards r ON r.id = o.reward_id").Where("o.student_id = ?", studentID).
		Order("o.created_at DESC, o.id DESC").Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("rewards: my orders: %w", err)
	}
	return rows, nil
}

// CenterOrders — заказы центра в области роли по статусу (пусто — все): число и страница. branchID — область роли (access.BranchFilter: nil — весь центр).
func (r *Repository) CenterOrders(ctx context.Context, centerID int64, branchID *int64, status string, p httpx.Page) (int64, []orderRow, error) {
	base := func() *gorm.DB {
		q := r.db.WithContext(ctx).Table("reward_orders o").Joins("JOIN students st ON st.id = o.student_id").Where("o.center_id = ?", centerID)
		q = access.StudentsIn(q, branchID, "st.")
		if status != "" {
			q = q.Where("o.status = ?", status)
		}
		return q
	}
	var total int64
	if err := base().Count(&total).Error; err != nil {
		return 0, nil, fmt.Errorf("rewards: count: %w", err)
	}
	var rows []orderRow
	if err := base().Select("o.*, r.name AS reward_name, st.name AS student_name").Joins("JOIN rewards r ON r.id = o.reward_id").
		Order("o.created_at DESC, o.id DESC").Limit(p.PageSize).Offset(p.Offset()).Scan(&rows).Error; err != nil {
		return 0, nil, fmt.Errorf("rewards: orders: %w", err)
	}
	return total, rows, nil
}
