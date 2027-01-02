package files

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Repository — доступ к данным файлов.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий файлов.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// CenterStorageUsedGB возвращает учтённый объём хранилища центра (centers.storage_used_gb).
func (r *Repository) CenterStorageUsedGB(ctx context.Context, centerID int64) (int, error) {
	var used int
	res := r.db.WithContext(ctx).Raw("SELECT storage_used_gb FROM centers WHERE id = ?", centerID).Scan(&used)
	if res.Error != nil {
		return 0, fmt.Errorf("files: center used gb: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return 0, apierr.NotFound("Центр не найден")
	}
	return used, nil
}

// CenterStorageLimitGB возвращает лимит хранилища центра (ГБ) из тарифа (plans.limit_storage_gb).
func (r *Repository) CenterStorageLimitGB(ctx context.Context, centerID int64) (int, error) {
	var row struct {
		Limit int `gorm:"column:limit_storage_gb"`
	}
	res := r.db.WithContext(ctx).Raw(
		"SELECT p.limit_storage_gb FROM centers c JOIN plans p ON p.id = c.plan_id WHERE c.id = ?", centerID).Scan(&row)
	if res.Error != nil {
		return 0, fmt.Errorf("files: center limit: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return 0, apierr.NotFound("Центр не найден")
	}
	return row.Limit, nil
}

// UsedBytes возвращает суммарный объём загруженных файлов центра.
func (r *Repository) UsedBytes(ctx context.Context, centerID int64) (int64, error) {
	return usedBytes(ctx, r.db, centerID)
}

// UsedBytesTx — как UsedBytes, но в рамках транзакции: видит незакоммиченные изменения,
// поэтому пересчёт квоты после вставки или удаления файла в той же транзакции корректен.
func (r *Repository) UsedBytesTx(ctx context.Context, tx *gorm.DB, centerID int64) (int64, error) {
	return usedBytes(ctx, tx, centerID)
}

func usedBytes(ctx context.Context, db *gorm.DB, centerID int64) (int64, error) {
	var used int64
	err := db.WithContext(ctx).Table("files").
		Where("center_id = ? AND status = ?", centerID, StatusUploaded).
		Select("COALESCE(SUM(size_bytes),0)").Scan(&used).Error
	if err != nil {
		return 0, fmt.Errorf("files: used bytes: %w", err)
	}
	return used, nil
}

// SetStorageUsedGB обновляет денормализованное использование хранилища центра (A1).
func (r *Repository) SetStorageUsedGB(ctx context.Context, tx *gorm.DB, centerID int64, gb int) error {
	err := tx.WithContext(ctx).Table("centers").Where("id = ?", centerID).Update("storage_used_gb", gb).Error
	if err != nil {
		return fmt.Errorf("files: set storage used: %w", err)
	}
	return nil
}

// CreateFile вставляет запись файла.
func (r *Repository) CreateFile(ctx context.Context, f *File) error {
	if err := r.db.WithContext(ctx).Create(f).Error; err != nil {
		return fmt.Errorf("files: create: %w", err)
	}
	return nil
}

// FindFile возвращает файл центра или NOT_FOUND (чужой центр не раскрывается).
func (r *Repository) FindFile(ctx context.Context, tx *gorm.DB, centerID, id int64) (*File, error) {
	var f File
	err := tx.WithContext(ctx).First(&f, "id = ? AND center_id = ?", id, centerID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, apierr.NotFound("Файл не найден")
	}
	if err != nil {
		return nil, fmt.Errorf("files: find: %w", err)
	}
	return &f, nil
}

// DeleteFile удаляет строку файла центра (чужой центр не затрагивается).
// Файл, на который ссылается другая запись (картинка награды, сдача ДЗ, скриншот перевода,
// подтверждение выплаты), не удаляется: внешний ключ запрещает это (23503), ответ — CONFLICT.
// materialFilePath — jsonpath материала программы курса, ссылающегося на файл $fid (передаётся параметром:
// GORM принимает «@» в тексте запроса за именованный параметр).
const materialFilePath = `$.modules[*].lessons[*].materials[*] ? (@.fileId == $fid)`

func (r *Repository) DeleteFile(ctx context.Context, tx *gorm.DB, centerID, id int64) error {
	// Материал курса ссылается на файл из JSONB программы (BR-065): внешнего ключа нет, проверка явная.
	var inMaterial int64
	if err := tx.WithContext(ctx).Raw(`SELECT count(*) FROM courses WHERE owner_center_id = ?
		AND jsonb_path_exists(content, CAST(? AS jsonpath), jsonb_build_object('fid', CAST(? AS bigint)))`,
		centerID, materialFilePath, id).Scan(&inMaterial).Error; err != nil {
		return fmt.Errorf("files: material reference: %w", err)
	}
	if inMaterial > 0 {
		return apierr.Conflict("Файл используется и не может быть удалён")
	}
	res := tx.WithContext(ctx).Where("id = ? AND center_id = ?", id, centerID).Delete(&File{})
	if res.Error != nil {
		if foreignKeyViolation(res.Error) {
			return apierr.Conflict("Файл используется и не может быть удалён")
		}
		return fmt.Errorf("files: delete: %w", res.Error)
	}
	return nil
}

// foreignKeyViolation — нарушение внешнего ключа (код PostgreSQL 23503).
func foreignKeyViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23503"
}

// SaveFile сохраняет изменения файла.
func (r *Repository) SaveFile(ctx context.Context, tx *gorm.DB, f *File) error {
	if err := tx.WithContext(ctx).Save(f).Error; err != nil {
		return fmt.Errorf("files: save: %w", err)
	}
	return nil
}

// ListFiles возвращает файлы центра (новые сверху).
func (r *Repository) ListFiles(ctx context.Context, centerID int64) ([]File, error) {
	var out []File
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Order("id DESC").Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("files: list: %w", err)
	}
	return out, nil
}

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }
