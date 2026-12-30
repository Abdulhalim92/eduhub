package catalog

import (
	"context"
	"errors"
	"fmt"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Repository — доступ к опубликованным филиалам и заявкам. Центры/группы читаются сырым SQL.
type Repository struct {
	db *gorm.DB
}

// NewRepository создаёт репозиторий каталога.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// ModuleCRMEnabled сообщает, включён ли модуль CRM тарифом центра (для зачисления заявки).
func (r *Repository) ModuleCRMEnabled(ctx context.Context, tx *gorm.DB, centerID int64) (bool, error) {
	var row struct {
		On bool `gorm:"column:module_crm"`
	}
	res := tx.WithContext(ctx).Raw(
		"SELECT p.module_crm FROM centers c JOIN plans p ON p.id = c.plan_id WHERE c.id = ?", centerID).Scan(&row)
	if res.Error != nil {
		return false, fmt.Errorf("catalog: module crm: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return false, apierr.NotFound("Центр не найден")
	}
	return row.On, nil
}

// CreateStudent создаёт ученика центра (зачисление заявки) и возвращает id.
func (r *Repository) CreateStudent(ctx context.Context, tx *gorm.DB, centerID int64, name string, groupID *int64) (int64, error) {
	var id int64
	err := tx.WithContext(ctx).Raw(
		`INSERT INTO students (center_id, name, phone, status, group_id, joined_at, created_at, updated_at)
		 VALUES (?, ?, '', 'active', ?, now(), now(), now()) RETURNING id`, centerID, name, groupID).Scan(&id).Error
	if err != nil {
		return 0, fmt.Errorf("catalog: create student: %w", err)
	}
	return id, nil
}

// FindOrCreateAccount возвращает id аккаунта по телефону, создавая его при отсутствии.
func (r *Repository) FindOrCreateAccount(ctx context.Context, tx *gorm.DB, phone, displayName string) (int64, error) {
	var id int64
	res := tx.WithContext(ctx).Raw("SELECT id FROM accounts WHERE phone = ?", phone).Scan(&id)
	if res.Error != nil {
		return 0, fmt.Errorf("catalog: find account: %w", res.Error)
	}
	if res.RowsAffected > 0 && id != 0 {
		return id, nil
	}
	err := tx.WithContext(ctx).Raw(
		`INSERT INTO accounts (phone, display_name, locale, status, created_at, updated_at)
		 VALUES (?, ?, 'ru', 'active', now(), now()) RETURNING id`, phone, displayName).Scan(&id).Error
	if err != nil {
		return 0, fmt.Errorf("catalog: create account: %w", err)
	}
	return id, nil
}

// EnsureParentMembership создаёт членство роли parent для аккаунта в центре, если его ещё нет.
func (r *Repository) EnsureParentMembership(ctx context.Context, tx *gorm.DB, accountID, centerID int64) error {
	var n int64
	if err := tx.WithContext(ctx).Table("memberships").
		Where("account_id = ? AND tenant_id = ? AND role = 'parent'", accountID, centerID).Count(&n).Error; err != nil {
		return fmt.Errorf("catalog: membership check: %w", err)
	}
	if n > 0 {
		return nil
	}
	err := tx.WithContext(ctx).Exec(
		`INSERT INTO memberships (account_id, tenant_id, role, status, created_by, created_at)
		 VALUES (?, ?, 'parent', 'active', 'enrollment', now())`, accountID, centerID).Error
	if err != nil {
		return fmt.Errorf("catalog: create membership: %w", err)
	}
	return nil
}

// CreateGuardian связывает аккаунт родителя с учеником.
func (r *Repository) CreateGuardian(ctx context.Context, tx *gorm.DB, centerID, studentID, accountID int64) error {
	err := tx.WithContext(ctx).Exec(
		`INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status, created_by, created_at)
		 VALUES (?, ?, ?, 'parent', 'active', 'enrollment', now())`, centerID, studentID, accountID).Error
	if err != nil {
		return fmt.Errorf("catalog: create guardian: %w", err)
	}
	return nil
}

// BranchRow — опубликованный филиал с данными центра и направлением.
type BranchRow struct {
	CenterID  int64   `gorm:"column:center_id"`
	Center    string  `gorm:"column:center"`
	Branch    string  `gorm:"column:branch"`
	City      string  `gorm:"column:city"`
	District  string  `gorm:"column:district"`
	Address   string  `gorm:"column:address"`
	Phone     string  `gorm:"column:phone"`
	Lat       float64 `gorm:"column:lat"`
	Lng       float64 `gorm:"column:lng"`
	DescRu    string  `gorm:"column:desc_ru"`
	DescTj    string  `gorm:"column:desc_tj"`
	Direction string  `gorm:"column:direction"`
}

// BranchFilter — фильтры каталога.
type BranchFilter struct {
	Direction string
	City      string
	Query     string
}

// PublishedBranches возвращает опубликованные филиалы активных центров с учётом фильтров (BR-017).
func (r *Repository) PublishedBranches(ctx context.Context, f BranchFilter) ([]BranchRow, error) {
	q := r.db.WithContext(ctx).Table("branch_submissions AS b").
		Select(`b.center_id, c.name AS center, COALESCE(br.name, '') AS branch, b.city, b.district, b.address, b.phone,
			b.geo_lat AS lat, b.geo_lng AS lng, b.desc_ru, b.desc_tj, COALESCE(p.direction, '') AS direction`).
		Joins("JOIN centers c ON c.id = b.center_id AND c.status = 'active'").
		Joins("LEFT JOIN branches br ON br.id = b.branch_id").
		Joins("LEFT JOIN center_profiles p ON p.center_id = b.center_id").
		Where("b.status = 'published'")
	if f.City != "" {
		q = q.Where("b.city = ?", f.City)
	}
	if f.Direction != "" {
		q = q.Where("p.direction = ?", f.Direction)
	}
	if f.Query != "" {
		like := "%" + f.Query + "%"
		q = q.Where("c.name ILIKE ? OR br.name ILIKE ? OR b.address ILIKE ?", like, like, like)
	}
	var out []BranchRow
	if err := q.Order("c.name, br.name").Scan(&out).Error; err != nil {
		return nil, fmt.Errorf("catalog: branches: %w", err)
	}
	return out, nil
}

// Directions возвращает направления опубликованных центров.
func (r *Repository) Directions(ctx context.Context) ([]string, error) {
	var out []string
	err := r.db.WithContext(ctx).Table("branch_submissions AS b").
		Joins("JOIN center_profiles p ON p.center_id = b.center_id").
		Where("b.status = 'published' AND p.direction <> ''").
		Distinct("p.direction").Order("p.direction").Pluck("p.direction", &out).Error
	if err != nil {
		return nil, fmt.Errorf("catalog: directions: %w", err)
	}
	return out, nil
}

// Cities возвращает города опубликованных филиалов.
func (r *Repository) Cities(ctx context.Context) ([]string, error) {
	var out []string
	err := r.db.WithContext(ctx).Table("branch_submissions").
		Where("status = 'published'").Distinct("city").Order("city").Pluck("city", &out).Error
	if err != nil {
		return nil, fmt.Errorf("catalog: cities: %w", err)
	}
	return out, nil
}

// CenterPublic — срез центра для валидации заявки.
type CenterPublic struct {
	ID        int64  `gorm:"column:id"`
	Name      string `gorm:"column:name"`
	Status    string `gorm:"column:status"`
	Published int64  `gorm:"column:published"`
}

// CenterForLead возвращает центр и число его опубликованных филиалов (для проверки заявки).
func (r *Repository) CenterForLead(ctx context.Context, tx *gorm.DB, id int64) (*CenterPublic, error) {
	var c CenterPublic
	res := tx.WithContext(ctx).Table("centers c").
		Select("c.id, c.name, c.status, (SELECT count(*) FROM branch_submissions b WHERE b.center_id = c.id AND b.status = 'published') AS published").
		Where("c.id = ?", id).Scan(&c)
	if res.Error != nil {
		return nil, fmt.Errorf("catalog: center for lead: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Центр не найден")
	}
	return &c, nil
}

// GroupInCenter проверяет, что группа принадлежит центру.
func (r *Repository) GroupInCenter(ctx context.Context, tx *gorm.DB, centerID, groupID int64) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Table("groups").Where("id = ? AND center_id = ?", groupID, centerID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("catalog: group: %w", err)
	}
	return n > 0, nil
}

// Center читает статус центра (для управления заявками).
func (r *Repository) Center(ctx context.Context, tx *gorm.DB, id int64) (string, string, bool, error) {
	var row struct {
		Name   string `gorm:"column:name"`
		Status string `gorm:"column:status"`
	}
	res := tx.WithContext(ctx).Table("centers").Select("name, status").Where("id = ?", id).Scan(&row)
	if res.Error != nil {
		return "", "", false, fmt.Errorf("catalog: center: %w", res.Error)
	}
	return row.Name, row.Status, res.RowsAffected > 0, nil
}

// --- заявки ---

// CreateLead вставляет заявку.
func (r *Repository) CreateLead(ctx context.Context, tx *gorm.DB, l *Lead) error {
	if err := tx.WithContext(ctx).Create(l).Error; err != nil {
		return fmt.Errorf("catalog: create lead: %w", err)
	}
	return nil
}

// FindLead возвращает заявку центра или NOT_FOUND.
func (r *Repository) FindLead(ctx context.Context, tx *gorm.DB, tenantID int64, branchID *int64, id int64) (*Lead, error) {
	var l Lead
	err := access.LeadsIn(tx.WithContext(ctx), branchID, "group_id").First(&l, "id = ? AND tenant_id = ?", id, tenantID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Заявка не найдена")
	}
	if err != nil {
		return nil, fmt.Errorf("catalog: find lead: %w", err)
	}
	return &l, nil
}

// SaveLead сохраняет заявку.
func (r *Repository) SaveLead(ctx context.Context, tx *gorm.DB, l *Lead) error {
	if err := tx.WithContext(ctx).Save(l).Error; err != nil {
		return fmt.Errorf("catalog: save lead: %w", err)
	}
	return nil
}

// Leads возвращает заявки центра (опционально по статусу), новые сверху.
func (r *Repository) Leads(ctx context.Context, tenantID int64, branchID *int64, status string) ([]Lead, error) {
	q := access.LeadsIn(r.db.WithContext(ctx), branchID, "group_id").Where("tenant_id = ?", tenantID)
	if status != "" {
		q = q.Where("status = ?", status)
	}
	var out []Lead
	if err := q.Order("id DESC").Find(&out).Error; err != nil {
		return nil, fmt.Errorf("catalog: leads: %w", err)
	}
	return out, nil
}

// ActiveGroupInScope — активная группа центра в области роли (администратор — свой филиал).
func (r *Repository) ActiveGroupInScope(ctx context.Context, tx *gorm.DB, tenantID int64, branchID *int64, groupID int64) (bool, error) {
	var n int64
	q := access.GroupsIn(tx.WithContext(ctx).Table("groups"), branchID, "branch_id").Where("id = ? AND center_id = ? AND status = 'active'", groupID, tenantID)
	if err := q.Count(&n).Error; err != nil {
		return false, fmt.Errorf("catalog: lead group: %w", err)
	}
	return n > 0, nil
}

// LockLeadKey — транзакционная блокировка по ключу дубля заявки (BR-056).
func (r *Repository) LockLeadKey(ctx context.Context, tx *gorm.DB, key string) error {
	if err := tx.WithContext(ctx).Exec(`SELECT pg_advisory_xact_lock(hashtext(?))`, key).Error; err != nil {
		return fmt.Errorf("catalog: lead lock: %w", err)
	}
	return nil
}

// OpenDuplicate — открытая заявка центра с тем же телефоном и именем ребёнка (nameLower — в нижнем регистре);
// found=false — нет.
func (r *Repository) OpenDuplicate(ctx context.Context, tx *gorm.DB, tenantID int64, phone, nameLower string) (Lead, bool, error) {
	var l Lead
	res := tx.WithContext(ctx).Where(`tenant_id = ? AND phone = ? AND lower(regexp_replace(btrim(name), '\s+', ' ', 'g')) = ?
		AND status NOT IN ('enrolled', 'lost')`, tenantID, phone, nameLower).Order("id").Limit(1).Find(&l)
	if res.Error != nil {
		return l, false, fmt.Errorf("catalog: find duplicate: %w", res.Error)
	}
	return l, res.RowsAffected > 0, nil
}

// AccountContact — телефон и имя аккаунта.
func (r *Repository) AccountContact(ctx context.Context, tx *gorm.DB, accountID int64) (accountContact, error) {
	var acc accountContact
	if err := tx.WithContext(ctx).Raw(`SELECT phone, display_name FROM accounts WHERE id = ?`, accountID).Scan(&acc).Error; err != nil {
		return acc, fmt.Errorf("catalog: account: %w", err)
	}
	return acc, nil
}

// requests — до 50 заявок по фиксированному условию модуля, новые сверху. Условие собирается только в этом
// файле: снаружи SQL не передаётся.
func (r *Repository) requests(ctx context.Context, cond string, args ...any) ([]myRequestRow, error) {
	var rows []myRequestRow
	if err := r.db.WithContext(ctx).Raw(`SELECT l.id, l.tenant_id, c.name AS center_name, l.group_id, COALESCE(g.name, '') AS group_name,
		l.name, l.status, l.trial_date, l.created_at FROM catalog_leads l JOIN centers c ON c.id = l.tenant_id
		LEFT JOIN groups g ON g.id = l.group_id WHERE `+cond+` ORDER BY l.created_at DESC, l.id DESC LIMIT 50`, args...).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("catalog: my requests: %w", err)
	}
	return rows, nil
}

// MyRequest — заявка по id для ответа заявителю; nil — нет.
func (r *Repository) MyRequest(ctx context.Context, leadID int64) (*myRequestRow, error) {
	rows, err := r.requests(ctx, "l.id = ?", leadID)
	if err != nil || len(rows) == 0 {
		return nil, err
	}
	return &rows[0], nil
}

// MyRequests — заявки родителя: оставленные из приложения и с телефоном его аккаунта.
func (r *Repository) MyRequests(ctx context.Context, accountID int64) ([]myRequestRow, error) {
	return r.requests(ctx, "(l.account_id = ? OR l.phone = (SELECT phone FROM accounts WHERE id = ?))", accountID, accountID)
}

// LockLead блокирует заявку центра.
func (r *Repository) LockLead(ctx context.Context, tx *gorm.DB, tenantID, leadID int64) error {
	if err := tx.WithContext(ctx).Exec(`SELECT 1 FROM catalog_leads WHERE id = ? AND tenant_id = ? FOR UPDATE`, leadID, tenantID).Error; err != nil {
		return fmt.Errorf("catalog: lock lead: %w", err)
	}
	return nil
}
