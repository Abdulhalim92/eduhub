// Общие помощники сидера: указатели, суммы, последовательности.

package main

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

func ptrStr(s string) *string { return &s }

func ptrI64(n int64) *int64 { return &n }

func som(v int64) money.Somoni { return money.FromSomoni(v) }

func ptrTime(t time.Time) *time.Time { return &t }

func bumpSequence(ctx context.Context, db *gorm.DB, table string) error {
	// Явные id не двигают IDENTITY-последовательность: выставим её на max(id).
	q := `SELECT setval(pg_get_serial_sequence(?, 'id'), COALESCE((SELECT MAX(id) FROM ` + table + `), 1))`
	return db.WithContext(ctx).Exec(q, table).Error
}

func ptrInt(v int) *int { return &v }
