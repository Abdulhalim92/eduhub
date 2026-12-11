package filestore

import (
	"context"
	"fmt"
	"net/url"
	"time"

	"github.com/minio/minio-go/v7"
	"github.com/minio/minio-go/v7/pkg/credentials"
)

// presignTTL — срок жизни предподписанной ссылки (ADR 0019).
const presignTTL = 15 * time.Minute

// S3Storage — S3-совместимое объектное хранилище (ADR 0019) через minio-go: загрузка и скачивание по
// предподписанным ссылкам. Креды берутся из конфига окружения (security.md).
type S3Storage struct {
	client *minio.Client
	bucket string
}

// NewS3Storage создаёт клиента S3-совместимого хранилища.
func NewS3Storage(endpoint, bucket, accessKey, secretKey string, useSSL bool) (*S3Storage, error) {
	cl, err := minio.New(endpoint, &minio.Options{
		Creds:  credentials.NewStaticV4(accessKey, secretKey, ""),
		Secure: useSSL,
	})
	if err != nil {
		return nil, fmt.Errorf("filestore: s3 init: %w", err)
	}
	return &S3Storage{client: cl, bucket: bucket}, nil
}

// UploadURL возвращает предподписанную ссылку на загрузку объекта (PUT).
func (s *S3Storage) UploadURL(key string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	u, err := s.client.PresignedPutObject(ctx, s.bucket, key, presignTTL)
	if err != nil {
		return "", fmt.Errorf("filestore: presign put: %w", err)
	}
	return u.String(), nil
}

// DownloadURL возвращает предподписанную ссылку на скачивание объекта (GET).
func (s *S3Storage) DownloadURL(key string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	u, err := s.client.PresignedGetObject(ctx, s.bucket, key, presignTTL, url.Values{})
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
