package filestore_test

import (
	"net/url"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/pkg/filestore"
)

func testConfig() filestore.S3Config {
	return filestore.S3Config{
		// внутренний адрес недоступен: подпись ссылок не должна обращаться к сети
		Endpoint:       "127.0.0.1:1",
		PublicEndpoint: "localhost:9000",
		Bucket:         "eduhub",
		AccessKey:      "access",
		SecretKey:      "secret",
	}
}

// TestS3StorageImplementsStorage — S3-клиент конструируется и реализует контракт Storage.
func TestS3StorageImplementsStorage(t *testing.T) {
	var _ filestore.Storage = filestore.StubStorage{}
	s, err := filestore.NewS3Storage(testConfig())
	if err != nil {
		t.Fatalf("конструктор S3: %v", err)
	}
	var _ filestore.Storage = s
}

// TestS3StoragePresignUsesPublicEndpoint — ссылки на загрузку и скачивание подписаны публичным адресом
// (его открывает браузер), а не внутренним адресом контейнера; подпись не требует сети.
func TestS3StoragePresignUsesPublicEndpoint(t *testing.T) {
	s, err := filestore.NewS3Storage(testConfig())
	if err != nil {
		t.Fatalf("конструктор S3: %v", err)
	}
	for name, sign := range map[string]func(string) (string, error){"upload": s.UploadURL, "download": s.DownloadURL} {
		raw, err := sign("covers/a.jpg")
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		u, err := url.Parse(raw)
		if err != nil {
			t.Fatalf("%s: разбор ссылки: %v", name, err)
		}
		if u.Host != "localhost:9000" {
			t.Errorf("%s: хост %q, ожидался публичный localhost:9000", name, u.Host)
		}
		if !strings.HasPrefix(u.Path, "/eduhub/covers/a.jpg") {
			t.Errorf("%s: путь %q", name, u.Path)
		}
		if u.Query().Get("X-Amz-Signature") == "" {
			t.Errorf("%s: нет подписи", name)
		}
	}
}

// TestS3StoragePublicEndpointDefaultsToEndpoint — без публичного адреса ссылки подписываются основным.
func TestS3StoragePublicEndpointDefaultsToEndpoint(t *testing.T) {
	cfg := testConfig()
	cfg.Endpoint, cfg.PublicEndpoint = "localhost:9100", ""
	s, err := filestore.NewS3Storage(cfg)
	if err != nil {
		t.Fatalf("конструктор S3: %v", err)
	}
	raw, err := s.DownloadURL("k")
	if err != nil {
		t.Fatalf("download: %v", err)
	}
	if u, _ := url.Parse(raw); u.Host != "localhost:9100" {
		t.Errorf("хост %q, ожидался localhost:9100", u.Host)
	}
}
