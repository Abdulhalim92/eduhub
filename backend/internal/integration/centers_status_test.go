package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func auditCount(t *testing.T, db *gorm.DB, action string) int64 {
	t.Helper()
	var n int64
	if err := db.Table("audit_log").Where("action = ?", action).Count(&n).Error; err != nil {
		t.Fatalf("audit count: %v", err)
	}
	return n
}

func TestCenterSetStatus(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	id := seedCenter(t, db, &centers.Center{Name: "Центр статуса", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1})
	svc := newCenters(db)

	// Блокировка с причиной — статус меняется, пишется аудит center.blocked.
	dto, err := svc.SetStatus(ctx, actor(), id, "blocked", "Неоплата счёта за подписку")
	if err != nil || dto.Status != "blocked" {
		t.Fatalf("блокировка: %+v / %v", dto, err)
	}
	if auditCount(t, db, "center.blocked") != 1 {
		t.Fatal("ожидалась запись аудита center.blocked")
	}

	// Повтор того же статуса — конфликт.
	if _, err := svc.SetStatus(ctx, actor(), id, "blocked", "ещё раз блок"); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повтор статуса должен быть CONFLICT, got %v", err)
	}

	// Разблокировка с причиной (A7) — статус active, аудит center.unblocked.
	dto, err = svc.SetStatus(ctx, actor(), id, "active", "Оплата получена, доступ восстановлен")
	if err != nil || dto.Status != "active" {
		t.Fatalf("разблокировка: %+v / %v", dto, err)
	}
	if auditCount(t, db, "center.unblocked") != 1 {
		t.Fatal("ожидалась запись аудита center.unblocked")
	}

	// Короткая причина и недопустимый статус — VALIDATION.
	if _, err := svc.SetStatus(ctx, actor(), id, "blocked", "abc"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("короткая причина — VALIDATION, got %v", err)
	}
	if _, err := svc.SetStatus(ctx, actor(), id, "frozen", "нормальная причина"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("недопустимый статус — VALIDATION, got %v", err)
	}
}

func TestEnterSupport(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	id := seedCenter(t, db, &centers.Center{Name: "Центр поддержки", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1})
	svc := newCenters(db)

	// Вход с причиной — ok, срок в будущем, аудит support.entered (критерий PLT-CTR-050 №1).
	ensureSuperUser(t, db, 1)
	super := actor()
	super.UID = 1
	res, err := svc.EnterSupport(ctx, super, id, "Диагностика расписания по обращению")
	if err != nil || !res.OK || !res.ExpiresAt.After(time.Now()) {
		t.Fatalf("вход в поддержку: %+v / %v", res, err)
	}
	if auditCount(t, db, "support.entered") != 1 {
		t.Fatal("ожидалась запись аудита support.entered")
	}

	// Без причины — отклонено (критерий №4).
	if _, err := svc.EnterSupport(ctx, actor(), id, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("без причины — VALIDATION, got %v", err)
	}

	// В заблокированный центр войти нельзя (BR-012).
	if _, err := svc.SetStatus(ctx, actor(), id, "blocked", "Блокировка для теста"); err != nil {
		t.Fatal(err)
	}
	if _, err := svc.EnterSupport(ctx, actor(), id, "Попытка войти в заблокированный"); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("заблокированный центр — CONFLICT, got %v", err)
	}
}
