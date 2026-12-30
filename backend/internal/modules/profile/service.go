package profile

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"gorm.io/gorm"
)

// Service — профиль пользователя.
type Service struct {
	repo  *Repository
	store filestore.Storage
}

// NewService создаёт сервис профиля.
func NewService(repo *Repository, store filestore.Storage) *Service {
	return &Service{repo: repo, store: store}
}

func validName(p *string) (string, error) {
	n := strings.TrimSpace(*p)
	if n == "" || utf8.RuneCountInString(n) > maxNameRunes {
		return "", apierr.Field("Имя — от 1 до 100 знаков", "displayName", "От 1 до 100 знаков")
	}
	return n, nil
}

// fileURL — ссылка на скачивание загруженного личного файла; nil — нет файла.
func (s *Service) fileURL(ctx context.Context, fileID *int64) (*string, error) {
	if fileID == nil {
		return nil, nil
	}
	key, found, err := s.repo.UploadedFileKey(ctx, *fileID)
	if err != nil || !found {
		return nil, err
	}
	u, err := s.store.DownloadURL(key)
	if err != nil {
		return nil, apierr.New(apierr.CodeInternal, "Фото временно недоступно")
	}
	return &u, nil
}

// Get — свой профиль. studentID и tenantID — у ученика со своим входом (тогда в ответе фото ученика, которое
// загрузил родитель), иначе nil.
func (s *Service) Get(ctx context.Context, accountID int64, studentID, tenantID *int64) (ProfileDTO, error) {
	row, found, err := s.repo.Account(ctx, accountID)
	if err != nil {
		return ProfileDTO{}, err
	}
	if !found {
		return ProfileDTO{}, apierr.NotFound("Аккаунт не найден")
	}
	out := ProfileDTO{AccountID: accountID, Phone: row.Phone, DisplayName: row.DisplayName, Language: row.Locale}
	if out.AvatarURL, err = s.fileURL(ctx, row.AvatarFileID); err != nil {
		return ProfileDTO{}, err
	}
	if studentID != nil && tenantID != nil {
		photo, err := s.repo.StudentPhoto(ctx, *tenantID, *studentID)
		if err != nil {
			return ProfileDTO{}, err
		}
		if out.StudentPhotoURL, err = s.fileURL(ctx, photo); err != nil {
			return ProfileDTO{}, err
		}
	}
	return out, nil
}

// Update меняет имя и язык интерфейса и уведомлений (SYS-I18-020).
func (s *Service) Update(ctx context.Context, accountID int64, req UpdateProfileRequest) (ProfileDTO, error) {
	upd := map[string]any{}
	if req.DisplayName != nil {
		n, err := validName(req.DisplayName)
		if err != nil {
			return ProfileDTO{}, err
		}
		upd["display_name"] = n
	}
	if req.Language != nil {
		if !languages[*req.Language] {
			return ProfileDTO{}, apierr.Field("Язык: русский или таджикский", "language", "ru или tg")
		}
		upd["locale"] = *req.Language
	}
	if len(upd) > 0 {
		if err := s.repo.UpdateAccount(ctx, accountID, upd); err != nil {
			return ProfileDTO{}, err
		}
	}
	return s.Get(ctx, accountID, nil, nil)
}

func storageKey() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("profile: storage key: %w", err)
	}
	return "personal/" + hex.EncodeToString(b), nil
}

// requestUpload проверяет тип и размер и выдаёт ссылку на загрузку личного файла (крит. 5: не изображение или
// больше 5 МБ — ошибка под полем).
func (s *Service) requestUpload(ctx context.Context, accountID int64, kind string, studentID *int64, req UploadRequest) (UploadDTO, error) {
	if !allowedPhotoTypes[req.ContentType] {
		return UploadDTO{}, apierr.Field("Фото — JPEG, PNG или WebP", "contentType", "image/jpeg, image/png или image/webp")
	}
	if req.SizeBytes <= 0 || req.SizeBytes > maxPhotoBytes {
		return UploadDTO{}, apierr.Field("Фото — до 5 МБ", "sizeBytes", "1..5242880")
	}
	key, err := storageKey()
	if err != nil {
		return UploadDTO{}, err
	}
	id, err := s.repo.InsertFile(ctx, newFile{AccountID: accountID, Kind: kind, StudentID: studentID, ContentType: req.ContentType,
		SizeBytes: req.SizeBytes, StorageKey: key})
	if err != nil {
		return UploadDTO{}, err
	}
	u, err := s.store.UploadURL(key)
	if err != nil {
		return UploadDTO{}, apierr.New(apierr.CodeInternal, "Не удалось выдать ссылку на загрузку")
	}
	return UploadDTO{FileID: id, UploadURL: u}, nil
}

// confirmUpload помечает свой файл нужного вида загруженным; чужой — 404.
func (s *Service) confirmUpload(ctx context.Context, tx *gorm.DB, accountID, fileID int64, kind string, studentID *int64) error {
	ok, err := s.repo.MarkUploaded(ctx, tx, accountID, fileID, kind, studentID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.NotFound("Файл не найден")
	}
	return nil
}

// RequestAvatar — ссылка на загрузку аватара.
func (s *Service) RequestAvatar(ctx context.Context, accountID int64, req UploadRequest) (UploadDTO, error) {
	return s.requestUpload(ctx, accountID, kindAvatar, nil, req)
}

// ConfirmAvatar делает загруженный файл аватаром.
func (s *Service) ConfirmAvatar(ctx context.Context, accountID, fileID int64) (ProfileDTO, error) {
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.confirmUpload(ctx, tx, accountID, fileID, kindAvatar, nil); err != nil {
			return err
		}
		return s.repo.SetAvatar(ctx, tx, accountID, &fileID)
	})
	if err != nil {
		return ProfileDTO{}, err
	}
	return s.Get(ctx, accountID, nil, nil)
}

// DeleteAvatar убирает аватар.
func (s *Service) DeleteAvatar(ctx context.Context, accountID int64) (ProfileDTO, error) {
	if err := s.repo.SetAvatar(ctx, s.repo.DB(), accountID, nil); err != nil {
		return ProfileDTO{}, err
	}
	return s.Get(ctx, accountID, nil, nil)
}

// guardianChild — ребёнок родителя по активной опеке (в том числе теневой); иначе 404.
func (s *Service) guardianChild(ctx context.Context, tx *gorm.DB, accountID, studentID int64) error {
	ok, err := s.repo.IsGuardian(ctx, tx, accountID, studentID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.NotFound("Ребёнок не найден")
	}
	return nil
}

// GetChild — профиль ребёнка для родителя.
func (s *Service) GetChild(ctx context.Context, accountID, studentID int64) (ChildProfileDTO, error) {
	if err := s.guardianChild(ctx, s.repo.DB(), accountID, studentID); err != nil {
		return ChildProfileDTO{}, err
	}
	row, err := s.repo.Child(ctx, studentID)
	if err != nil {
		return ChildProfileDTO{}, err
	}
	if row == nil {
		return ChildProfileDTO{}, apierr.NotFound("Ребёнок не найден")
	}
	photo, err := s.fileURL(ctx, row.PhotoFileID)
	if err != nil {
		return ChildProfileDTO{}, err
	}
	return ChildProfileDTO{StudentID: studentID, Name: row.Name, DisplayName: row.ProfileName, PhotoURL: photo}, nil
}

// UpdateChild меняет имя ребёнка в профиле семьи; ФИО в центре не меняется (Q-052).
func (s *Service) UpdateChild(ctx context.Context, accountID, studentID int64, req UpdateChildRequest) (ChildProfileDTO, error) {
	if err := s.guardianChild(ctx, s.repo.DB(), accountID, studentID); err != nil {
		return ChildProfileDTO{}, err
	}
	if req.DisplayName != nil {
		n, err := validName(req.DisplayName)
		if err != nil {
			return ChildProfileDTO{}, err
		}
		if err := s.repo.SetChildName(ctx, studentID, n); err != nil {
			return ChildProfileDTO{}, err
		}
	}
	return s.GetChild(ctx, accountID, studentID)
}

// RequestChildPhoto — ссылка на загрузку фото ребёнка.
func (s *Service) RequestChildPhoto(ctx context.Context, accountID, studentID int64, req UploadRequest) (UploadDTO, error) {
	if err := s.guardianChild(ctx, s.repo.DB(), accountID, studentID); err != nil {
		return UploadDTO{}, err
	}
	return s.requestUpload(ctx, accountID, kindChild, &studentID, req)
}

// ConfirmChildPhoto делает загруженный файл фото ребёнка.
func (s *Service) ConfirmChildPhoto(ctx context.Context, accountID, studentID, fileID int64) (ChildProfileDTO, error) {
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.guardianChild(ctx, tx, accountID, studentID); err != nil {
			return err
		}
		if err := s.confirmUpload(ctx, tx, accountID, fileID, kindChild, &studentID); err != nil {
			return err
		}
		return s.repo.SetChildPhoto(ctx, tx, studentID, fileID)
	})
	if err != nil {
		return ChildProfileDTO{}, err
	}
	return s.GetChild(ctx, accountID, studentID)
}
