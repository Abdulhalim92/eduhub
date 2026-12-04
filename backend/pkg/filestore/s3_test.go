package filestore_test

import (
	"testing"

	"github.com/line/eduhub-backend/pkg/filestore"
)

// TestS3StorageImplementsStorage — S3-клиент конструируется и реализует контракт Storage.
// Живой presign требует реального S3-эндпоинта (регион/сеть), поэтому здесь не вызывается.
func TestS3StorageImplementsStorage(t *testing.T) {
	var _ filestore.Storage = filestore.StubStorage{}
	s, err := filestore.NewS3Storage("localhost:9000", "eduhub", "access", "secret", false)
	if err != nil {
		t.Fatalf("конструктор S3: %v", err)
	}
	var _ filestore.Storage = s
}
