package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/inventory"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func newInventory(db *gorm.DB) *inventory.Service {
	return inventory.NewService(inventory.NewRepository(db), audit.New())
}

func setInventoryModule(t *testing.T, db *gorm.DB, center int64, on bool) {
	t.Helper()
	if err := db.Exec("UPDATE plans SET module_inventory = ? WHERE id = (SELECT plan_id FROM centers WHERE id = ?)", on, center).Error; err != nil {
		t.Fatal(err)
	}
}

// TestCTR_AST_010_IssueReturn — выдача и возврат актива; контроль невозвращённых.
func TestCTR_AST_010_IssueReturn(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newInventory(db)
	ctx := context.Background()
	setInventoryModule(t, db, center, true)

	a, err := svc.CreateAsset(ctx, actor(), center, inventory.CreateAssetRequest{Name: "Ноутбук", Category: "tech"})
	if err != nil || a.Status != inventory.AssetAvailable {
		t.Fatalf("создание актива: %+v / %v", a, err)
	}
	iss, err := svc.Issue(ctx, actor(), center, a.ID, inventory.IssueRequest{HolderKind: inventory.HolderStudent, HolderID: students[0]})
	if err != nil || iss.Status != inventory.IssueActive {
		t.Fatalf("выдача: %+v / %v", iss, err)
	}
	// Актив теперь занят — повторная выдача отклонена.
	if _, err := svc.Issue(ctx, actor(), center, a.ID, inventory.IssueRequest{HolderKind: inventory.HolderStudent, HolderID: students[1]}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("выдача занятого актива должна давать CONFLICT")
	}
	// Невозвращённые — одна запись.
	out, err := svc.Outstanding(ctx, center)
	if err != nil || len(out) != 1 {
		t.Fatalf("невозвращённых должно быть 1: %+v / %v", out, err)
	}
	// Возврат.
	r, err := svc.Return(ctx, actor(), center, iss.ID)
	if err != nil || r.Status != inventory.IssueReturned {
		t.Fatalf("возврат: %+v / %v", r, err)
	}
	// Повторный возврат — конфликт.
	if _, err := svc.Return(ctx, actor(), center, iss.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторный возврат должен давать CONFLICT")
	}
	// После возврата актив снова доступен — можно выдать снова.
	if _, err := svc.Issue(ctx, actor(), center, a.ID, inventory.IssueRequest{HolderKind: inventory.HolderStudent, HolderID: students[1]}); err != nil {
		t.Fatalf("после возврата актив должен снова выдаваться: %v", err)
	}
	// Неизвестный держатель отклоняется.
	if _, err := svc.CreateAsset(ctx, actor(), center, inventory.CreateAssetRequest{Name: "Планшет"}); err != nil {
		t.Fatal(err)
	}
	a2, _ := svc.ListAssets(ctx, center)
	_ = a2
	if _, err := svc.Issue(ctx, actor(), center, a.ID+9999, inventory.IssueRequest{HolderKind: inventory.HolderStudent, HolderID: students[0]}); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("несуществующий актив → NOT_FOUND")
	}
}

// TestCTR_AST_010_ModuleOff — выключенный модуль инвентаря → FORBIDDEN.
func TestCTR_AST_010_ModuleOff(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	svc := newInventory(db)
	ctx := context.Background()
	setInventoryModule(t, db, center, false)

	if _, err := svc.CreateAsset(ctx, actor(), center, inventory.CreateAssetRequest{Name: "Ноутбук"}); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("выключенный модуль должен давать FORBIDDEN, got %v", err)
	}
}

// TestCTR_AST_010_CrossCenter — актив другого центра недоступен (NOT_FOUND).
func TestCTR_AST_010_CrossCenter(t *testing.T) {
	db, _ := freshDB(t)
	_, centerA, _, _, _ := journalGroup(t, db)
	svc := newInventory(db)
	ctx := context.Background()
	setInventoryModule(t, db, centerA, true)
	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	setInventoryModule(t, db, centerB, true)

	a, err := svc.CreateAsset(ctx, actor(), centerA, inventory.CreateAssetRequest{Name: "Проектор"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Issue(ctx, actor(), centerB, a.ID, inventory.IssueRequest{HolderKind: inventory.HolderStaff, HolderID: 1}); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("актив другого центра должен быть недоступен (NOT_FOUND)")
	}
}
