package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"gorm.io/gorm"
)

func newFiles(db *gorm.DB) *files.Service {
	return files.NewService(files.NewRepository(db), filestore.StubStorage{}, audit.New())
}

func storageUsedGB(t *testing.T, db *gorm.DB, center int64) int {
	t.Helper()
	var gb int
	if err := db.Raw("SELECT storage_used_gb FROM centers WHERE id = ?", center).Scan(&gb).Error; err != nil {
		t.Fatal(err)
	}
	return gb
}

func seedUploadedFile(t *testing.T, db *gorm.DB, center int64, key string, size int64) int64 {
	t.Helper()
	f := &files.File{
		CenterID: center, Kind: "seed", ContentType: "image/png", SizeBytes: size,
		StorageKey: key, Status: files.StatusUploaded, CreatedAt: time.Now().UTC(),
	}
	if err := db.Create(f).Error; err != nil {
		t.Fatal(err)
	}
	return f.ID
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

	if _, err := svc.RequestUpload(ctx, actor(), center, files.UploadRequest{Kind: "receipt", ContentType: "image/png", SizeBytes: 1 << 20}); asAPIError(t, err).Code != apierr.CodeLimitExceeded {
		t.Fatal("превышение квоты должно давать CONFLICT")
	}
}

// TestADR0019_DeleteFreesQuota — удаление файла освобождает квоту: строка исчезает,
// использование пересчитывается, storage_used_gb уменьшается; повторное удаление и удаление
// из чужого центра дают NOT_FOUND.
func TestADR0019_DeleteFreesQuota(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	other := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()

	idA := seedUploadedFile(t, db, center, "key-a", 2<<30) // 2 ГБ
	seedUploadedFile(t, db, center, "key-b", 1<<30)        // 1 ГБ
	if err := db.Exec("UPDATE centers SET storage_used_gb = 3 WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}

	if err := svc.Delete(ctx, actor(), center, idA); err != nil {
		t.Fatalf("удаление файла: %v", err)
	}
	list, err := svc.List(ctx, center)
	if err != nil || len(list.Items) != 1 || list.UsedBytes != 1<<30 {
		t.Fatalf("после удаления: %+v / %v", list, err)
	}
	if gb := storageUsedGB(t, db, center); gb != 1 {
		t.Fatalf("storage_used_gb должен пересчитаться в 1, получено %d", gb)
	}
	// Повторное удаление уже удалённого файла — NOT_FOUND.
	if err := svc.Delete(ctx, actor(), center, idA); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("повторное удаление должно давать NOT_FOUND")
	}
	// Удаление файла центра из чужого центра — NOT_FOUND, строка остаётся.
	idB := seedUploadedFile(t, db, center, "key-c", 1<<20)
	if err := svc.Delete(ctx, actor(), other, idB); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("удаление чужого файла должно давать NOT_FOUND")
	}
	if _, err := svc.DownloadURL(ctx, center, idB); err != nil {
		t.Fatalf("файл не должен быть удалён из чужого центра: %v", err)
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

// TestADR0019_DeleteFileInUseConflict — файл, на который ссылается другая запись (картинка награды),
// не удаляется: CONFLICT (409) вместо ошибки сервера, строка файла, квота и аудит не меняются.
func TestADR0019_DeleteFileInUseConflict(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	svc := newFiles(db)
	ctx := context.Background()

	id := seedUploadedFile(t, db, center, "key-reward", 1<<30)
	if err := db.Exec("UPDATE centers SET storage_used_gb = 1 WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Exec(`INSERT INTO rewards (center_id, name, category, price, status, image_file_id)
		VALUES (?, 'Значок', 'badge', 10, 'active', ?)`, center, id).Error; err != nil {
		t.Fatal(err)
	}
	var auditBefore int64
	if err := db.Raw("SELECT count(*) FROM audit_log").Scan(&auditBefore).Error; err != nil {
		t.Fatal(err)
	}

	if err := svc.Delete(ctx, actor(), center, id); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("удаление используемого файла должно давать CONFLICT, получено %v", err)
	}
	if _, err := svc.DownloadURL(ctx, center, id); err != nil {
		t.Fatalf("используемый файл не должен удаляться: %v", err)
	}
	if gb := storageUsedGB(t, db, center); gb != 1 {
		t.Fatalf("квота не должна меняться, storage_used_gb = %d", gb)
	}
	var auditAfter int64
	if err := db.Raw("SELECT count(*) FROM audit_log").Scan(&auditAfter).Error; err != nil {
		t.Fatal(err)
	}
	if auditAfter != auditBefore {
		t.Fatalf("при отказе аудит не пишется: было %d, стало %d", auditBefore, auditAfter)
	}
}
