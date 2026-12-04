package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/moderation"
	"github.com/line/eduhub-backend/internal/modules/overview"
	"github.com/line/eduhub-backend/internal/modules/sms"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

func newOverview(db *gorm.DB) *overview.Service {
	c := centers.NewService(centers.NewRepository(db), audit.New())
	m := moderation.NewService(moderation.NewRepository(db), audit.New())
	return overview.NewService(c, m)
}

func seedCenter(t *testing.T, db *gorm.DB, c *centers.Center) int64 {
	t.Helper()
	c.City, c.Owner, c.Phone, c.PlanID = "Душанбе", "Владелец", "+992", "pro"
	if c.Status == "" {
		c.Status = "active"
	}
	mustExec(t, db, c)
	return c.ID
}

func pendingSubmission(t *testing.T, db *gorm.DB, centerID int64) {
	t.Helper()
	mustExec(t, db, &moderation.Submission{
		CenterID: centerID, Branch: "Филиал", City: "Душанбе", Address: "ул. Рудаки 1",
		GPSLat: 38.5, GPSLng: 68.7, GeoLat: 38.5, GeoLng: 68.7, Status: moderation.StatusPending,
	})
}

func TestPlatformDashboard(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db) // pro: price 900, limit staff 50
	ctx := context.Background()
	now := time.Now().UTC()
	soon := now.AddDate(0, 0, 5)    // подписка истекает через 5 дней (≤14)
	far := now.AddDate(0, 0, 50)    // далеко
	stale := now.AddDate(0, 0, -15) // не входил 15 дней (>10)

	// Истекающий: активный платный, подписка через 5 дней, недавний вход.
	seedCenter(t, db, &centers.Center{Name: "Истекает", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &soon})
	// Отток: не входил 15 дней, подписка далеко.
	seedCenter(t, db, &centers.Center{Name: "Отток", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &stale, ExpiresAt: &far})
	// У лимита: 50 из 50 сотрудников (100% ≥ 80%), недавний вход, подписка далеко.
	seedCenter(t, db, &centers.Center{Name: "У лимита", StaffUsed: 50, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})
	// Овердрафт: отрицательный баланс, недавний вход, подписка далеко.
	overdraftID := seedCenter(t, db, &centers.Center{Name: "Овердрафт", BalanceDiram: money.FromSomoni(-50), StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})

	// Две заявки на модерации (у центра овердрафта — не важно чьи).
	pendingSubmission(t, db, overdraftID)
	pendingSubmission(t, db, overdraftID)

	// Остаток SMS: пакет (для FK) и продажа с остатком 200.
	mustExec(t, db, &sms.Package{ID: "p1", SMS: 1000, PriceDiram: money.FromSomoni(100), Active: true})
	mustExec(t, db, &sms.Sale{ID: "SALE-1", CenterID: overdraftID, PackageID: "p1", SMS: 1000, Remaining: 200, PriceDiram: money.FromSomoni(100), Status: "paid"})

	res, err := newOverview(db).Dashboard(ctx)
	if err != nil {
		t.Fatalf("дашборд: %v", err)
	}

	if res.KPI.Centers != 4 {
		t.Fatalf("centers=%d, ожидалось 4", res.KPI.Centers)
	}
	if res.KPI.ActiveSubs != 4 {
		t.Fatalf("activeSubs=%d, ожидалось 4 (все активные платные)", res.KPI.ActiveSubs)
	}
	if res.KPI.Overdraft != 1 {
		t.Fatalf("overdraft=%d, ожидалось 1", res.KPI.Overdraft)
	}
	if res.KPI.SMSRemaining != 200 {
		t.Fatalf("smsRemaining=%d, ожидалось 200", res.KPI.SMSRemaining)
	}
	if res.Attention.Expiring != 1 || res.Attention.Churn != 1 || res.Attention.NearLimit != 1 {
		t.Fatalf("очереди: %+v (ожидалось expiring=1, churn=1, nearLimit=1)", res.Attention)
	}
	if res.Attention.ModerationPending != 2 {
		t.Fatalf("moderationPending=%d, ожидалось 2", res.Attention.ModerationPending)
	}
	if res.Attention.Total != 5 { // 2 + 1 + 1 + 1
		t.Fatalf("total=%d, ожидалось 5", res.Attention.Total)
	}
}
