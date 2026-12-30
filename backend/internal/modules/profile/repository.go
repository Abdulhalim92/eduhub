package profile

import (
	"context"
	"errors"
	"fmt"

	"gorm.io/gorm"
)

// Repository — доступ к данным профиля.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий профиля.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// UploadedFileKey — ключ хранилища загруженного личного файла; found=false — нет.
func (r *Repository) UploadedFileKey(ctx context.Context, fileID int64) (string, bool, error) {
	var key string
	res := r.db.WithContext(ctx).Table("account_files").Select("storage_key").Where("id = ? AND status = 'uploaded'", fileID).Limit(1).Scan(&key)
	if res.Error != nil {
		return "", false, fmt.Errorf("profile: file: %w", res.Error)
	}
	return key, res.RowsAffected > 0, nil
}

// Account — поля профиля аккаунта; found=false — нет.
func (r *Repository) Account(ctx context.Context, accountID int64) (accountRow, bool, error) {
	var row accountRow
	res := r.db.WithContext(ctx).Table("accounts").Select("phone, display_name, locale, avatar_file_id").Where("id = ?", accountID).Limit(1).Scan(&row)
	if res.Error != nil {
		return row, false, fmt.Errorf("profile: account: %w", res.Error)
	}
	return row, res.RowsAffected > 0, nil
}

// StudentPhoto — фото ученика центра (nil — нет).
func (r *Repository) StudentPhoto(ctx context.Context, centerID, studentID int64) (*int64, error) {
	var photo *int64
	if err := r.db.WithContext(ctx).Table("students").Select("photo_file_id").Where("id = ? AND center_id = ?", studentID, centerID).Scan(&photo).Error; err != nil {
		return nil, fmt.Errorf("profile: student photo: %w", err)
	}
	return photo, nil
}

// UpdateAccount меняет поля аккаунта (имя колонки → значение) и время изменения.
func (r *Repository) UpdateAccount(ctx context.Context, accountID int64, upd map[string]any) error {
	upd["updated_at"] = gorm.Expr("now()")
	if err := r.db.WithContext(ctx).Table("accounts").Where("id = ?", accountID).Updates(upd).Error; err != nil {
		return fmt.Errorf("profile: update: %w", err)
	}
	return nil
}

// InsertFile сохраняет заявку на личный файл; возвращает id.
func (r *Repository) InsertFile(ctx context.Context, f newFile) (int64, error) {
	var id int64
	if err := r.db.WithContext(ctx).Raw(`INSERT INTO account_files (account_id, kind, student_id, content_type, size_bytes, storage_key)
		VALUES (?, ?, ?, ?, ?, ?) RETURNING id`, f.AccountID, f.Kind, f.StudentID, f.ContentType, f.SizeBytes, f.StorageKey).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("profile: file: %w", err)
	}
	return id, nil
}

// MarkUploaded помечает свой файл нужного вида загруженным; false — файла нет.
func (r *Repository) MarkUploaded(ctx context.Context, tx *gorm.DB, accountID, fileID int64, kind string, studentID *int64) (bool, error) {
	q := tx.WithContext(ctx).Table("account_files").Where("id = ? AND account_id = ? AND kind = ?", fileID, accountID, kind)
	if studentID != nil {
		q = q.Where("student_id = ?", *studentID)
	}
	res := q.Update("status", "uploaded")
	if res.Error != nil {
		return false, fmt.Errorf("profile: confirm: %w", res.Error)
	}
	return res.RowsAffected > 0, nil
}

// SetAvatar ставит или снимает (nil) аватар аккаунта.
func (r *Repository) SetAvatar(ctx context.Context, tx *gorm.DB, accountID int64, fileID *int64) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE accounts SET avatar_file_id = ?, updated_at = now() WHERE id = ?`, fileID, accountID).Error; err != nil {
		return fmt.Errorf("profile: set avatar: %w", err)
	}
	return nil
}

// IsGuardian — активная опека аккаунта над ребёнком (в том числе теневым).
func (r *Repository) IsGuardian(ctx context.Context, tx *gorm.DB, accountID, studentID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("student_guardians g").Joins("JOIN students s ON s.id = g.student_id AND s.center_id = g.tenant_id").
		Where("g.account_id = ? AND g.student_id = ? AND g.status = 'active'", accountID, studentID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("profile: guardian: %w", err)
	}
	return n > 0, nil
}

// Child — поля профиля ребёнка; nil — нет.
func (r *Repository) Child(ctx context.Context, studentID int64) (*childRow, error) {
	var row childRow
	err := r.db.WithContext(ctx).Table("students").Select("name, profile_name, photo_file_id").Where("id = ?", studentID).Take(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("profile: child: %w", err)
	}
	return &row, nil
}

// SetChildName меняет имя ребёнка в профиле семьи.
func (r *Repository) SetChildName(ctx context.Context, studentID int64, name string) error {
	if err := r.db.WithContext(ctx).Exec(`UPDATE students SET profile_name = ? WHERE id = ?`, name, studentID).Error; err != nil {
		return fmt.Errorf("profile: child name: %w", err)
	}
	return nil
}

// SetChildPhoto ставит фото ребёнка.
func (r *Repository) SetChildPhoto(ctx context.Context, tx *gorm.DB, studentID, fileID int64) error {
	if err := tx.WithContext(ctx).Exec(`UPDATE students SET photo_file_id = ? WHERE id = ?`, fileID, studentID).Error; err != nil {
		return fmt.Errorf("profile: set child photo: %w", err)
	}
	return nil
}
