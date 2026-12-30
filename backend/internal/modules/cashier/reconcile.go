package cashier

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Reconcile отмечает платёж как сверенный (CTR-FIN-070). Сверка — отдельное измерение поверх статуса:
// статус платежа не меняется. Правило самосверки (BR-040): платёж, который сверяющий сам же и принял,
// сверяется только при selfConfirm и помечается selfReconciled. Сторнированный платёж сверить нельзя.
// Повтор идемпотентен: уже сверенный платёж возвращается без изменений и без новой записи аудита.
func (s *Service) Reconcile(ctx context.Context, actor audit.Actor, centerID, paymentID int64, selfConfirm bool) (PaymentDTO, error) {
	var out PaymentDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		p, err := s.repo.FindPayment(ctx, tx, centerID, access.BranchFilter(ctx), paymentID)
		if err != nil {
			return err
		}
		if p.Status == PayRefunded {
			return apierr.Conflict("Сторнированный платёж нельзя сверить")
		}
		// Идемпотентность: уже сверен — возвращаем как есть.
		if p.ReconciledAt != nil {
			out = paymentToDTO(p)
			return nil
		}

		isOwn := p.RecordedBy != nil && actor.UID != 0 && *p.RecordedBy == actor.UID
		if isOwn && !selfConfirm {
			return apierr.New(apierr.CodeSelfReconcile, "Это ваш платёж: подтвердите самосверку")
		}

		now := time.Now().UTC()
		p.ReconciledAt = &now
		p.ReconciledBy = actorUID(actor)
		p.SelfReconciled = isOwn
		if err := s.repo.SavePayment(ctx, tx, p); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "payment.reconciled", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"payment": p.ID, "receipt": p.ReceiptNo, "selfReconciled": isOwn},
			Reason: "Сверка платежа",
		}); err != nil {
			return err
		}
		out = paymentToDTO(p)
		return nil
	})
	return out, err
}
