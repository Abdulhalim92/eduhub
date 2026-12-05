// Package overview — дашборд платформы (PLT-DSH-010): KPI и виджет «Требует внимания».
// Собирает агрегаты из centers и moderation через интерфейсы (зависимости внутрь, без циклов).
package overview

import (
	"context"

	"github.com/line/eduhub-backend/internal/modules/centers"
)

// CenterQueues отдаёт агрегаты по центрам (реализует centers.Service).
type CenterQueues interface {
	Queues(ctx context.Context) (centers.Queues, error)
}

// ModerationQueue отдаёт число заявок на модерации (реализует moderation.Service).
type ModerationQueue interface {
	PendingCount(ctx context.Context) (int, error)
}

// Service собирает дашборд из агрегатов модулей.
type Service struct {
	centers    CenterQueues
	moderation ModerationQueue
}

// NewService создаёт сервис дашборда.
func NewService(c CenterQueues, m ModerationQueue) *Service {
	return &Service{centers: c, moderation: m}
}

// Dashboard возвращает KPI и счётчики очередей «Требует внимания».
func (s *Service) Dashboard(ctx context.Context) (DashboardDTO, error) {
	q, err := s.centers.Queues(ctx)
	if err != nil {
		return DashboardDTO{}, err
	}
	pending, err := s.moderation.PendingCount(ctx)
	if err != nil {
		return DashboardDTO{}, err
	}
	return DashboardDTO{
		KPI: KPIDTO{
			Centers:      q.Centers,
			ActiveSubs:   q.ActiveSubs,
			Overdraft:    q.Overdraft,
			SMSRemaining: q.SMSRemaining,
		},
		Attention: AttentionDTO{
			ModerationPending: pending,
			Expiring:          q.Expiring,
			Churn:             q.Churn,
			NearLimit:         q.NearLimit,
			Blocked:           q.Blocked,
			Total:             pending + q.Expiring + q.Churn + q.NearLimit,
		},
	}, nil
}
