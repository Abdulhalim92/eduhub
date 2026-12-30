package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/auditlog"
	"gorm.io/gorm"
)

// Журнал аудита центра (BR-060): у записи есть center_id (явный, из сущности «центр» или из контекста
// запроса), он входит в хеш-цепочку; владелец видит только записи своего центра с фильтрами и пагинацией.

func auditCenterOf(t *testing.T, db *gorm.DB, action string) *int64 {
	t.Helper()
	var id *int64
	if err := db.Raw("SELECT center_id FROM audit_log WHERE action = ? ORDER BY id DESC LIMIT 1", action).Scan(&id).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

func TestBR060_AuditCenterResolved(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	rec := audit.New()
	ctx := context.Background()
	other := makeCenter(t, db, "pro", 0, 0, 0)

	// 1) Сущность «центр».
	if err := rec.Log(ctx, db, audit.Event{Actor: actor(), Action: "test.center_entity", EntityType: "center", EntityID: itoaTest(center)}); err != nil {
		t.Fatal(err)
	}
	// 2) Центр из контекста запроса.
	if err := rec.Log(audit.WithCenter(ctx, center), db, audit.Event{Actor: actor(), Action: "test.ctx", EntityType: "lesson", EntityID: "1"}); err != nil {
		t.Fatal(err)
	}
	// 3) Явный центр важнее контекста.
	if err := rec.Log(audit.WithCenter(ctx, center), db, audit.Event{Actor: actor(), Action: "test.explicit", EntityType: "plan", CenterID: other}); err != nil {
		t.Fatal(err)
	}
	// 4) Событие платформы без центра.
	if err := rec.Log(ctx, db, audit.Event{Actor: actor(), Action: "test.platform", EntityType: "plan", EntityID: "1"}); err != nil {
		t.Fatal(err)
	}
	for action, want := range map[string]int64{"test.center_entity": center, "test.ctx": center, "test.explicit": other} {
		if got := auditCenterOf(t, db, action); got == nil || *got != want {
			t.Fatalf("%s: center_id=%v, want %d", action, got, want)
		}
	}
	if got := auditCenterOf(t, db, "test.platform"); got != nil {
		t.Fatalf("событие платформы без центра, got %d", *got)
	}
	// center_id входит в хеш: подмена поля ломает проверку цепочки.
	var ok bool
	if err := db.Raw("SELECT ok FROM audit_verify()").Scan(&ok).Error; err != nil || !ok {
		t.Fatalf("цепочка цела: %v / %v", ok, err)
	}
	var tampered bool
	err := db.Raw(`SELECT encode(digest(prev_hash || audit_payload(id, at, actor_name, actor_role, ip, device, action, entity_type,
		entity_id, entity_name, before, after, reason, center_id + 1), 'sha256'), 'hex') <> hash
		FROM audit_log WHERE action = 'test.ctx'`).Scan(&tampered).Error
	if err != nil || !tampered {
		t.Fatalf("другой center_id даёт другой хеш: %v / %v", tampered, err)
	}
}

func TestBR060_CenterAuditList(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	other := makeCenter(t, db, "pro", 0, 0, 0)
	rec := audit.New()
	ctx := context.Background()
	for i := 0; i < 12; i++ {
		if err := rec.Log(ctx, db, audit.Event{Actor: audit.Actor{Name: "Карима Владелец", Role: "owner"}, Action: "price.changed", EntityType: "center", EntityID: itoaTest(center)}); err != nil {
			t.Fatal(err)
		}
	}
	if err := rec.Log(ctx, db, audit.Event{Actor: audit.Actor{Name: "Поддержка", Role: "superadmin"}, Action: "plan.changed", EntityType: "center", EntityID: itoaTest(center)}); err != nil {
		t.Fatal(err)
	}
	if err := rec.Log(ctx, db, audit.Event{Actor: actor(), Action: "price.changed", EntityType: "center", EntityID: itoaTest(other)}); err != nil {
		t.Fatal(err)
	}
	svc := auditlog.NewService(auditlog.NewRepository(db))
	all, err := svc.CenterList(ctx, center, auditlog.CenterQuery{Page: 1, PageSize: 10})
	if err != nil {
		t.Fatal(err)
	}
	var own int64
	db.Raw("SELECT count(*) FROM audit_log WHERE center_id = ?", center).Scan(&own)
	if all.Total != own || len(all.Items) != 10 {
		t.Fatalf("только свой центр, страница по 10: total=%d (в БД %d), items=%d", all.Total, own, len(all.Items))
	}
	// Записи платформы о центре видны центру.
	plat, err := svc.CenterList(ctx, center, auditlog.CenterQuery{Action: "plan.changed", Page: 1, PageSize: 10})
	if err != nil || plat.Total != 1 || plat.Items[0].Actor.Role != "superadmin" {
		t.Fatalf("запись платформы о центре: %+v / %v", plat, err)
	}
	byActor, err := svc.CenterList(ctx, center, auditlog.CenterQuery{Actor: "карима", Page: 2, PageSize: 10})
	if err != nil || byActor.Total != 12 || len(byActor.Items) != 2 {
		t.Fatalf("фильтр по исполнителю и вторая страница: total=%d items=%d / %v", byActor.Total, len(byActor.Items), err)
	}
	future, err := svc.CenterList(ctx, center, auditlog.CenterQuery{From: "2999-01-01", Page: 1, PageSize: 10})
	if err != nil || future.Total != 0 {
		t.Fatalf("фильтр по периоду: %d / %v", future.Total, err)
	}
	if _, err := svc.CenterList(ctx, center, auditlog.CenterQuery{From: "вчера", Page: 1, PageSize: 10}); asAPIError(t, err).Fields["from"] == "" {
		t.Fatal("неверная дата — ошибка поля from")
	}
}
