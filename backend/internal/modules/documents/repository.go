package documents

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"gorm.io/gorm"
)

// Repository читает данные для документов.
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий документов.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение (транзакции сервиса).
func (r *Repository) DB() *gorm.DB { return r.db }

func found(err error) (bool, error) {
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return false, nil
	}
	return err == nil, err
}

// Receipt — платёж центра; studentID > 0 сужает до платежей ученика, branch — филиал сотрудника.
func (r *Repository) Receipt(ctx context.Context, centerID, studentID, paymentID int64, branch *int64) (*receiptRow, error) {
	q := r.db.WithContext(ctx).Table("payments p").
		Select(`p.id, p.receipt_no, p.purpose, p.method, p.status, p.lessons, p.cashier_name, p.created_at,
			p.refunded_at, p.refund_reason, p.card_last4, p.tx_no, p.amount_somoni, p.discount_somoni, p.final_somoni,
			s.name AS student_name, COALESCE(g.name, '') AS group_name,
			c.name AS center_name, c.city AS center_city, c.phone AS center_phone`).
		Joins("JOIN students s ON s.id = p.student_id").
		Joins("JOIN centers c ON c.id = p.center_id").
		Joins("LEFT JOIN groups g ON g.id = p.group_id").
		Where("p.id = ? AND p.center_id = ?", paymentID, centerID)
	if studentID > 0 {
		q = q.Where("p.student_id = ?", studentID)
	}
	q = access.StudentsIn(q, branch, "s.")
	var row receiptRow
	ok, err := found(q.Take(&row).Error)
	if err != nil {
		return nil, fmt.Errorf("documents: receipt: %w", err)
	}
	if !ok {
		return nil, nil
	}
	return &row, nil
}

// Invoice — счёт платформы; centerID nil — любой центр (SuperAdmin).
func (r *Repository) Invoice(ctx context.Context, centerID *int64, id string) (*invoiceRow, error) {
	q := r.db.WithContext(ctx).Table("invoices i").
		Select(`i.id, i.center_id, i.purpose, i.status, i.issued_at, i.due_at, i.paid_at, i.amount_somoni,
			c.name AS center_name, c.city AS center_city, c.phone AS center_phone, c.owner AS center_owner`).
		Joins("JOIN centers c ON c.id = i.center_id").Where("i.id = ?", id)
	if centerID != nil {
		q = q.Where("i.center_id = ?", *centerID)
	}
	var row invoiceRow
	ok, err := found(q.Take(&row).Error)
	if err != nil {
		return nil, fmt.Errorf("documents: invoice: %w", err)
	}
	if !ok {
		return nil, nil
	}
	return &row, nil
}

// Teacher — преподаватель центра.
func (r *Repository) Teacher(ctx context.Context, centerID, staffID int64) (*teacherRow, error) {
	var row teacherRow
	ok, err := found(r.db.WithContext(ctx).Table("staff st").Select("st.name, c.name AS center_name").
		Joins("JOIN centers c ON c.id = st.center_id").
		Where("st.id = ? AND st.center_id = ? AND st.role = 'teacher'", staffID, centerID).Take(&row).Error)
	if err != nil {
		return nil, fmt.Errorf("documents: teacher: %w", err)
	}
	if !ok {
		return nil, nil
	}
	return &row, nil
}

// Payouts — выплаты преподавателю за период [since, until), по дате выплаты.
func (r *Repository) Payouts(ctx context.Context, centerID, staffID int64, since, until *time.Time) ([]payoutRow, error) {
	q := r.db.WithContext(ctx).Table("salary_payouts").Select("period, paid_at, paid_by, method, amount_somoni").
		Where("center_id = ? AND teacher_id = ?", centerID, staffID)
	if since != nil {
		q = q.Where("paid_at >= ?", *since)
	}
	if until != nil {
		q = q.Where("paid_at < ?", *until)
	}
	var rows []payoutRow
	if err := q.Order("paid_at, id").Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("documents: payouts: %w", err)
	}
	return rows, nil
}

// Child — ребёнок центра, его группа и шаблон договора центра.
func (r *Repository) Child(ctx context.Context, centerID, studentID int64) (*childRow, error) {
	var row childRow
	ok, err := found(r.db.WithContext(ctx).Table("students s").
		Select("s.name, g.name AS group_name, g.price_somoni, c.name AS center_name, c.contract_template").
		Joins("JOIN centers c ON c.id = s.center_id").
		Joins("LEFT JOIN groups g ON g.id = s.group_id").
		Where("s.id = ? AND s.center_id = ?", studentID, centerID).Take(&row).Error)
	if err != nil {
		return nil, fmt.Errorf("documents: child: %w", err)
	}
	if !ok {
		return nil, nil
	}
	return &row, nil
}

// AccountName — отображаемое имя аккаунта ("" — не задано).
func (r *Repository) AccountName(ctx context.Context, accountID int64) (string, error) {
	var name string
	if err := r.db.WithContext(ctx).Table("accounts").Select("display_name").Where("id = ?", accountID).Limit(1).Scan(&name).Error; err != nil {
		return "", fmt.Errorf("documents: account: %w", err)
	}
	return name, nil
}

// ContractTemplate — шаблон договора центра и название центра.
func (r *Repository) ContractTemplate(ctx context.Context, tx *gorm.DB, centerID int64) (text, name string, err error) {
	var row struct {
		Text string `gorm:"column:contract_template"`
		Name string `gorm:"column:name"`
	}
	ok, err := found(tx.WithContext(ctx).Table("centers").Select("contract_template, name").Where("id = ?", centerID).Take(&row).Error)
	if err != nil {
		return "", "", fmt.Errorf("documents: contract template: %w", err)
	}
	if !ok {
		return "", "", errNoCenter
	}
	return row.Text, row.Name, nil
}

// SetContractTemplate сохраняет шаблон договора центра.
func (r *Repository) SetContractTemplate(ctx context.Context, tx *gorm.DB, centerID int64, text string) error {
	if err := tx.WithContext(ctx).Exec("UPDATE centers SET contract_template = ?, updated_at = now() WHERE id = ?", text, centerID).Error; err != nil {
		return fmt.Errorf("documents: set contract template: %w", err)
	}
	return nil
}
