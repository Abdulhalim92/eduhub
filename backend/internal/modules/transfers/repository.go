package transfers

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к данным заявок о переводе.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий заявок.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// ChargeExists — есть начисление (ученик, группа, месяц) в центре.
func (r *Repository) ChargeExists(ctx context.Context, tx *gorm.DB, centerID, studentID, groupID int64, period time.Time) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("charges").Where("center_id = ? AND student_id = ? AND group_id = ? AND period = ?",
		centerID, studentID, groupID, period).Count(&n).Error; err != nil {
		return false, fmt.Errorf("transfers: charge: %w", err)
	}
	return n > 0, nil
}

// UploadedFileExists — загруженный файл центра существует.
func (r *Repository) UploadedFileExists(ctx context.Context, tx *gorm.DB, centerID, fileID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("files").Where("id = ? AND center_id = ? AND status = 'uploaded'", fileID, centerID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("transfers: file: %w", err)
	}
	return n > 0, nil
}

// PaymentTxExists — номер транзакции уже внесён платежом в центре.
func (r *Repository) PaymentTxExists(ctx context.Context, tx *gorm.DB, centerID int64, txNo string) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("payments").Where("center_id = ? AND tx_no = ?", centerID, txNo).Count(&n).Error; err != nil {
		return false, fmt.Errorf("transfers: payment tx: %w", err)
	}
	return n > 0, nil
}

// Insert сохраняет заявку; inserted=false — действующая заявка с тем же номером (частичный UNIQUE).
func (r *Repository) Insert(ctx context.Context, tx *gorm.DB, req *TransferRequest) (bool, error) {
	res := tx.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(req)
	if res.Error != nil {
		return false, fmt.Errorf("transfers: create: %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// ParentRequestForUpdate — заявка родителя по ребёнку под блокировкой; nil — нет.
func (r *Repository) ParentRequestForUpdate(ctx context.Context, tx *gorm.DB, accountID, studentID, requestID int64) (*TransferRequest, error) {
	var req TransferRequest
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).
		Where("id = ? AND student_id = ? AND parent_account_id = ?", requestID, studentID, accountID).Take(&req).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("transfers: request: %w", err)
	}
	return &req, nil
}

// CenterRequestForUpdate — заявка центра под блокировкой в области роли (администратор и кассир — ученики
// своего филиала, BR-038); nil — нет. branchID — область роли (access.BranchFilter: nil — весь центр).
func (r *Repository) CenterRequestForUpdate(ctx context.Context, tx *gorm.DB, centerID int64, branchID *int64, requestID int64) (*TransferRequest, error) {
	var req TransferRequest
	q := tx.WithContext(ctx).Table("transfer_requests").Select("transfer_requests.*").
		Joins("JOIN students st ON st.id = transfer_requests.student_id").
		Where("transfer_requests.id = ? AND transfer_requests.center_id = ?", requestID, centerID)
	q = access.StudentsIn(q, branchID, "st.")
	err := q.Clauses(clause.Locking{Strength: "UPDATE", Table: clause.Table{Name: "transfer_requests"}}).Take(&req).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("transfers: request: %w", err)
	}
	return &req, nil
}

// Save сохраняет изменённую заявку.
func (r *Repository) Save(ctx context.Context, tx *gorm.DB, req *TransferRequest) error {
	if err := tx.WithContext(ctx).Save(req).Error; err != nil {
		return fmt.Errorf("transfers: save: %w", err)
	}
	return nil
}

func (r *Repository) page(base func() *gorm.DB, p httpx.Page) (int64, []requestRow, error) {
	var total int64
	if err := base().Count(&total).Error; err != nil {
		return 0, nil, fmt.Errorf("transfers: count: %w", err)
	}
	var rows []requestRow
	if err := base().Select("tr.*, st.name AS student_name, g.name AS group_name").Joins("JOIN groups g ON g.id = tr.group_id").
		Order("tr.created_at DESC, tr.id DESC").Limit(p.PageSize).Offset(p.Offset()).Scan(&rows).Error; err != nil {
		return 0, nil, fmt.Errorf("transfers: list: %w", err)
	}
	return total, rows, nil
}

// ParentRequests — заявки родителя по ребёнку: число и страница.
func (r *Repository) ParentRequests(ctx context.Context, accountID, studentID int64, p httpx.Page) (int64, []requestRow, error) {
	return r.page(func() *gorm.DB {
		return r.db.WithContext(ctx).Table("transfer_requests tr").Joins("JOIN students st ON st.id = tr.student_id").
			Where("tr.student_id = ? AND tr.parent_account_id = ?", studentID, accountID)
	}, p)
}

// CenterRequests — заявки центра в области роли; status пусто — все. branchID — область роли (access.BranchFilter: nil — весь центр).
func (r *Repository) CenterRequests(ctx context.Context, centerID int64, branchID *int64, status string, p httpx.Page) (int64, []requestRow, error) {
	return r.page(func() *gorm.DB {
		q := r.db.WithContext(ctx).Table("transfer_requests tr").Joins("JOIN students st ON st.id = tr.student_id").Where("tr.center_id = ?", centerID)
		q = access.StudentsIn(q, branchID, "st.")
		if status != "" {
			q = q.Where("tr.status = ?", status)
		}
		return q
	}, p)
}
