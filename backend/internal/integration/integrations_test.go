package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/integrations"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// TestIntegrationsToggle — пер-центровые тумблеры: по умолчанию выключено, SuperAdmin включает/
// выключает, неизвестный вид отклоняется, переключение пишется в аудит (PLT-CTR-040).
func TestIntegrationsToggle(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	svc := integrations.NewService(integrations.NewRepository(db), audit.New())
	center := makeCenter(t, db, "pro", 0, 0, 0)

	// По умолчанию все выключены.
	m, err := svc.List(ctx, center)
	if err != nil || m["sms"] || m["telegram"] || m["push"] || m["acquiring"] {
		t.Fatalf("по умолчанию все интеграции выключены: %+v / %v", m, err)
	}
	if svc.IsEnabled(ctx, center, "sms") {
		t.Fatal("sms по умолчанию выключен")
	}

	// Включаем sms.
	if _, err := svc.Set(ctx, actor(), center, "sms", true); err != nil {
		t.Fatalf("включение sms: %v", err)
	}
	if !svc.IsEnabled(ctx, center, "sms") {
		t.Fatal("sms должен быть включён")
	}
	// Выключаем обратно.
	if m, err := svc.Set(ctx, actor(), center, "sms", false); err != nil || m["sms"] {
		t.Fatalf("выключение sms: %+v / %v", m, err)
	}

	// Неизвестный вид — VALIDATION.
	if _, err := svc.Set(ctx, actor(), center, "bogus", true); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("неизвестный вид должен давать VALIDATION, got %v", err)
	}
	// Переключения записаны в аудит.
	if auditCount(t, db, "integration.toggled") != 2 {
		t.Fatalf("ожидалось 2 записи аудита integration.toggled, got %d", auditCount(t, db, "integration.toggled"))
	}
}
