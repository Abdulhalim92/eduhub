package identity

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/pkg/phone"
	"gorm.io/gorm"
)

// TeacherStaff — сотрудник-преподаватель, найденный для аккаунта.
type TeacherStaff struct {
	ID     int64
	Status string
}

type teacherRow struct {
	ID        int64
	Status    string
	Phone     string
	AccountID *int64
}

// statusRank — предпочтение статуса при нескольких кандидатах: active, затем suspended, затем прочие.
func statusRank(status string) int {
	switch status {
	case "active":
		return 0
	case "suspended":
		return 1
	default:
		return 2
	}
}

func bestTeacher(rows []teacherRow, match func(teacherRow) bool) *teacherRow {
	var best *teacherRow
	for i := range rows {
		if !match(rows[i]) {
			continue
		}
		if best == nil || statusRank(rows[i].Status) < statusRank(best.Status) {
			best = &rows[i]
		}
	}
	return best
}

// ResolveTeacher находит сотрудника-преподавателя центра: сначала по staff.account_id, иначе по
// совпадению нормализованного телефона с привязкой account_id (SYS-ACC-010). Не найден — (nil, nil).
func (r *Repository) ResolveTeacher(ctx context.Context, tx *gorm.DB, centerID, accountID int64, phoneE164 string) (*TeacherStaff, error) {
	var rows []teacherRow
	if err := tx.WithContext(ctx).Raw(`SELECT id, status, phone, account_id FROM staff
		WHERE center_id = ? AND role = 'teacher' AND (account_id = ? OR account_id IS NULL) ORDER BY id`,
		centerID, accountID).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("identity: resolve teacher: %w", err)
	}
	if b := bestTeacher(rows, func(x teacherRow) bool { return x.AccountID != nil }); b != nil {
		return &TeacherStaff{ID: b.ID, Status: b.Status}, nil
	}
	b := bestTeacher(rows, func(x teacherRow) bool {
		_, e164, ok := phone.ParseTJ(x.Phone)
		return ok && e164 == phoneE164
	})
	if b == nil {
		return nil, nil
	}
	if err := tx.WithContext(ctx).Exec("UPDATE staff SET account_id = ?, updated_at = now() WHERE id = ? AND account_id IS NULL",
		accountID, b.ID).Error; err != nil {
		return nil, fmt.Errorf("identity: link teacher account: %w", err)
	}
	return &TeacherStaff{ID: b.ID, Status: b.Status}, nil
}
