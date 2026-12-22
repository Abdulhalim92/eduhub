package integration_test

import (
	"context"
	"github.com/line/eduhub-backend/internal/modules/planlimits"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

func newCenters(db *gorm.DB) *centers.Service {
	svc := centers.NewService(centers.NewRepository(db), audit.New())
	svc.SetDowngradeDeps(newBilling(db), planlimits.NewService(audit.New()))
	return svc
}

func TestCentersChurn(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	now := time.Now().UTC()
	far := now.AddDate(0, 0, 50)
	d30 := now.AddDate(0, 0, -30) // высокий риск по BR-045: 47 (30 дней без входа) + 20 (нет уроков) = 67
	d12 := now.AddDate(0, 0, -12) // средний по BR-045: 26 + 20 = 46

	seedCenter(t, db, &centers.Center{Name: "Высокий риск", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &d30, ExpiresAt: &far})
	seedCenter(t, db, &centers.Center{Name: "Связались", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &d12, ExpiresAt: &far, Contacted: true})
	seedCenter(t, db, &centers.Center{Name: "Обычный", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})

	svc := newCenters(db)

	all, err := svc.Churn(ctx, "all")
	if err != nil {
		t.Fatalf("churn: %v", err)
	}
	if all.Meta.Total != 2 || all.Meta.ActiveCenters != 3 {
		t.Fatalf("meta: %+v (ожидалось total=2, active=3)", all.Meta)
	}
	if all.Meta.High != 1 || all.Meta.WithoutManager != 2 || all.Meta.Contacted != 1 {
		t.Fatalf("плитки: %+v (ожидалось high=1, withoutManager=2, contacted=1)", all.Meta)
	}
	// Сортировка по убыванию риска: высокий риск первым.
	if len(all.Items) != 2 || all.Items[0].Name != "Высокий риск" {
		t.Fatalf("порядок/состав: %+v", all.Items)
	}
	// Критерий PLT-DSH-020 №1: заблокированные/недавние не попадают (их тут нет → 2).

	nomgr, err := svc.Churn(ctx, "nomanager")
	if err != nil || len(nomgr.Items) != 2 {
		t.Fatalf("фильтр nomanager: %d / %v", len(nomgr.Items), err)
	}
	contacted, err := svc.Churn(ctx, "contacted")
	if err != nil || len(contacted.Items) != 1 || contacted.Items[0].Name != "Связались" {
		t.Fatalf("фильтр contacted: %+v / %v", contacted.Items, err)
	}
}

func TestCentersExpiring(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	now := time.Now().UTC()
	in5 := now.AddDate(0, 0, 5)
	in10 := now.AddDate(0, 0, 10)
	past := now.AddDate(0, 0, -3) // уже просрочен

	d := seedCenter(t, db, &centers.Center{Name: "Через 5 дней", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &in5})
	seedCenter(t, db, &centers.Center{Name: "Через 10 дней", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &in10})
	seedCenter(t, db, &centers.Center{Name: "Просрочен", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &past})

	// Критерий PLT-DSH-030 №1: у «Через 5 дней» есть открытый счёт на продление.
	mustExec(t, db, &billing.Invoice{
		ID: "INV-R1", CenterID: d, Kind: billing.KindRenewal, Status: billing.StatusPending,
		AmountDiram: money.FromSomoni(900), Purpose: "Продление", IssuedAt: now,
	})

	res, err := newCenters(db).Expiring(ctx, 14)
	if err != nil {
		t.Fatalf("expiring: %v", err)
	}
	if res.Meta.Count != 3 || res.Meta.Within7 != 2 || res.Meta.Expired != 1 || res.Meta.Invoiced != 1 {
		t.Fatalf("плитки: %+v (ожидалось count=3, within7=2, expired=1, invoiced=1)", res.Meta)
	}
	if res.Meta.Amount.Somoni() != 2700 { // 3 × 900
		t.Fatalf("amount=%d сомони, ожидалось 2700", res.Meta.Amount.Somoni())
	}
	// Сортировка по возрастанию дней: просроченный → через 5 → через 10.
	if len(res.Items) != 3 || res.Items[0].Name != "Просрочен" || res.Items[2].Name != "Через 10 дней" {
		t.Fatalf("порядок: %v", []string{res.Items[0].Name, res.Items[1].Name, res.Items[2].Name})
	}
}
