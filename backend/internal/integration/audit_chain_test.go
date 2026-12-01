package integration_test

import (
	"context"
	"strconv"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/auditlog"
)

// SYS-AUD: хеш-цепочка журнала аудита цела при нормальной записи и ловит подделку содержимого.
func TestAuditChainVerify(t *testing.T) {
	db, _ := freshDB(t)
	rec := audit.New()
	ctx := context.Background()
	for i := 0; i < 3; i++ {
		if err := rec.Log(ctx, db, audit.Event{
			Actor: actor(), Action: "test.event", EntityType: "center", EntityID: strconv.Itoa(i),
			After: map[string]any{"n": i}, Reason: "проверка цепочки",
		}); err != nil {
			t.Fatalf("запись аудита %d: %v", i, err)
		}
	}
	svc := auditlog.NewService(auditlog.NewRepository(db))

	v, err := svc.Verify(ctx)
	if err != nil {
		t.Fatalf("проверка цепочки: %v", err)
	}
	if !v.OK || v.Checked != 3 || v.BrokenID != nil {
		t.Fatalf("целая цепочка должна проходить проверку: %+v", v)
	}

	// Подделка содержимого средней записи (с временным снятием триггера неизменяемости).
	if err := db.Exec("ALTER TABLE audit_log DISABLE TRIGGER trg_audit_log_no_update").Error; err != nil {
		t.Fatal(err)
	}
	var midID int64
	if err := db.Raw("SELECT id FROM audit_log ORDER BY id LIMIT 1 OFFSET 1").Scan(&midID).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Exec("UPDATE audit_log SET reason = 'подделка' WHERE id = ?", midID).Error; err != nil {
		t.Fatal(err)
	}

	v2, err := svc.Verify(ctx)
	if err != nil {
		t.Fatalf("повторная проверка: %v", err)
	}
	if v2.OK || v2.BrokenID == nil || *v2.BrokenID != midID {
		t.Fatalf("подделка должна обнаруживаться на id=%d: %+v", midID, v2)
	}
}
