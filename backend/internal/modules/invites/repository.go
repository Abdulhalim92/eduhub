package invites

import (
	"context"
	"errors"
	"fmt"
	"time"

	"gorm.io/gorm"
)

// Repository — доступ к данным приглашений.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий приглашений.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// LockCenter блокирует строку центра (FOR UPDATE); found=false — центра нет.
func (r *Repository) LockCenter(ctx context.Context, tx *gorm.DB, centerID int64) (name, status string, found bool, err error) {
	var c struct {
		Name   string `gorm:"column:name"`
		Status string `gorm:"column:status"`
	}
	res := tx.WithContext(ctx).Raw(`SELECT name, status FROM centers WHERE id = ? FOR UPDATE`, centerID).Scan(&c)
	if res.Error != nil {
		return "", "", false, fmt.Errorf("invites: lock center: %w", res.Error)
	}
	return c.Name, c.Status, res.RowsAffected > 0, nil
}

// SeatsTaken — занятые места по лимиту сотрудников: активные + ожидающие непросроченные приглашения, и лимит
// тарифа. Вызывающий держит блокировку строки центра.
func (r *Repository) SeatsTaken(ctx context.Context, tx *gorm.DB, centerID int64) (used, limit int, err error) {
	var row struct {
		Used    int `gorm:"column:used"`
		Pending int `gorm:"column:pending"`
		Limit   int `gorm:"column:limit_staff"`
	}
	if err := tx.WithContext(ctx).Raw(`SELECT c.staff_used AS used, p.limit_staff,
		(SELECT count(*) FROM staff_invites i WHERE i.center_id = c.id AND i.status = 'invited' AND i.expires_at > now()) AS pending
		FROM centers c JOIN plans p ON p.id = c.plan_id WHERE c.id = ?`, centerID).Scan(&row).Error; err != nil {
		return 0, 0, fmt.Errorf("invites: seats: %w", err)
	}
	return row.Used + row.Pending, row.Limit, nil
}

// ActiveAccountByPhone — активный аккаунт по номеру телефона; found=false — нет.
func (r *Repository) ActiveAccountByPhone(ctx context.Context, tx *gorm.DB, phone string) (int64, bool, error) {
	var id int64
	res := tx.WithContext(ctx).Raw(`SELECT id FROM accounts WHERE phone = ? AND status = 'active'`, phone).Scan(&id)
	if res.Error != nil {
		return 0, false, fmt.Errorf("invites: account: %w", res.Error)
	}
	return id, res.RowsAffected > 0, nil
}

// BranchInCenter — филиал принадлежит центру.
func (r *Repository) BranchInCenter(ctx context.Context, tx *gorm.DB, centerID, branchID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("branches").Where("id = ? AND center_id = ?", branchID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("invites: branch: %w", err)
	}
	return n > 0, nil
}

// IsStaff — человек (по аккаунту или телефону) уже в штате центра (не уволен).
func (r *Repository) IsStaff(ctx context.Context, tx *gorm.DB, centerID, accountID int64, phone string) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("staff").Where("center_id = ? AND status <> 'dismissed' AND (account_id = ? OR phone = ?)", centerID, accountID, phone).
		Count(&n).Error; err != nil {
		return false, fmt.Errorf("invites: staff exists: %w", err)
	}
	return n > 0, nil
}

// HasPending — у аккаунта есть ожидающее непросроченное приглашение в центр.
func (r *Repository) HasPending(ctx context.Context, tx *gorm.DB, centerID, accountID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("staff_invites").Where("center_id = ? AND account_id = ? AND status = 'invited' AND expires_at > now()", centerID, accountID).
		Count(&n).Error; err != nil {
		return false, fmt.Errorf("invites: pending: %w", err)
	}
	return n > 0, nil
}

// Insert сохраняет приглашение; возвращает id.
func (r *Repository) Insert(ctx context.Context, tx *gorm.DB, n newInvite) (int64, error) {
	var id int64
	if err := tx.WithContext(ctx).Raw(`INSERT INTO staff_invites (center_id, account_id, role, branch_id, invited_by, invited_at, expires_at)
		VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id`, n.CenterID, n.AccountID, n.Role, n.BranchID, n.InvitedBy, n.InvitedAt, n.ExpiresAt).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("invites: insert: %w", err)
	}
	return id, nil
}

const selectSQL = `SELECT i.id, i.center_id, c.name AS center_name, i.role, i.branch_id, COALESCE(b.name, '') AS branch_name,
	COALESCE(NULLIF(a.display_name, ''), a.phone) AS invitee_name, a.phone, i.invited_by, i.invited_at, i.expires_at,
	i.responded_at, CASE WHEN i.status = 'invited' AND i.expires_at <= now() THEN 'expired' ELSE i.status END AS status
	FROM staff_invites i JOIN centers c ON c.id = i.center_id JOIN accounts a ON a.id = i.account_id
	LEFT JOIN branches b ON b.id = i.branch_id`

// list — приглашения по фиксированному условию модуля (новые сначала); просроченное ожидающее отдаётся со
// статусом expired. Условие собирается только в этом файле: снаружи SQL не передаётся.
func (r *Repository) list(ctx context.Context, cond string, args ...any) ([]inviteRow, error) {
	var rows []inviteRow
	if err := r.db.WithContext(ctx).Raw(selectSQL+" WHERE "+cond+" ORDER BY i.invited_at DESC, i.id DESC", args...).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("invites: list: %w", err)
	}
	return rows, nil
}

// Invite — приглашение по id; nil — нет.
func (r *Repository) Invite(ctx context.Context, id int64) (*inviteRow, error) {
	rows, err := r.list(ctx, "i.id = ?", id)
	if err != nil || len(rows) == 0 {
		return nil, err
	}
	return &rows[0], nil
}

// CenterInvites — приглашения центра по статусу: пусто — все; invited — ожидающие непросроченные; expired —
// истёкшие, в том числе ещё не обработанные задачей; прочие статусы — точное совпадение.
func (r *Repository) CenterInvites(ctx context.Context, centerID int64, status string) ([]inviteRow, error) {
	switch status {
	case "":
		return r.list(ctx, "i.center_id = ?", centerID)
	case StatusInvited:
		return r.list(ctx, "i.center_id = ? AND i.status = 'invited' AND i.expires_at > now()", centerID)
	case StatusExpired:
		return r.list(ctx, "i.center_id = ? AND (i.status = 'expired' OR (i.status = 'invited' AND i.expires_at <= now()))", centerID)
	default:
		return r.list(ctx, "i.center_id = ? AND i.status = ?", centerID, status)
	}
}

// PendingForAccount — ожидающие непросроченные приглашения аккаунта.
func (r *Repository) PendingForAccount(ctx context.Context, accountID int64) ([]inviteRow, error) {
	return r.list(ctx, "i.account_id = ? AND i.status = 'invited' AND i.expires_at > now()", accountID)
}

func (r *Repository) lockInvite(ctx context.Context, tx *gorm.DB, cond string, args ...any) (*Invite, error) {
	var inv Invite
	err := tx.WithContext(ctx).Raw(`SELECT id, center_id, account_id, role, branch_id, status, expires_at FROM staff_invites WHERE `+cond+` FOR UPDATE`, args...).Take(&inv).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("invites: invite: %w", err)
	}
	return &inv, nil
}

// CenterInviteForUpdate — приглашение центра под блокировкой; nil — нет.
func (r *Repository) CenterInviteForUpdate(ctx context.Context, tx *gorm.DB, centerID, inviteID int64) (*Invite, error) {
	return r.lockInvite(ctx, tx, "id = ? AND center_id = ?", inviteID, centerID)
}

// AccountInviteForUpdate — приглашение аккаунта под блокировкой; nil — нет.
func (r *Repository) AccountInviteForUpdate(ctx context.Context, tx *gorm.DB, accountID, inviteID int64) (*Invite, error) {
	return r.lockInvite(ctx, tx, "id = ? AND account_id = ?", inviteID, accountID)
}

// InviteCenter — центр приглашения аккаунта (без блокировки); found=false — нет.
func (r *Repository) InviteCenter(ctx context.Context, tx *gorm.DB, inviteID, accountID int64) (int64, bool, error) {
	var centerID int64
	res := tx.WithContext(ctx).Raw(`SELECT center_id FROM staff_invites WHERE id = ? AND account_id = ?`, inviteID, accountID).Scan(&centerID)
	if res.Error != nil {
		return 0, false, fmt.Errorf("invites: invite center: %w", res.Error)
	}
	return centerID, res.RowsAffected > 0, nil
}

// SetStatus закрывает приглашение статусом.
func (r *Repository) SetStatus(ctx context.Context, tx *gorm.DB, id int64, status string) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE staff_invites SET status = ?, responded_at = now() WHERE id = ?`, status, id).Error; err != nil {
		return fmt.Errorf("invites: close: %w", err)
	}
	return nil
}

// Account — телефон и имя аккаунта (имя пусто — телефон).
func (r *Repository) Account(ctx context.Context, tx *gorm.DB, accountID int64) (accountBrief, error) {
	var acc accountBrief
	if err := tx.WithContext(ctx).Raw(`SELECT phone, COALESCE(NULLIF(display_name, ''), phone) AS name FROM accounts WHERE id = ?`, accountID).Scan(&acc).Error; err != nil {
		return acc, fmt.Errorf("invites: account: %w", err)
	}
	return acc, nil
}

// AcceptInvite создаёт сотрудника и активное членство с ролью и филиалом, увеличивает staff_used центра и
// связывает приглашение с сотрудником.
func (r *Repository) AcceptInvite(ctx context.Context, tx *gorm.DB, inv *Invite, acc accountBrief) error {
	db := tx.WithContext(ctx)
	var staffID int64
	if err := db.Raw(`INSERT INTO staff (center_id, name, role, phone, status, account_id, hired_at)
		VALUES (?, ?, ?, ?, 'active', ?, now()) RETURNING id`, inv.CenterID, acc.Name, inv.Role, acc.Phone, inv.AccountID).Scan(&staffID).Error; err != nil {
		return fmt.Errorf("invites: staff: %w", err)
	}
	if err := db.Exec(`INSERT INTO memberships (account_id, tenant_id, role, status, branch_id, created_by)
		VALUES (?, ?, ?, 'active', ?, 'invite')
		ON CONFLICT (account_id, tenant_id, role) DO UPDATE SET status = 'active', branch_id = EXCLUDED.branch_id`,
		inv.AccountID, inv.CenterID, inv.Role, inv.BranchID).Error; err != nil {
		return fmt.Errorf("invites: membership: %w", err)
	}
	if err := db.Exec(`UPDATE centers SET staff_used = staff_used + 1, updated_at = now() WHERE id = ?`, inv.CenterID).Error; err != nil {
		return fmt.Errorf("invites: staff used: %w", err)
	}
	if err := db.Exec(`UPDATE staff_invites SET staff_id = ? WHERE id = ?`, staffID, inv.ID).Error; err != nil {
		return fmt.Errorf("invites: link staff: %w", err)
	}
	return nil
}

func (r *Repository) expire(ctx context.Context, tx *gorm.DB, cond string, args ...any) ([]Invite, error) {
	var rows []Invite
	if err := tx.WithContext(ctx).Raw(`UPDATE staff_invites SET status = 'expired', responded_at = now()
		WHERE status = 'invited' AND expires_at <= now() AND `+cond+` RETURNING id, center_id, account_id, role`, args...).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("invites: expire: %w", err)
	}
	return rows, nil
}

// ExpireOverdueOf переводит просроченные ожидающие приглашения аккаунта в центр в «Истекло»; возвращает их.
func (r *Repository) ExpireOverdueOf(ctx context.Context, tx *gorm.DB, centerID, accountID int64) ([]Invite, error) {
	return r.expire(ctx, tx, "center_id = ? AND account_id = ?", centerID, accountID)
}

// ExpireDue переводит все ожидающие приглашения со сроком не позже now в «Истекло»; возвращает их.
func (r *Repository) ExpireDue(ctx context.Context, tx *gorm.DB, now time.Time) ([]Invite, error) {
	return r.expire(ctx, tx, "expires_at <= ?", now)
}

// CountDue — число ожидающих приглашений со сроком до now.
func (r *Repository) CountDue(ctx context.Context, tx *gorm.DB, now time.Time) (int64, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("staff_invites").Where("status = 'invited' AND expires_at <= ?", now).Count(&n).Error; err != nil {
		return 0, fmt.Errorf("invites: due: %w", err)
	}
	return n, nil
}
