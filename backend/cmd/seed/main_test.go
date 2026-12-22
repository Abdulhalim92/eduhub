package main

import (
	"context"
	"fmt"
	"net/url"
	"os"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/database"
	"github.com/line/eduhub-backend/internal/migrate"
	"gorm.io/gorm"
)

// tempSeedDB создаёт отдельную БД, чтобы не пересекаться с интеграционными тестами,
// которые пересоздают схему eduhub_test.
func tempSeedDB(t *testing.T) *gorm.DB {
	t.Helper()
	base := os.Getenv("TEST_DATABASE_URL")
	if base == "" {
		t.Skip("TEST_DATABASE_URL не задан — пропускаю")
	}
	ctx := context.Background()
	admin, err := database.Open(ctx, base)
	if err != nil {
		t.Fatalf("open admin: %v", err)
	}
	name := fmt.Sprintf("eduhub_seed_test_%d", time.Now().UnixNano())
	if err := admin.Exec("CREATE DATABASE " + name).Error; err != nil {
		t.Fatalf("create db: %v", err)
	}
	t.Cleanup(func() {
		_ = admin.Exec("DROP DATABASE IF EXISTS " + name + " WITH (FORCE)").Error
		_ = database.Close(admin)
	})
	u, err := url.Parse(base)
	if err != nil {
		t.Fatal(err)
	}
	u.Path = "/" + name
	if err := migrate.Up(u.String()); err != nil {
		t.Fatalf("migrate: %v", err)
	}
	db, err := database.Open(ctx, u.String())
	if err != nil {
		t.Fatalf("open: %v", err)
	}
	t.Cleanup(func() { _ = database.Close(db) })
	return db
}

func lotCount(t *testing.T, db *gorm.DB) int64 {
	t.Helper()
	var n int64
	if err := db.Table("point_lots").Count(&n).Error; err != nil {
		t.Fatal(err)
	}
	return n
}

func mismatches(t *testing.T, db *gorm.DB) int64 {
	t.Helper()
	var n int64
	err := db.Raw(`SELECT COUNT(*) FROM students s WHERE s.coin <>
		COALESCE((SELECT SUM(remaining) FROM point_lots l WHERE l.student_id = s.id AND (l.expires_at IS NULL OR l.expires_at > now())), 0)`).Scan(&n).Error
	if err != nil {
		t.Fatal(err)
	}
	return n
}

func TestSeedPointLots(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	if err := seedPlans(ctx, db); err != nil {
		t.Fatal(err)
	}
	managerIDs, err := seedManagers(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	if err := seedCenters(ctx, db, managerIDs); err != nil {
		t.Fatal(err)
	}
	if err := seedModeration(ctx, db); err != nil {
		t.Fatal(err)
	}
	if err := seedCabinet(ctx, db); err != nil {
		t.Fatal(err)
	}
	if err := seedPointLots(ctx, db); err != nil {
		t.Fatal(err)
	}

	if lotCount(t, db) == 0 {
		t.Fatal("лоты не созданы")
	}
	if n := mismatches(t, db); n != 0 {
		t.Fatalf("у %d учеников сумма remaining лотов != students.coin", n)
	}
	var expired int64
	if err := db.Table("point_lots").Where("expires_at <= now()").Count(&expired).Error; err != nil || expired != 0 {
		t.Fatalf("лоты не должны быть истёкшими: n=%d err=%v", expired, err)
	}

	before := lotCount(t, db)
	if err := seedPointLots(ctx, db); err != nil {
		t.Fatal(err)
	}
	if after := lotCount(t, db); after != before {
		t.Fatalf("повторный запуск создал лоты: %d -> %d", before, after)
	}

	// Ученик с недостающими баллами получает лот на разницу, остальные пропускаются.
	var sid int64
	if err := db.Table("students").Where("coin > 0").Order("id").Limit(1).Pluck("id", &sid).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Exec("UPDATE students SET coin = coin + 7 WHERE id = ?", sid).Error; err != nil {
		t.Fatal(err)
	}
	if err := seedPointLots(ctx, db); err != nil {
		t.Fatal(err)
	}
	if after := lotCount(t, db); after != before+1 {
		t.Fatalf("ожидался ровно один новый лот: %d -> %d", before, after)
	}
	var diff int
	if err := db.Table("point_lots").Where("student_id = ?", sid).Order("id DESC").Limit(1).Pluck("amount", &diff).Error; err != nil || diff != 7 {
		t.Fatalf("лот на разницу = %d, err=%v", diff, err)
	}
	if n := mismatches(t, db); n != 0 {
		t.Fatalf("после доначисления расхождений: %d", n)
	}
}
