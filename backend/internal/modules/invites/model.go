// Package invites — приглашения в штат центра по логину существующего аккаунта (BR-041, SYS-ACC-040).
// Приглашение резервирует место по лимиту сотрудников тарифа наравне с активным сотрудником (BR-023); членство и
// карточка сотрудника создаются только при принятии, поэтому непринятое приглашение прав роли не даёт.
// Проверка лимита сериализована блокировкой строки центра — той же, что держит применение лимитов тарифа.
package invites

import "time"

// Статусы приглашения (85-states, «Сотрудник центра»).
const (
	StatusInvited  = "invited"
	StatusAccepted = "accepted"
	StatusDeclined = "declined"
	StatusRevoked  = "revoked"
	StatusExpired  = "expired"
)

// TTL — срок ответа на приглашение (BR-041).
const TTL = 7 * 24 * time.Hour

var roleLabels = map[string]string{"teacher": "Преподаватель", "admin": "Администратор", "cashier": "Кассир"}

// Invite — строка staff_invites, нужная для переходов.
type Invite struct {
	ID        int64     `gorm:"column:id"`
	CenterID  int64     `gorm:"column:center_id"`
	AccountID int64     `gorm:"column:account_id"`
	Role      string    `gorm:"column:role"`
	BranchID  *int64    `gorm:"column:branch_id"`
	Status    string    `gorm:"column:status"`
	ExpiresAt time.Time `gorm:"column:expires_at"`
}

// newInvite — приглашение для записи.
type newInvite struct {
	CenterID  int64
	AccountID int64
	Role      string
	BranchID  *int64
	InvitedBy string
	InvitedAt time.Time
	ExpiresAt time.Time
}

// accountBrief — телефон и отображаемое имя аккаунта.
type accountBrief struct {
	Phone string `gorm:"column:phone"`
	Name  string `gorm:"column:name"`
}

// inviteRow — приглашение с названиями центра и филиала и данными приглашённого; status — с учётом срока.
type inviteRow struct {
	ID          int64      `gorm:"column:id"`
	CenterID    int64      `gorm:"column:center_id"`
	CenterName  string     `gorm:"column:center_name"`
	Role        string     `gorm:"column:role"`
	BranchID    *int64     `gorm:"column:branch_id"`
	BranchName  string     `gorm:"column:branch_name"`
	InviteeName string     `gorm:"column:invitee_name"`
	Phone       string     `gorm:"column:phone"`
	InvitedBy   string     `gorm:"column:invited_by"`
	InvitedAt   time.Time  `gorm:"column:invited_at"`
	ExpiresAt   time.Time  `gorm:"column:expires_at"`
	RespondedAt *time.Time `gorm:"column:responded_at"`
	Status      string     `gorm:"column:status"`
}
