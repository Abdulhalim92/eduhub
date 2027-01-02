// Package files — файловое хранилище центра (ADR 0019, 2.12): предподписанная загрузка/скачивание,
// allow-list типов и размера, проверка принадлежности центру, учёт объёма в лимите тарифа (A1).
package files

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"log/slog"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"gorm.io/gorm"
)

const (
	maxFileBytes = 10 << 20 // 10 МБ на файл
	// maxMaterialBytes — файл материала курса, загруженный преподавателем (BR-065).
	maxMaterialBytes = 20 << 20
	gib              = 1 << 30
)

// allowedTypes — разрешённые MIME-типы загрузки сотрудником центра (allow-list).
var allowedTypes = map[string]bool{"image/png": true, "image/jpeg": true, "application/pdf": true}

// studentTypes — разрешённые MIME-типы файлов сдачи ДЗ учеником (BR-047): изображения, PDF, документы Office.
var studentTypes = map[string]bool{
	"image/png": true, "image/jpeg": true, "application/pdf": true,
	"application/msword": true,
	"application/vnd.openxmlformats-officedocument.wordprocessingml.document":   true,
	"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":         true,
	"application/vnd.openxmlformats-officedocument.presentationml.presentation": true,
}

// KindHomework — вид файла, загруженного учеником для сдачи ДЗ.
const KindHomework = "homework"

// KindMaterial — файл материала курса, загруженный преподавателем (BR-065).
const KindMaterial = "material"

// materialTypes — разрешённые MIME-типы файла материала: документы, изображения, аудио и видео.
var materialTypes = map[string]bool{
	"image/png": true, "image/jpeg": true, "application/pdf": true,
	"application/msword": true,
	"application/vnd.openxmlformats-officedocument.wordprocessingml.document":   true,
	"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet":         true,
	"application/vnd.openxmlformats-officedocument.presentationml.presentation": true,
	"audio/mpeg": true, "audio/mp4": true, "audio/x-m4a": true, "video/mp4": true,
}

// owner — кто загрузил файл: ученик, сотрудник (преподаватель) или центр (оба nil).
type owner struct {
	studentID *int64
	staffID   *int64
}

// Service реализует операции файлового хранилища.
type Service struct {
	repo  *Repository
	store filestore.Storage
	audit *audit.Recorder
}

// NewService создаёт сервис файлов.
func NewService(repo *Repository, store filestore.Storage, rec *audit.Recorder) *Service {
	return &Service{repo: repo, store: store, audit: rec}
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// RequestUpload проверяет тип, размер и квоту и выдаёт предподписанную ссылку на загрузку.
func (s *Service) RequestUpload(ctx context.Context, actor audit.Actor, centerID int64, req UploadRequest) (UploadDTO, error) {
	if !allowedTypes[req.ContentType] {
		return UploadDTO{}, apierr.Field("Недопустимый тип файла", "contentType", "png, jpeg или pdf")
	}
	return s.requestUpload(ctx, actor, centerID, owner{}, req, maxFileBytes)
}

// RequestStudentUpload — загрузка файла учеником для сдачи ДЗ (BR-047): файл попадает в хранилище
// центра и учитывается в квоте тарифа; владелец файла — ученик, приложить его может только он.
func (s *Service) RequestStudentUpload(ctx context.Context, actor audit.Actor, centerID, studentID int64, req UploadRequest) (UploadDTO, error) {
	if !studentTypes[req.ContentType] {
		return UploadDTO{}, apierr.Field("Недопустимый тип файла", "contentType", "Изображение, PDF или документ Office")
	}
	req.Kind = KindHomework
	return s.requestUpload(ctx, actor, centerID, owner{studentID: &studentID}, req, maxFileBytes)
}

// ConfirmStudentUpload подтверждает загрузку своего файла учеником; чужой файл — NOT_FOUND.
func (s *Service) ConfirmStudentUpload(ctx context.Context, actor audit.Actor, centerID, studentID, fileID int64) (FileDTO, error) {
	f, err := s.repo.FindFile(ctx, s.repo.DB(), centerID, fileID)
	if err != nil {
		return FileDTO{}, err
	}
	if f.StudentID == nil || *f.StudentID != studentID {
		return FileDTO{}, apierr.NotFound("Файл не найден")
	}
	return s.ConfirmUpload(ctx, actor, centerID, fileID)
}

// RequestTeacherUpload — загрузка преподавателем файла материала курса (BR-065): до 20 МБ, в квоте центра;
// приложить файл к материалу может только загрузивший его преподаватель.
func (s *Service) RequestTeacherUpload(ctx context.Context, actor audit.Actor, centerID, staffID int64, req UploadRequest) (UploadDTO, error) {
	if !materialTypes[req.ContentType] {
		return UploadDTO{}, apierr.Field("Недопустимый тип файла", "contentType", "PDF, документ Office, изображение, MP3, M4A или MP4")
	}
	req.Kind = KindMaterial
	return s.requestUpload(ctx, actor, centerID, owner{staffID: &staffID}, req, maxMaterialBytes)
}

// ConfirmTeacherUpload подтверждает загрузку своего файла преподавателем; чужой файл — NOT_FOUND.
func (s *Service) ConfirmTeacherUpload(ctx context.Context, actor audit.Actor, centerID, staffID, fileID int64) (FileDTO, error) {
	f, err := s.repo.FindFile(ctx, s.repo.DB(), centerID, fileID)
	if err != nil {
		return FileDTO{}, err
	}
	if f.StaffID == nil || *f.StaffID != staffID {
		return FileDTO{}, apierr.NotFound("Файл не найден")
	}
	return s.ConfirmUpload(ctx, actor, centerID, fileID)
}

// requestUpload проверяет размер и квоту центра и выдаёт предподписанную ссылку; own — владелец файла.
func (s *Service) requestUpload(ctx context.Context, actor audit.Actor, centerID int64, own owner, req UploadRequest, maxBytes int64) (UploadDTO, error) {
	if req.SizeBytes <= 0 || req.SizeBytes > maxBytes {
		return UploadDTO{}, apierr.Field(fmt.Sprintf("Размер файла — до %d МБ", maxBytes>>20), "sizeBytes", fmt.Sprintf("1..%d", maxBytes))
	}
	limitGB, err := s.repo.CenterStorageLimitGB(ctx, centerID)
	if err != nil {
		return UploadDTO{}, err
	}
	// После перехода на тариф с меньшим лимитом (BR-044) новые загрузки закрыты, пока учтённый объём
	// больше лимита; просмотр и скачивание не затрагиваются.
	usedGB, err := s.repo.CenterStorageUsedGB(ctx, centerID)
	if err != nil {
		return UploadDTO{}, err
	}
	if usedGB > limitGB {
		return UploadDTO{}, apierr.New(apierr.CodeLimitExceeded, "Превышен лимит хранилища тарифа: освободите место или смените тариф")
	}
	used, err := s.repo.UsedBytes(ctx, centerID)
	if err != nil {
		return UploadDTO{}, err
	}
	if used+req.SizeBytes > int64(limitGB)*gib {
		return UploadDTO{}, apierr.New(apierr.CodeLimitExceeded, "Превышен лимит хранилища тарифа")
	}
	key, err := storageKey()
	if err != nil {
		return UploadDTO{}, err
	}
	f := &File{
		CenterID: centerID, Kind: req.Kind, ContentType: req.ContentType, SizeBytes: req.SizeBytes,
		StorageKey: key, Status: StatusPending, CreatedAt: time.Now().UTC(), StudentID: own.studentID, StaffID: own.staffID, Name: sanitizeName(req.Name),
	}
	if err := s.repo.CreateFile(ctx, f); err != nil {
		return UploadDTO{}, err
	}
	url, err := s.store.UploadURL(key)
	if err != nil {
		return UploadDTO{}, apierr.New(apierr.CodeInternal, "Не удалось выдать ссылку на загрузку")
	}
	if err := s.audit.Log(ctx, s.repo.DB(), audit.Event{
		Actor: actor, Action: "file.requested", EntityType: "center", EntityID: itoa(centerID),
		After: map[string]any{"file": f.ID, "kind": req.Kind, "size": req.SizeBytes}, Reason: "Запрошена загрузка файла",
	}); err != nil {
		return UploadDTO{}, err
	}
	return UploadDTO{FileID: f.ID, UploadURL: url}, nil
}

// ConfirmUpload помечает файл загруженным и пересчитывает использование хранилища центра (A1).
func (s *Service) ConfirmUpload(ctx context.Context, actor audit.Actor, centerID, fileID int64) (FileDTO, error) {
	var out FileDTO
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		f, err := s.repo.FindFile(ctx, tx, centerID, fileID)
		if err != nil {
			return err
		}
		if f.Status != StatusUploaded {
			f.Status = StatusUploaded
			if err := s.repo.SaveFile(ctx, tx, f); err != nil {
				return err
			}
			used, err := s.repo.UsedBytesTx(ctx, tx, centerID)
			if err != nil {
				return err
			}
			if err := s.repo.SetStorageUsedGB(ctx, tx, centerID, int(used/gib)); err != nil {
				return err
			}
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "file.uploaded", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"file": f.ID, "size": f.SizeBytes}, Reason: "Файл загружен",
			}); err != nil {
				return err
			}
		}
		out = fileToDTO(f)
		return nil
	})
	return out, err
}

// Delete удаляет файл центра, освобождает квоту хранилища и пишет аудит (ADR 0019).
// Строка метаданных — источник истины учёта квоты, поэтому пересчёт и аудит идут в одной
// транзакции; объект в хранилище удаляется после коммита по принципу best-effort (ошибка
// хранилища логируется, но не откатывает освобождение квоты).
func (s *Service) Delete(ctx context.Context, actor audit.Actor, centerID, fileID int64) error {
	var key string
	var size int64
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		f, err := s.repo.FindFile(ctx, tx, centerID, fileID)
		if err != nil {
			return err
		}
		key, size = f.StorageKey, f.SizeBytes
		if err := s.repo.DeleteFile(ctx, tx, centerID, fileID); err != nil {
			return err
		}
		used, err := s.repo.UsedBytesTx(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := s.repo.SetStorageUsedGB(ctx, tx, centerID, int(used/gib)); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "file.deleted", EntityType: "center", EntityID: itoa(centerID),
			Before: map[string]any{"file": fileID, "size": size}, Reason: "Файл удалён",
		})
	})
	if err != nil {
		return err
	}
	if derr := s.store.Delete(key); derr != nil {
		slog.Error("files: удаление объекта хранилища не удалось",
			"center", centerID, "file", fileID, "error", derr)
	}
	return nil
}

// DownloadURL выдаёт предподписанную ссылку на скачивание файла центра.
func (s *Service) DownloadURL(ctx context.Context, centerID, fileID int64) (string, error) {
	f, err := s.repo.FindFile(ctx, s.repo.DB(), centerID, fileID)
	if err != nil {
		return "", err
	}
	url, err := s.store.DownloadURL(f.StorageKey)
	if err != nil {
		return "", apierr.New(apierr.CodeInternal, "Не удалось выдать ссылку на скачивание")
	}
	return url, nil
}

// List возвращает файлы центра с использованием и лимитом хранилища.
func (s *Service) List(ctx context.Context, centerID int64) (ListDTO, error) {
	limitGB, err := s.repo.CenterStorageLimitGB(ctx, centerID)
	if err != nil {
		return ListDTO{}, err
	}
	used, err := s.repo.UsedBytes(ctx, centerID)
	if err != nil {
		return ListDTO{}, err
	}
	fs, err := s.repo.ListFiles(ctx, centerID)
	if err != nil {
		return ListDTO{}, err
	}
	items := make([]FileDTO, 0, len(fs))
	for i := range fs {
		items = append(items, fileToDTO(&fs[i]))
	}
	return ListDTO{Items: items, UsedBytes: used, LimitGB: limitGB}, nil
}

func storageKey() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("files: key: %w", err)
	}
	return hex.EncodeToString(b), nil
}
