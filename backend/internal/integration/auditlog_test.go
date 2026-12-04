package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/auditlog"
	"gorm.io/gorm"
)

func newAuditLog(db *gorm.DB) *auditlog.Service {
	return auditlog.NewService(auditlog.NewRepository(db))
}

// insertAudit кладёт запись напрямую в audit_log с нужным временем (INSERT разрешён, immutable — только UPDATE/DELETE).
func insertAudit(t *testing.T, db *gorm.DB, at time.Time, action, entityType, entityName, reason string) {
	t.Helper()
	name, rsn := entityName, reason
	mustExec(t, db, &audit.Entry{
		At: at, ActorName: "Алексей К.", ActorRole: "SuperAdmin",
		Action: action, EntityType: entityType, EntityName: &name, Reason: &rsn,
	})
}

func TestAuditLogFiltersAndPagination(t *testing.T) {
	db, _ := freshDB(t)
	ctx := context.Background()
	now := time.Now().UTC()

	// 12 записей по тарифам (для пагинации и фильтра по типу), 3 по центрам, 1 старая.
	for i := 0; i < 12; i++ {
		insertAudit(t, db, now, "plan.updated", "plan", "Про", "Индексация цен")
	}
	for i := 0; i < 3; i++ {
		insertAudit(t, db, now, "invoice.paid", "center", "Центр Перспектива", "INV-1042")
	}
	insertAudit(t, db, now.AddDate(0, 0, -40), "plan.changed", "center", "Старый центр", "Смена тарифа")

	svc := newAuditLog(db)

	// Без фильтров: всего 16, список действий отсортирован.
	all, err := svc.List(ctx, auditlog.ListQuery{Page: 1, PageSize: 10})
	if err != nil || all.AllTotal != 16 || all.Total != 16 {
		t.Fatalf("без фильтров: %+v / %v", all, err)
	}
	if len(all.Actions) != 3 || all.Actions[0] != "invoice.paid" || all.Actions[2] != "plan.updated" {
		t.Fatalf("список действий: %+v", all.Actions)
	}

	// Критерий PLT-AUD-020 №1: тип объекта «Тариф» → только тарифы.
	plans, err := svc.List(ctx, auditlog.ListQuery{EntityType: "plan", Page: 1, PageSize: 10})
	if err != nil || plans.Total != 12 {
		t.Fatalf("фильтр entityType=plan: total=%d / %v", plans.Total, err)
	}
	for _, it := range plans.Items {
		if it.Entity.Type != "plan" {
			t.Fatalf("в выдаче не-тариф: %+v", it.Entity)
		}
	}
	// Критерий PLT-AUD-020 №2: >10 записей разбиты на страницы.
	if len(plans.Items) != 10 {
		t.Fatalf("страница 1 должна содержать 10 записей, got %d", len(plans.Items))
	}
	page2, err := svc.List(ctx, auditlog.ListQuery{EntityType: "plan", Page: 2, PageSize: 10})
	if err != nil || len(page2.Items) != 2 || page2.Total != 12 {
		t.Fatalf("страница 2: items=%d total=%d / %v", len(page2.Items), page2.Total, err)
	}

	// Фильтр по действию-префиксу: "invoice" матчит invoice.paid.
	inv, err := svc.List(ctx, auditlog.ListQuery{Action: "invoice", Page: 1, PageSize: 10})
	if err != nil || inv.Total != 3 {
		t.Fatalf("фильтр action=invoice: total=%d / %v", inv.Total, err)
	}

	// Период: последние 30 дней исключают запись 40-дневной давности.
	recent, err := svc.List(ctx, auditlog.ListQuery{Days: 30, Page: 1, PageSize: 100})
	if err != nil || recent.Total != 15 {
		t.Fatalf("фильтр days=30: total=%d (ожидалось 15) / %v", recent.Total, err)
	}

	// Поиск по имени объекта.
	found, err := svc.List(ctx, auditlog.ListQuery{Q: "Про", Page: 1, PageSize: 10})
	if err != nil || found.Total != 12 {
		t.Fatalf("поиск q=Про: total=%d / %v", found.Total, err)
	}
}
