package billing

import (
	"context"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// NonPaymentReason — причина отмены счёта на продление при переходе на «Старт» (BR-034).
const NonPaymentReason = "Неоплата подписки"

// CancelRenewalsForNonPayment отменяет открытые счета на продление центра при автоматическом переходе
// на «Старт» (BR-034, BR-044). Вызывается внутри транзакции перехода, которая уже держит
// SELECT … FOR UPDATE по центру. Строки счетов берутся с NOWAIT: если оплата этого счёта идёт прямо
// сейчас (она держит счёт, затем центр), переход откладывается до следующего прогона, а не ждёт
// блокировку — это исключает взаимную блокировку воркера и оплаты. Возвращает id отменённых счетов.
func (s *Service) CancelRenewalsForNonPayment(ctx context.Context, tx *gorm.DB, actor audit.Actor, centerID int64) ([]string, error) {
	var invoices []Invoice
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE", Options: "NOWAIT"}).
		Where("center_id = ? AND kind = ? AND status = ?", centerID, KindRenewal, StatusPending).
		Order("id").Find(&invoices).Error
	if err != nil {
		return nil, fmt.Errorf("billing: открытые счета на продление: %w", err)
	}
	ids := make([]string, 0, len(invoices))
	for i := range invoices {
		inv := &invoices[i]
		inv.Status = StatusCancelled
		if inv.Reason != "" {
			inv.Reason += " · "
		}
		inv.Reason += "Отменён: " + NonPaymentReason
		inv.UpdatedAt = time.Now().UTC()
		if err := s.repo.Save(ctx, tx, inv); err != nil {
			return nil, err
		}
		if err := s.repo.AddEvent(ctx, tx, Event{InvoiceID: inv.ID, Type: "cancelled", ActorName: actor.Name, ActorRole: actor.Role,
			Text: "Счёт отменён: " + NonPaymentReason + "."}); err != nil {
			return nil, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "invoice.cancelled", EntityType: "center", EntityID: itoa(inv.CenterID),
			Before: map[string]any{"status": StatusPending}, After: map[string]any{"status": StatusCancelled},
			Reason: inv.ID + " · " + NonPaymentReason,
		}); err != nil {
			return nil, err
		}
		ids = append(ids, inv.ID)
	}
	return ids, nil
}
