package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/auditlog"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// F1: GET /plans/near-limit — центры «у лимита» (BR-021).
func TestNearLimitListsCentersAtLimit(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db) // pro: лимит сотрудников 50
	ctx := context.Background()

	atLimit := makeCenter(t, db, "pro", 0, 0, 50) // 50/50 = 100% ≥ 80%
	below := makeCenter(t, db, "pro", 0, 0, 1)    // 1/50 — не у лимита

	res, err := newCenters(db).NearLimit(ctx, 80)
	if err != nil {
		t.Fatal(err)
	}
	var hasAtLimit, hasBelow bool
	for _, it := range res.Items {
		if it.ID == atLimit {
			hasAtLimit = true
		}
		if it.ID == below {
			hasBelow = true
		}
	}
	if !hasAtLimit || hasBelow || res.Meta.Count < 1 {
		t.Fatalf("near-limit должен содержать центр у лимита и не содержать остальные: %+v", res)
	}
}

// F2: GET /centers/{id}/cash/shifts/current — текущая открытая смена (nil, пока не открыта).
func TestCurrentShiftReflectsOpenShift(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	csvc := newCashier(db)
	center := makeCenter(t, db, "pro", 0, 0, 0)

	cur, err := csvc.CurrentShift(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if cur != nil {
		t.Fatalf("без открытой смены ожидался nil, got %+v", cur)
	}

	if _, err := csvc.OpenShift(ctx, actor(), center, cashier.OpenShiftRequest{CashierName: "Касса"}); err != nil {
		t.Fatal(err)
	}
	cur, err = csvc.CurrentShift(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if cur == nil || cur.Status != cashier.ShiftOpen {
		t.Fatalf("ожидалась открытая смена: %+v", cur)
	}
}

// F3: GET /centers/activity — лента аудита, сужённая до событий центров (entityType=center).
func TestCentersActivityFiltersCenterEvents(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	now := time.Now().UTC()
	insertAudit(t, db, now, "center.connected", "center", "Центр А", "подключение")
	insertAudit(t, db, now, "plan.updated", "plan", "Про", "правка тарифа")

	// Поведение GET /centers/activity: List с entityType=center.
	res, err := newAuditLog(db).List(ctx, auditlog.ListQuery{EntityType: "center", Page: 1, PageSize: 50})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Items) != 1 {
		t.Fatalf("лента по центрам должна содержать только события центров, got %d: %+v", len(res.Items), res.Items)
	}
}

// F4: POST /centers/remind — напоминание выбранным центрам, идемпотентно.
func TestRemindCentersMarksAndCountsOnce(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	svc := newCenters(db)
	c1 := makeCenter(t, db, "pro", 0, 0, 0)
	c2 := makeCenter(t, db, "pro", 0, 0, 0)

	res, err := svc.RemindCenters(ctx, actor(), []int64{c1, c2})
	if err != nil {
		t.Fatal(err)
	}
	if res.Reminded != 2 {
		t.Fatalf("ожидалось 2 напоминания, got %d", res.Reminded)
	}
	res2, err := svc.RemindCenters(ctx, actor(), []int64{c1, c2})
	if err != nil {
		t.Fatal(err)
	}
	if res2.Reminded != 0 {
		t.Fatalf("повторное напоминание не должно считаться: got %d", res2.Reminded)
	}
}

// F5: POST /centers/{id}/admin-access — сброс доступа владельца (новый одноразовый пароль).
func TestAdminAccessResetsOwnerPassword(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	ctx := context.Background()
	cen, _ := newCentersWithProfile(db)

	conn, err := cen.Connect(ctx, actor(), centers.ConnectInput{
		Name: "Центр F", City: "Душанбе", Owner: "Владелец", Phone: "+992900000009", AdminLogin: "ownerf",
	})
	if err != nil {
		t.Fatal(err)
	}

	// Короткая причина — отказ (BR).
	if _, err := cen.ResetAdminAccess(ctx, actor(), conn.Center.ID, "x"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("короткая причина должна отклоняться")
	}

	res, err := cen.ResetAdminAccess(ctx, actor(), conn.Center.ID, "владелец потерял доступ")
	if err != nil {
		t.Fatal(err)
	}
	if res.Login != conn.Login || res.Password == "" || !res.MustChange {
		t.Fatalf("сброс должен вернуть прежний логин и новый одноразовый пароль: %+v", res)
	}
}
