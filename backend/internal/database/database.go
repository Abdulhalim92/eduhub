// Package database открывает пул соединений к PostgreSQL через GORM и даёт
// помощник транзакций. Денежные пути используют Tx с блокировкой строк (money.md).
package database

import (
	"context"
	"fmt"
	"log/slog"
	"strconv"
	"time"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Open подключается к БД и проверяет связь пингом.
func Open(ctx context.Context, dsn string) (*gorm.DB, error) {
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{
		Logger:                 logger.Default.LogMode(logger.Warn),
		SkipDefaultTransaction: true, // транзакции открываем явно там, где нужны
	})
	if err != nil {
		return nil, fmt.Errorf("database: open: %w", err)
	}
	sqlDB, err := db.DB()
	if err != nil {
		return nil, fmt.Errorf("database: sql handle: %w", err)
	}
	sqlDB.SetMaxOpenConns(20)
	sqlDB.SetMaxIdleConns(5)
	sqlDB.SetConnMaxLifetime(time.Hour)

	pingCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if err := sqlDB.PingContext(pingCtx); err != nil {
		return nil, fmt.Errorf("database: ping: %w", err)
	}
	slog.Info("database connected")
	return db, nil
}

// WithTenantTx выполняет fn в транзакции с контекстом центра для RLS (ADR 0005): задаёт
// app.tenant_id и переключается на роль liniya_app (без BYPASSRLS), поэтому на tenant-таблицах
// действуют политики изоляции. SET LOCAL и set_config(...,true) живут только внутри транзакции
// и снимаются при commit/rollback, поэтому соединение возвращается в пул в исходной роли.
func WithTenantTx(ctx context.Context, db *gorm.DB, centerID int64, fn func(tx *gorm.DB) error) error {
	return db.Transaction(func(tx *gorm.DB) error {
		// Значение задаём до смены роли (под привилегированной сессией), затем понижаем роль.
		if err := tx.WithContext(ctx).Exec("SELECT set_config('app.tenant_id', ?, true)", strconv.FormatInt(centerID, 10)).Error; err != nil {
			return fmt.Errorf("database: set tenant: %w", err)
		}
		if err := tx.WithContext(ctx).Exec("SET LOCAL ROLE liniya_app").Error; err != nil {
			return fmt.Errorf("database: set role: %w", err)
		}
		return fn(tx)
	})
}

// Close закрывает пул соединений.
func Close(db *gorm.DB) error {
	sqlDB, err := db.DB()
	if err != nil {
		return err
	}
	return sqlDB.Close()
}
