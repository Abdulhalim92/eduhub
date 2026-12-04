package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"gorm.io/gorm"
)

func newFiles(db *gorm.DB) *files.Service {
	return files.NewService(files.NewRepository(db), filestore.StubStorage{}, audit.New())
}

func setStorageLimit(t *testing.T, db *gorm.DB, center int64, gb int) {
	t.Helper()
	if err := db.Exec("UPDATE plans SET limit_storage_gb = ? WHERE id = (SELECT plan_id FROM centers WHERE id = ?)", gb, center).Error; err != nil {
		t.Fatal(err)
	}
}

// TestADR0019_UploadFlow — запрос+подтверждение загрузки: статус uploaded, presigned URL, учёт объёма.
func TestADR0019_UploadFlow(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()
	setStorageLimit(t, db, center, 2)

	up, err := svc.RequestUpload(ctx, actor(), center, files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 1 << 20})
	if err != nil || up.FileID == 0 || up.UploadURL == "" {
		t.Fatalf("запрос загрузки: %+v / %v", up, err)
	}
	f, err := svc.ConfirmUpload(ctx, actor(), center, up.FileID)
	if err != nil || f.Status != files.StatusUploaded {
		t.Fatalf("подтверждение: %+v / %v", f, err)
	}
	list, err := svc.List(ctx, center)
	if err != nil || list.UsedBytes != 1<<20 || len(list.Items) != 1 {
		t.Fatalf("учёт объёма: %+v / %v", list, err)
	}
}

// TestADR0019_TypeAndSize — запрещённый тип и превышение размера файла отклоняются.
func TestADR0019_TypeAndSize(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()
	setStorageLimit(t, db, center, 2)

	if _, err := svc.RequestUpload(ctx, actor(), center, files.UploadRequest{Kind: "receipt", ContentType: "text/plain", SizeBytes: 1024}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("запрещённый тип должен отклоняться")
	}
	if _, err := svc.RequestUpload(ctx, actor(), center, files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 11 << 20}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("файл больше лимита размера должен отклоняться")
	}
}

// TestADR0019_QuotaExceeded — превышение лимита хранилища тарифа отклоняется.
func TestADR0019_QuotaExceeded(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()
	setStorageLimit(t, db, center, 1) // 1 ГБ
	// Предзаполняем использование файлом ~1 ГБ, чтобы следующий запрос превысил квоту.
	if err := db.Exec(`INSERT INTO files (center_id, kind, content_type, size_bytes, storage_key, status, created_at)
		VALUES (?, 'seed', 'image/png', ?, 'seed-key-1', 'uploaded', now())`, center, int64(1)<<30).Error; err != nil {
		t.Fatal(err)
	}

	if _, err := svc.RequestUpload(ctx, actor(), center, files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 1 << 20}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("превышение квоты должно давать CONFLICT")
	}
}

// TestADR0019_CrossCenterIsolation — файл другого центра недоступен (NOT_FOUND).
func TestADR0019_CrossCenterIsolation(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	centerA := makeCenter(t, db, "pro", 0, 0, 0)
	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()
	setStorageLimit(t, db, centerA, 2)

	up, err := svc.RequestUpload(ctx, actor(), centerA, files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 1 << 20})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.DownloadURL(ctx, centerA, up.FileID); err != nil {
		t.Fatalf("скачивание своего файла: %v", err)
	}
	if _, err := svc.DownloadURL(ctx, centerB, up.FileID); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("файл другого центра должен быть недоступен (NOT_FOUND)")
	}
}
