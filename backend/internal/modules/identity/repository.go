package identity

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к аккаунтам, членствам и кодам входа. Ученики/центры читаются сырым SQL.
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий identity.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// --- OTP ---

// Otp возвращает код входа по номеру (nil — нет).
func (r *Repository) Otp(ctx context.Context, tx *gorm.DB, phone string) (*OtpCode, error) {
	var o OtpCode
	err := tx.WithContext(ctx).First(&o, "phone = ?", phone).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("identity: otp: %w", err)
	}
	return &o, nil
}

// SaveOtp вставляет/обновляет код входа (upsert по телефону).
func (r *Repository) SaveOtp(ctx context.Context, tx *gorm.DB, o *OtpCode) error {
	err := tx.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "phone"}},
		DoUpdates: clause.AssignmentColumns([]string{"code_hash", "expires_at", "attempts", "requested_at"}),
	}).Create(o).Error
	if err != nil {
		return fmt.Errorf("identity: save otp: %w", err)
	}
	return nil
}

// SaveOtpAttempts обновляет счётчик попыток.
func (r *Repository) SaveOtpAttempts(ctx context.Context, tx *gorm.DB, phone string, attempts int) error {
	err := tx.WithContext(ctx).Model(&OtpCode{}).Where("phone = ?", phone).Update("attempts", attempts).Error
	if err != nil {
		return fmt.Errorf("identity: otp attempts: %w", err)
	}
	return nil
}

// DeleteOtp гасит код после успешного входа.
func (r *Repository) DeleteOtp(ctx context.Context, tx *gorm.DB, phone string) error {
	if err := tx.WithContext(ctx).Delete(&OtpCode{}, "phone = ?", phone).Error; err != nil {
		return fmt.Errorf("identity: delete otp: %w", err)
	}
	return nil
}

// --- аккаунты ---

// AccountByPhone возвращает аккаунт по телефону (nil — нет).
func (r *Repository) AccountByPhone(ctx context.Context, tx *gorm.DB, phone string) (*Account, error) {
	var a Account
	err := tx.WithContext(ctx).First(&a, "phone = ?", phone).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("identity: account by phone: %w", err)
	}
	return &a, nil
}

// AccountIDByDigits находит аккаунт по цифрам телефона (без форматирования) — для привязки Telegram.
func (r *Repository) AccountIDByDigits(ctx context.Context, digits string) (int64, bool, error) {
	var id int64
	res := r.db.WithContext(ctx).Table("accounts").Select("id").
		Where("regexp_replace(phone, '\\D', '', 'g') = ?", digits).Limit(1).Scan(&id)
	if res.Error != nil {
		return 0, false, fmt.Errorf("identity: account by digits: %w", res.Error)
	}
	return id, res.RowsAffected > 0, nil
}

// AccountByID возвращает аккаунт по id (nil — нет).
func (r *Repository) AccountByID(ctx context.Context, id int64) (*Account, error) {
	var a Account
	err := r.db.WithContext(ctx).First(&a, "id = ?", id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("identity: account by id: %w", err)
	}
	return &a, nil
}

// CreateAccount вставляет аккаунт.
func (r *Repository) CreateAccount(ctx context.Context, tx *gorm.DB, a *Account) error {
	if err := tx.WithContext(ctx).Create(a).Error; err != nil {
		return fmt.Errorf("identity: create account: %w", err)
	}
	return nil
}

// --- авто-привязка учеников по телефону ---

// UnlinkedStudent — ученик с совпавшим телефоном, ещё не привязанный к аккаунту.
type UnlinkedStudent struct {
	ID        int64      `gorm:"column:id"`
	CenterID  int64      `gorm:"column:center_id"`
	Name      string     `gorm:"column:name"`
	Status    string     `gorm:"column:status"`
	BirthDate *time.Time `gorm:"column:birth_date"`
}

// UnlinkedStudentsByDigits ищет непривязанных учеников по цифрам телефона (без форматирования).
func (r *Repository) UnlinkedStudentsByDigits(ctx context.Context, tx *gorm.DB, digits string) ([]UnlinkedStudent, error) {
	var out []UnlinkedStudent
	err := tx.WithContext(ctx).Table("students").
		Select("id, center_id, name, status, birth_date").
		Where("account_id IS NULL AND regexp_replace(phone, '\\D', '', 'g') = ?", digits).
		Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("identity: unlinked students: %w", err)
	}
	return out, nil
}

// StaffMember — активный сотрудник центра с совпавшим телефоном для авто-привязки членства.
type StaffMember struct {
	ID       int64  `gorm:"column:id"`
	CenterID int64  `gorm:"column:center_id"`
	Name     string `gorm:"column:name"`
	Role     string `gorm:"column:role"`
}

// StaffByDigits ищет активных сотрудников по цифрам телефона (без форматирования). Роли teacher/admin
// совпадают с ролями членства; manager в членствах кабинета не представлен и пропускается.
func (r *Repository) StaffByDigits(ctx context.Context, tx *gorm.DB, digits string) ([]StaffMember, error) {
	var out []StaffMember
	err := tx.WithContext(ctx).Table("staff").
		Select("id, center_id, name, role").
		Where("status = 'active' AND role IN ('teacher', 'admin', 'cashier') AND regexp_replace(phone, '\\D', '', 'g') = ?", digits).
		Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("identity: staff by digits: %w", err)
	}
	return out, nil
}

// StaffSuspendedByPhone сообщает, что сотрудник центра с этим телефоном приостановлен по лимиту
// тарифа (BR-044) и активной записи с тем же телефоном и ролью нет.
func (r *Repository) StaffSuspendedByPhone(ctx context.Context, tx *gorm.DB, centerID int64, digits, role string) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Raw(`SELECT count(*) FROM staff
		WHERE center_id = ? AND role = ? AND status = 'suspended' AND regexp_replace(phone, '\D', '', 'g') = ?
		AND NOT EXISTS (SELECT 1 FROM staff a WHERE a.center_id = ? AND a.role = ? AND a.status = 'active'
			AND regexp_replace(a.phone, '\D', '', 'g') = ?)`,
		centerID, role, digits, centerID, role, digits).Scan(&n).Error
	if err != nil {
		return false, fmt.Errorf("identity: staff suspended: %w", err)
	}
	return n > 0, nil
}

// ChildSelfLoginAge возвращает порог возраста самостоятельного входа ребёнка из настроек платформы
// (BR-036). При отсутствии/некорректности настройки — значение по умолчанию 8 (как в settings).
func (r *Repository) ChildSelfLoginAge(ctx context.Context, tx *gorm.DB) int {
	const def = 8
	var row struct {
		Value string `gorm:"column:value"`
	}
	res := tx.WithContext(ctx).Table("platform_settings").Select("value").
		Where("key = ?", "child_self_login_age").Limit(1).Scan(&row)
	if res.Error != nil || res.RowsAffected == 0 {
		return def
	}
	n, err := strconv.Atoi(row.Value)
	if err != nil || n < 5 || n > 18 {
		return def
	}
	return n
}

// LinkStudentAccount привязывает ученика к аккаунту.
func (r *Repository) LinkStudentAccount(ctx context.Context, tx *gorm.DB, studentID, accountID int64) error {
	err := tx.WithContext(ctx).Exec("UPDATE students SET account_id = ?, updated_at = now() WHERE id = ?", accountID, studentID).Error
	if err != nil {
		return fmt.Errorf("identity: link student: %w", err)
	}
	return nil
}

// StudentForAccountCenter возвращает ученика аккаунта в центре (ok=false — нет).
func (r *Repository) StudentForAccountCenter(ctx context.Context, tx *gorm.DB, accountID, centerID int64) (id int64, status string, ok bool, err error) {
	var row struct {
		ID     int64  `gorm:"column:id"`
		Status string `gorm:"column:status"`
	}
	res := tx.WithContext(ctx).Table("students").Select("id, status").
		Where("account_id = ? AND center_id = ?", accountID, centerID).Order("id").Limit(1).Scan(&row)
	if res.Error != nil {
		return 0, "", false, fmt.Errorf("identity: student for account: %w", res.Error)
	}
	return row.ID, row.Status, res.RowsAffected > 0, nil
}

// --- членства ---

// CreateMembershipIfMissing создаёт членство, если такого (account,tenant,role) ещё нет.
func (r *Repository) CreateMembershipIfMissing(ctx context.Context, tx *gorm.DB, m *Membership) error {
	err := tx.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "account_id"}, {Name: "tenant_id"}, {Name: "role"}},
		DoNothing: true,
	}).Create(m).Error
	if err != nil {
		return fmt.Errorf("identity: create membership: %w", err)
	}
	return nil
}

// MembershipRow — членство с названием центра и состоянием центра (для login-block, BR-034).
type MembershipRow struct {
	TenantID          int64  `gorm:"column:tenant_id"`
	TenantName        string `gorm:"column:tenant_name"`
	Role              string `gorm:"column:role"`
	BranchID          *int64 `gorm:"column:branch_id"`
	Status            string `gorm:"column:status"`
	CenterStatus      string `gorm:"column:center_status"`
	SubscriptionState string `gorm:"column:subscription_state"`
}

const membershipSelect = "m.tenant_id, c.name AS tenant_name, m.role, m.branch_id, m.status, " +
	"c.status AS center_status, c.subscription_state"

// Memberships возвращает активные членства аккаунта с названиями центров.
func (r *Repository) Memberships(ctx context.Context, tx *gorm.DB, accountID int64) ([]MembershipRow, error) {
	var out []MembershipRow
	err := tx.WithContext(ctx).Table("memberships AS m").
		Select(membershipSelect).
		Joins("JOIN centers c ON c.id = m.tenant_id").
		Where("m.account_id = ? AND m.status = ?", accountID, MembershipActive).
		Order("m.tenant_id, m.role").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("identity: memberships: %w", err)
	}
	return out, nil
}

// StudentInCenter проверяет, что ученик принадлежит центру, и возвращает его имя.
func (r *Repository) StudentInCenter(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, studentID int64) (string, bool, error) {
	var name string
	res := access.StudentsIn(tx.WithContext(ctx).Table("students"), branchID, "").Select("name").
		Where("id = ? AND center_id = ?", studentID, centerID).Scan(&name)
	if res.Error != nil {
		return "", false, fmt.Errorf("identity: student in center: %w", res.Error)
	}
	return name, res.RowsAffected > 0, nil
}

// UpsertGuardian заводит/реактивирует связь опекуна с учеником.
func (r *Repository) UpsertGuardian(ctx context.Context, tx *gorm.DB, g *StudentGuardian) error {
	var existing StudentGuardian
	err := tx.WithContext(ctx).First(&existing, "student_id = ? AND account_id = ?", g.StudentID, g.AccountID).Error
	if err == nil {
		g.ID = existing.ID
		return tx.WithContext(ctx).Model(&StudentGuardian{}).Where("id = ?", existing.ID).
			Updates(map[string]any{"relation": g.Relation, "status": MembershipActive}).Error
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return fmt.Errorf("identity: find guardian: %w", err)
	}
	if cerr := tx.WithContext(ctx).Create(g).Error; cerr != nil {
		return fmt.Errorf("identity: create guardian: %w", cerr)
	}
	return nil
}

// RevokeGuardian снимает связь опекуна (status=revoked). Возвращает, была ли активная связь.
func (r *Repository) RevokeGuardian(ctx context.Context, tx *gorm.DB, centerID, studentID, accountID int64) (bool, error) {
	res := tx.WithContext(ctx).Model(&StudentGuardian{}).
		Where("tenant_id = ? AND student_id = ? AND account_id = ? AND status = ?", centerID, studentID, accountID, MembershipActive).
		Update("status", MembershipRevoked)
	if res.Error != nil {
		return false, fmt.Errorf("identity: revoke guardian: %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// GuardianInfo — опекун ученика с данными аккаунта.
type GuardianInfo struct {
	AccountID int64     `gorm:"column:account_id"`
	Phone     string    `gorm:"column:phone"`
	Name      string    `gorm:"column:display_name"`
	Relation  string    `gorm:"column:relation"`
	Status    string    `gorm:"column:status"`
	CreatedAt time.Time `gorm:"column:created_at"`
}

// GuardiansOfStudent возвращает опекунов ученика (активные и снятые).
func (r *Repository) GuardiansOfStudent(ctx context.Context, centerID, studentID int64) ([]GuardianInfo, error) {
	var out []GuardianInfo
	err := r.db.WithContext(ctx).Table("student_guardians AS g").
		Select("g.account_id, a.phone, a.display_name, g.relation, g.status, g.created_at").
		Joins("JOIN accounts a ON a.id = g.account_id").
		Where("g.tenant_id = ? AND g.student_id = ?", centerID, studentID).
		Order("g.status, g.id").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("identity: guardians: %w", err)
	}
	return out, nil
}

// ChildCenter — центр ребёнка при активной опеке аккаунта; found=false — опеки нет. Общая проверка
// «родитель видит своего ребёнка» для модулей кабинета родителя.
func (r *Repository) ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error) {
	var tenant int64
	res := r.db.WithContext(ctx).Table("student_guardians").Select("tenant_id").
		Where("account_id = ? AND student_id = ? AND status = 'active'", accountID, studentID).Limit(1).Scan(&tenant)
	if res.Error != nil {
		return 0, false, fmt.Errorf("identity: child center: %w", res.Error)
	}
	return tenant, res.RowsAffected > 0, nil
}

// Membership возвращает конкретное активное членство (nil — нет).
func (r *Repository) Membership(ctx context.Context, tx *gorm.DB, accountID, tenantID int64, role string) (*MembershipRow, error) {
	var out MembershipRow
	res := tx.WithContext(ctx).Table("memberships AS m").
		Select(membershipSelect).
		Joins("JOIN centers c ON c.id = m.tenant_id").
		Where("m.account_id = ? AND m.tenant_id = ? AND m.role = ? AND m.status = ?", accountID, tenantID, role, MembershipActive).
		Scan(&out)
	if res.Error != nil {
		return nil, fmt.Errorf("identity: membership: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, nil
	}
	return &out, nil
}

// PhoneUsedByOther — номер принадлежит другому аккаунту.
func (r *Repository) PhoneUsedByOther(ctx context.Context, tx *gorm.DB, accountID int64, phone string) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("accounts").Where("phone = ? AND id <> ?", phone, accountID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("identity: phone taken: %w", err)
	}
	return n > 0, nil
}

// AccountPhone — текущий номер аккаунта.
func (r *Repository) AccountPhone(ctx context.Context, accountID int64) (string, error) {
	var phone string
	if err := r.db.WithContext(ctx).Table("accounts").Select("phone").Where("id = ?", accountID).Scan(&phone).Error; err != nil {
		return "", fmt.Errorf("identity: account phone: %w", err)
	}
	return phone, nil
}

// PhoneChangeForUpdate — запрос смены номера аккаунта под блокировкой; nil — нет.
func (r *Repository) PhoneChangeForUpdate(ctx context.Context, tx *gorm.DB, accountID int64) (*PhoneChange, error) {
	var pc PhoneChange
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).Where("account_id = ?", accountID).Take(&pc).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("identity: phone request: %w", err)
	}
	return &pc, nil
}

// PhoneChange — запрос смены номера аккаунта; nil — нет.
func (r *Repository) PhoneChange(ctx context.Context, accountID int64) (*PhoneChange, error) {
	var pc PhoneChange
	err := r.db.WithContext(ctx).Where("account_id = ?", accountID).Take(&pc).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("identity: phone request: %w", err)
	}
	return &pc, nil
}

// RecentPhoneChangeTo — код на этот номер недавно (после since) запрашивал другой аккаунт.
func (r *Repository) RecentPhoneChangeTo(ctx context.Context, tx *gorm.DB, phone string, accountID int64, since time.Time) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("phone_change_requests").Where("new_phone = ? AND account_id <> ? AND requested_at > ?", phone, accountID,
		since).Count(&n).Error; err != nil {
		return false, fmt.Errorf("identity: phone recent: %w", err)
	}
	return n > 0, nil
}

// SavePhoneChange сохраняет запрос смены номера (один на аккаунт).
func (r *Repository) SavePhoneChange(ctx context.Context, tx *gorm.DB, pc *PhoneChange) error {
	if err := tx.WithContext(ctx).Save(pc).Error; err != nil {
		return fmt.Errorf("identity: save phone request: %w", err)
	}
	return nil
}

// UpdatePhoneChange меняет поля запроса смены номера (попытки, срок).
func (r *Repository) UpdatePhoneChange(ctx context.Context, accountID int64, upd map[string]any) error {
	if err := r.db.WithContext(ctx).Table("phone_change_requests").Where("account_id = ?", accountID).Updates(upd).Error; err != nil {
		return fmt.Errorf("identity: phone attempts: %w", err)
	}
	return nil
}

// LockAccountPhone блокирует аккаунт и возвращает текущий номер.
func (r *Repository) LockAccountPhone(ctx context.Context, tx *gorm.DB, accountID int64) (string, error) {
	var phone string
	if err := tx.WithContext(ctx).Raw(`SELECT phone FROM accounts WHERE id = ? FOR UPDATE`, accountID).Scan(&phone).Error; err != nil {
		return "", fmt.Errorf("identity: lock account: %w", err)
	}
	return phone, nil
}

// SetAccountPhone меняет номер аккаунта; занятый номер — ошибка уникальности (23505).
func (r *Repository) SetAccountPhone(ctx context.Context, tx *gorm.DB, accountID int64, phone string) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE accounts SET phone = ?, updated_at = now() WHERE id = ?`, phone, accountID).Error; err != nil {
		return fmt.Errorf("identity: update phone: %w", err)
	}
	return nil
}

// DeletePhoneChange удаляет запрос смены номера.
func (r *Repository) DeletePhoneChange(ctx context.Context, tx *gorm.DB, accountID int64) error {
	if err := tx.WithContext(ctx).Exec(`DELETE FROM phone_change_requests WHERE account_id = ?`, accountID).Error; err != nil {
		return fmt.Errorf("identity: delete phone request: %w", err)
	}
	return nil
}
