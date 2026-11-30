package cashier

import (
	"context"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
)

// Виды сигналов подозрительной активности (SYS-AUD-040).
const (
	AlertLargeReversal    = "large_reversal"
	AlertShiftDiscrepancy = "shift_discrepancy"
)

// raiseAlert пишет сигнал security.alert в журнал (SYS-AUD-040). Доставка владельцу — шаг 4.5.
func (s *Service) raiseAlert(ctx context.Context, tx *gorm.DB, actor audit.Actor, center *CenterInfo, kind string, detail map[string]any) error {
	after := map[string]any{"kind": kind}
	for k, v := range detail {
		after[k] = v
	}
	return s.audit.Log(ctx, tx, audit.Event{
		Actor: actor, Action: "security.alert", EntityType: "center", EntityID: itoa(center.ID), EntityName: center.Name,
		After: after, Reason: "Сигнал подозрительной активности: " + kind,
	})
}
