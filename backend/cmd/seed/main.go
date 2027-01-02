// Command seed применяет миграции и наполняет БД данными для разработки и демонстрации: тарифы,
// менеджеры платформы, 29 центров с кабинетами, счетами, филиалами и баллами, курсы маркетплейса,
// учётные записи суперадмина и администратора центра, демо-аккаунты ученика и родителя для входа
// по OTP. Расширенные демо-данные центра 1 (seedDemo, файлы demo_*.go) и демо-мир преподавателя из моков
// мобильного приложения с картинками в хранилище (seedMobileWorld) в production не создаются.
// Идемпотентен: повторный запуск не дублирует записи.
package main

import (
	"context"
	"log/slog"
	"os"

	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/database"
	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/pkg/filestore"
)

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	if err := run(); err != nil {
		slog.Error("seed failed", "error", err)
		os.Exit(1)
	}
	slog.Info("seed done")
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}
	if err := migrate.Up(cfg.DatabaseURL); err != nil {
		return err
	}
	ctx := context.Background()
	db, err := database.Open(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer func() { _ = database.Close(db) }()

	if err := seedPlans(ctx, db); err != nil {
		return err
	}
	managerIDs, err := seedManagers(ctx, db)
	if err != nil {
		return err
	}
	if err := seedCenters(ctx, db, managerIDs); err != nil {
		return err
	}
	if err := seedBilling(ctx, db); err != nil {
		return err
	}
	if err := seedMarketplace(ctx, db); err != nil {
		return err
	}
	if err := seedSMS(ctx, db); err != nil {
		return err
	}
	if err := seedModeration(ctx, db); err != nil {
		return err
	}
	if err := seedCabinet(ctx, db); err != nil {
		return err
	}
	if err := seedPointLots(ctx, db); err != nil {
		return err
	}
	if err := seedSuperAdmin(ctx, db, cfg.BcryptCost); err != nil {
		return err
	}
	if err := seedCenterAdmin(ctx, db, cfg.BcryptCost); err != nil {
		return err
	}
	if err := seedMobileDemo(ctx, db); err != nil {
		return err
	}
	if err := seedDemo(ctx, db, cfg); err != nil {
		return err
	}
	if err := seedActivity(ctx, db, cfg); err != nil {
		return err
	}
	if err := seedMobileWorld(ctx, db, cfg, mediaStorage(cfg)); err != nil {
		return err
	}
	return seedCenterAccess(ctx, db, cfg)
}

// mediaStorage — хранилище для картинок демо-данных (ADR 0019); nil — S3 не настроен, ссылки будут стаб-ссылками.
func mediaStorage(cfg config.Config) mediaStore {
	if cfg.Integrations.S3Endpoint == "" {
		return nil
	}
	s3, err := filestore.NewS3Storage(cfg.Integrations.S3Config())
	if err != nil {
		slog.Error("demo media: s3 init failed, files recorded without upload", "error", err)
		return nil
	}
	return s3
}

func envDefault(key, def string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return def
}
