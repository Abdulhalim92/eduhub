package auditlog

import (
	"context"
	"strings"
	"time"
)

// Service выдаёт журнал аудита платформы с поиском и фильтрами (PLT-AUD-010/020).
type Service struct {
	repo  *Repository
	clock func() time.Time
}

// NewService создаёт сервис чтения журнала.
func NewService(repo *Repository) *Service {
	return &Service{repo: repo, clock: func() time.Time { return time.Now().UTC() }}
}

// List возвращает страницу журнала, счётчики и список действий.
func (s *Service) List(ctx context.Context, q ListQuery) (ListResponse, error) {
	f := Filter{
		Q:          strings.TrimSpace(q.Q),
		Action:     q.Action,
		EntityType: q.EntityType,
	}
	if q.Days > 0 {
		since := s.clock().AddDate(0, 0, -q.Days)
		f.Since = &since
	}

	offset := (q.Page - 1) * q.PageSize
	rows, total, err := s.repo.List(ctx, f, q.PageSize, offset)
	if err != nil {
		return ListResponse{}, err
	}
	allTotal, err := s.repo.AllTotal(ctx)
	if err != nil {
		return ListResponse{}, err
	}
	actions, err := s.repo.DistinctActions(ctx)
	if err != nil {
		return ListResponse{}, err
	}

	items := make([]EntryDTO, 0, len(rows))
	for i := range rows {
		items = append(items, toDTO(rows[i]))
	}
	return ListResponse{
		Items:    items,
		Total:    total,
		AllTotal: allTotal,
		Page:     q.Page,
		PageSize: q.PageSize,
		Actions:  actions,
	}, nil
}

// Verify проверяет тампер-эвидентную хеш-цепочку журнала (POST /audit/verify, SYS-AUD).
func (s *Service) Verify(ctx context.Context) (VerifyResult, error) {
	row, err := s.repo.Verify(ctx)
	if err != nil {
		return VerifyResult{}, err
	}
	return VerifyResult(row), nil
}

func toDTO(r Row) EntryDTO {
	return EntryDTO{
		ID:     r.ID,
		At:     r.At,
		Actor:  ActorDTO{Name: r.ActorName, Role: r.ActorRole},
		IP:     r.IP,
		Device: r.Device,
		Action: r.Action,
		Entity: EntityDTO{Type: r.EntityType, ID: r.EntityID, Name: r.EntityName},
		Before: r.Before,
		After:  r.After,
		Reason: r.Reason,
	}
}
