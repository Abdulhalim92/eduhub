// Package config читает конфигурацию приложения из переменных окружения.
package config

import (
	"crypto/sha256"
	"fmt"
	"os"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/pkg/filestore"
)

// Config — все параметры запуска сервиса.
type Config struct {
	Env            string // dev | staging | production — влияет на диагностические логи
	Port           string
	DatabaseURL    string
	JWTSecret      string
	JWTAccessTTL   time.Duration
	JWTRefreshTTL  time.Duration
	BcryptCost     int
	AcquiringKey   []byte        // 32-байтный ключ для шифрования секретов эквайринга (NFR-SEC-040)
	WorkerInterval time.Duration // период прогона плановых задач (cmd/worker)
	Integrations   Integrations  // внешние шлюзы: креды из окружения (security.md)
}

// Integrations — параметры внешних шлюзов. Пустое значение = интеграция не настроена, используется
// заглушка (dev/тесты). Реальные провайдеры Таджикистана не выбраны (Q-006/025/032): адаптеры
// generic (URL + логин/пароль/токен), протокол конкретного провайдера дописывается позже.
type Integrations struct {
	// SMS-шлюз (код входа и уведомления): generic HTTP POST.
	SMSGatewayURL      string
	SMSGatewayLogin    string
	SMSGatewayPassword string
	// Telegram Bot API (уведомления) + секрет вебхука (заголовок X-Telegram-Bot-Api-Secret-Token).
	TelegramBotToken      string
	TelegramWebhookSecret string
	// Геокодер (адрес → координаты при публикации филиала).
	GeocoderURL string
	GeocoderKey string
	// S3-совместимое объектное хранилище (файлы, ADR 0019).
	S3Endpoint string
	// S3PublicEndpoint — адрес хранилища для браузера: им подписываются ссылки (пусто — S3Endpoint).
	S3PublicEndpoint string
	S3Bucket         string
	S3AccessKey      string
	S3SecretKey      string
	S3UseSSL         bool
}

// IsProd сообщает, что сервис запущен в продакшене (строгие логи без диагностических секретов).
func (c Config) IsProd() bool { return c.Env == "production" }

// Load собирает конфиг из окружения, подставляя безопасные для разработки значения.
// Для JWTSecret в проде секрет обязан прийти из окружения (см. security.md).
func Load() (Config, error) {
	cfg := Config{
		Env:            env("APP_ENV", "dev"),
		Port:           env("PORT", "8080"),
		DatabaseURL:    env("DATABASE_URL", "postgres://eduhub:eduhub@127.0.0.1:5433/eduhub?sslmode=disable"),
		JWTSecret:      env("JWT_SECRET", "dev-insecure-secret-change-me"),
		JWTAccessTTL:   envDuration("JWT_ACCESS_TTL", 15*time.Minute),
		JWTRefreshTTL:  envDuration("JWT_REFRESH_TTL", 720*time.Hour),
		BcryptCost:     envInt("BCRYPT_COST", 12),
		WorkerInterval: envDuration("WORKER_INTERVAL", 24*time.Hour),
	}
	if cfg.JWTSecret == "" {
		return Config{}, fmt.Errorf("config: JWT_SECRET обязателен")
	}
	// Мастер-ключ эквайринга: в проде обязан прийти из окружения (security.md). Строку приводим к 32
	// байтам через SHA-256. В dev подставляем безопасный для разработки дефолт.
	if cfg.IsProd() && os.Getenv("ACQUIRING_MASTER_KEY") == "" {
		return Config{}, fmt.Errorf("config: ACQUIRING_MASTER_KEY обязателен в проде")
	}
	sum := sha256.Sum256([]byte(env("ACQUIRING_MASTER_KEY", "dev-insecure-acquiring-key-change-me")))
	cfg.AcquiringKey = sum[:]

	cfg.Integrations = Integrations{
		SMSGatewayURL:         os.Getenv("SMS_GATEWAY_URL"),
		SMSGatewayLogin:       os.Getenv("SMS_GATEWAY_LOGIN"),
		SMSGatewayPassword:    os.Getenv("SMS_GATEWAY_PASSWORD"),
		TelegramBotToken:      os.Getenv("TELEGRAM_BOT_TOKEN"),
		TelegramWebhookSecret: os.Getenv("TELEGRAM_WEBHOOK_SECRET"),
		GeocoderURL:           os.Getenv("GEOCODER_URL"),
		GeocoderKey:           os.Getenv("GEOCODER_KEY"),
		S3Endpoint:            os.Getenv("S3_ENDPOINT"),
		S3PublicEndpoint:      os.Getenv("S3_PUBLIC_ENDPOINT"),
		S3Bucket:              os.Getenv("S3_BUCKET"),
		S3AccessKey:           os.Getenv("S3_ACCESS_KEY"),
		S3SecretKey:           os.Getenv("S3_SECRET_KEY"),
		S3UseSSL:              os.Getenv("S3_USE_SSL") == "true",
	}
	return cfg, nil
}

func env(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}

func envInt(key string, def int) int {
	if v := os.Getenv(key); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return n
		}
	}
	return def
}

func envDuration(key string, def time.Duration) time.Duration {
	if v := os.Getenv(key); v != "" {
		if d, err := time.ParseDuration(v); err == nil {
			return d
		}
	}
	return def
}

// S3Config — настройки файлового хранилища для filestore.NewS3Storage.
func (i Integrations) S3Config() filestore.S3Config {
	return filestore.S3Config{Endpoint: i.S3Endpoint, PublicEndpoint: i.S3PublicEndpoint, Bucket: i.S3Bucket,
		AccessKey: i.S3AccessKey, SecretKey: i.S3SecretKey, UseSSL: i.S3UseSSL}
}
