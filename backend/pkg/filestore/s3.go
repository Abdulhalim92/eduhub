package filestore

import (
	"context"
	"fmt"
	"io"
	"net/url"
	"time"

	"github.com/minio/minio-go/v7"
	"github.com/minio/minio-go/v7/pkg/credentials"
)

// presignTTL — срок жизни предподписанной ссылки (ADR 0019).
const presignTTL = 15 * time.Minute

// defaultRegion — регион подписи. Задан явно, чтобы подпись ссылок не запрашивала регион бакета по сети.
const defaultRegion = "us-east-1"

// S3Config — настройки S3-совместимого хранилища. Endpoint — адрес, по которому к хранилищу ходит сервер
// (в docker — имя сервиса); PublicEndpoint — адрес, которым подписываются ссылки для браузера (пусто — Endpoint).
type S3Config struct {
	Endpoint       string
	PublicEndpoint string
	Bucket         string
	AccessKey      string
	SecretKey      string
	UseSSL         bool
	Region         string
}

// S3Storage — S3-совместимое объектное хранилище (ADR 0019) через minio-go: загрузка и скачивание по
// предподписанным ссылкам. Креды берутся из конфига окружения (security.md).
type S3Storage struct {
	client *minio.Client // операции сервера с объектами (внутренний адрес)
	signer *minio.Client // подпись ссылок для браузера (публичный адрес)
	bucket string
	region string
}

// NewS3Storage создаёт клиента S3-совместимого хранилища.
func NewS3Storage(cfg S3Config) (*S3Storage, error) {
	region := cfg.Region
	if region == "" {
		region = defaultRegion
	}
	opts := func() *minio.Options {
		return &minio.Options{Creds: credentials.NewStaticV4(cfg.AccessKey, cfg.SecretKey, ""), Secure: cfg.UseSSL, Region: region}
	}
	cl, err := minio.New(cfg.Endpoint, opts())
	if err != nil {
		return nil, fmt.Errorf("filestore: s3 init: %w", err)
	}
	signer := cl
	if cfg.PublicEndpoint != "" && cfg.PublicEndpoint != cfg.Endpoint {
		if signer, err = minio.New(cfg.PublicEndpoint, opts()); err != nil {
			return nil, fmt.Errorf("filestore: s3 public endpoint: %w", err)
		}
	}
	return &S3Storage{client: cl, signer: signer, bucket: cfg.Bucket, region: region}, nil
}

// EnsureBucket создаёт бакет, если его нет (запуск dev-стека и сидер).
func (s *S3Storage) EnsureBucket(ctx context.Context) error {
	ok, err := s.client.BucketExists(ctx, s.bucket)
	if err != nil {
		return fmt.Errorf("filestore: bucket exists: %w", err)
	}
	if ok {
		return nil
	}
	if err := s.client.MakeBucket(ctx, s.bucket, minio.MakeBucketOptions{Region: s.region}); err != nil {
		return fmt.Errorf("filestore: make bucket: %w", err)
	}
	return nil
}

// Put кладёт объект напрямую с сервера (демо-данные сидера; пользователи загружают по ссылке UploadURL).
func (s *S3Storage) Put(ctx context.Context, key string, r io.Reader, size int64, contentType string) error {
	if _, err := s.client.PutObject(ctx, s.bucket, key, r, size, minio.PutObjectOptions{ContentType: contentType}); err != nil {
		return fmt.Errorf("filestore: put object: %w", err)
	}
	return nil
}

// UploadURL возвращает предподписанную ссылку на загрузку объекта (PUT).
func (s *S3Storage) UploadURL(key string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	u, err := s.signer.PresignedPutObject(ctx, s.bucket, key, presignTTL)
	if err != nil {
		return "", fmt.Errorf("filestore: presign put: %w", err)
	}
	return u.String(), nil
}

// DownloadURL возвращает предподписанную ссылку на скачивание объекта (GET).
func (s *S3Storage) DownloadURL(key string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	u, err := s.signer.PresignedGetObject(ctx, s.bucket, key, presignTTL, url.Values{})
	if err != nil {
		return "", fmt.Errorf("filestore: presign get: %w", err)
	}
	return u.String(), nil
}

// Delete удаляет объект из хранилища.
func (s *S3Storage) Delete(key string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := s.client.RemoveObject(ctx, s.bucket, key, minio.RemoveObjectOptions{}); err != nil {
		return fmt.Errorf("filestore: remove object: %w", err)
	}
	return nil
}
