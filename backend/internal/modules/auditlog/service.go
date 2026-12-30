package auditlog

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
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

// CenterList — журнал аудита своего центра для владельца (BR-060): действия сотрудников центра и записи
// платформы о центре (тариф, модерация, режим поддержки). Фильтры: действие, исполнитель, период.
func (s *Service) CenterList(ctx context.Context, centerID int64, q CenterQuery) (CenterListResponse, error) {
	f := Filter{CenterID: centerID, Action: q.Action, Actor: strings.TrimSpace(q.Actor)}
	fields := map[string]string{}
	if q.From != "" {
		d, err := time.ParseInLocation("2006-01-02", q.From, clock.Dushanbe())
		if err != nil {
			fields["from"] = "Дата в формате ГГГГ-ММ-ДД"
		} else {
			f.Since = &d
		}
	}
	if q.To != "" {
		d, err := time.ParseInLocation("2006-01-02", q.To, clock.Dushanbe())
		if err != nil {
			fields["to"] = "Дата в формате ГГГГ-ММ-ДД"
		} else {
			until := d.AddDate(0, 0, 1)
			f.Until = &until
		}
	}
	if len(fields) == 0 && f.Since != nil && f.Until != nil && !f.Since.Before(*f.Until) {
		fields["to"] = "Конец периода раньше начала"
	}
	if len(fields) > 0 {
		return CenterListResponse{}, apierr.Validation("Проверьте период", fields)
	}
	rows, total, err := s.repo.List(ctx, f, q.PageSize, (q.Page-1)*q.PageSize)
	if err != nil {
		return CenterListResponse{}, err
	}
	actions, err := s.repo.CenterActions(ctx, centerID)
	if err != nil {
		return CenterListResponse{}, err
	}
	items := make([]EntryDTO, 0, len(rows))
	for i := range rows {
		items = append(items, toDTO(rows[i]))
	}
	return CenterListResponse{Items: items, Total: total, Page: q.Page, PageSize: q.PageSize, Actions: actions}, nil
}
