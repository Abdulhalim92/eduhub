package auth

import (
	"context"
	"fmt"
	"time"
)

// StaffCredential — учётка сотрудника с данными сотрудника и центра для входа по паролю.
type StaffCredential struct {
	CredentialID      int64     `gorm:"column:credential_id"`
	PasswordHash      string    `gorm:"column:password_hash"`
	MustChange        bool      `gorm:"column:must_change"`
	IssuedAt          time.Time `gorm:"column:issued_at"`
	StaffID           int64     `gorm:"column:staff_id"`
	CenterID          int64     `gorm:"column:center_id"`
	CenterName        string    `gorm:"column:center_name"`
	CenterStatus      string    `gorm:"column:center_status"`
	SubscriptionState string    `gorm:"column:subscription_state"`
	Name              string    `gorm:"column:name"`
	Role              string    `gorm:"column:role"`
	Status            string    `gorm:"column:status"`
	AccountID         *int64    `gorm:"column:account_id"`
}

// StaffCredentialByLogin возвращает учётку сотрудника по логину или (nil, nil).
func (r *Repository) StaffCredentialByLogin(ctx context.Context, login string) (*StaffCredential, error) {
	var out []StaffCredential
	err := r.db.WithContext(ctx).Raw(`SELECT ac.id AS credential_id, ac.password_hash, ac.must_change, ac.issued_at,
		s.id AS staff_id, s.center_id, c.name AS center_name, c.status AS center_status, c.subscription_state,
		s.name, s.role, s.status, s.account_id
		FROM access_credentials ac
		JOIN staff s ON s.id = ac.owner_id
		JOIN centers c ON c.id = s.center_id
		WHERE ac.owner_kind = 'staff' AND ac.login = ?`, login).Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("auth: staff credential: %w", err)
	}
	if len(out) == 0 {
		return nil, nil
	}
	return &out[0], nil
}

// SetStaffPassword сохраняет новый хеш и снимает обязательную смену пароля.
func (r *Repository) SetStaffPassword(ctx context.Context, credentialID int64, hash string) error {
	if err := r.db.WithContext(ctx).Exec(
		"UPDATE access_credentials SET password_hash = ?, must_change = FALSE WHERE id = ?", hash, credentialID).Error; err != nil {
		return fmt.Errorf("auth: set staff password: %w", err)
	}
	return nil
}

// StaffStatus возвращает статус сотрудника ("" — не найден).
func (r *Repository) StaffStatus(ctx context.Context, staffID int64) (string, error) {
	var out []string
	if err := r.db.WithContext(ctx).Raw("SELECT status FROM staff WHERE id = ?", staffID).Scan(&out).Error; err != nil {
		return "", fmt.Errorf("auth: staff status: %w", err)
	}
	if len(out) == 0 {
		return "", nil
	}
	return out[0], nil
}
