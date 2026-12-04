// Package inventory — инвентарь центра (CTR-AST-010): реестр единичных активов и их выдача ученику или
// сотруднику с контролем возврата. Модуль включается тарифом (plans.module_inventory): выключен → FORBIDDEN.
package inventory

import (
	"context"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Service реализует операции инвентаря.
type Service struct {
	repo  *Repository
	audit *audit.Recorder
}

// NewService создаёт сервис инвентаря.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec}
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// requireModule возвращает ошибку FORBIDDEN, если модуль инвентаря выключен тарифом центра.
func (s *Service) requireModule(ctx context.Context, tx *gorm.DB, centerID int64) error {
	on, err := s.repo.ModuleEnabled(ctx, tx, centerID)
	if err != nil {
		return err
	}
	if !on {
		return apierr.New(apierr.CodeForbidden, "Модуль инвентаря не подключён тарифом")
	}
	return nil
}

// CreateAsset заводит актив в реестре центра.
func (s *Service) CreateAsset(ctx context.Context, actor audit.Actor, centerID int64, req CreateAssetRequest) (AssetDTO, error) {
	name := strings.TrimSpace(req.Name)
	if name == "" {
		return AssetDTO{}, apierr.Field("Укажите название актива", "name", "Название обязательно")
	}
	var out AssetDTO
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		if err := s.requireModule(ctx, tx, centerID); err != nil {
			return err
		}
		a := &Asset{CenterID: centerID, Name: name, Category: strings.TrimSpace(req.Category), Status: AssetAvailable, CreatedAt: time.Now().UTC()}
		if err := s.repo.CreateAsset(ctx, tx, a); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "asset.created", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"asset": a.ID, "name": name}, Reason: "Добавлен актив",
		}); err != nil {
			return err
		}
		out = assetToDTO(a)
		return nil
	})
	return out, err
}

// ListAssets возвращает активы центра.
func (s *Service) ListAssets(ctx context.Context, centerID int64) ([]AssetDTO, error) {
	if err := s.requireModule(ctx, s.repo.DB(), centerID); err != nil {
		return nil, err
	}
	assets, err := s.repo.ListAssets(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]AssetDTO, 0, len(assets))
	for i := range assets {
		out = append(out, assetToDTO(&assets[i]))
	}
	return out, nil
}

// Issue выдаёт актив держателю (ученику или сотруднику центра). Актив должен быть доступен.
func (s *Service) Issue(ctx context.Context, actor audit.Actor, centerID, assetID int64, req IssueRequest) (IssueDTO, error) {
	if req.HolderKind != HolderStudent && req.HolderKind != HolderStaff {
		return IssueDTO{}, apierr.Field("Держатель — ученик или сотрудник", "holderKind", "student | staff")
	}
	var out IssueDTO
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		if err := s.requireModule(ctx, tx, centerID); err != nil {
			return err
		}
		a, err := s.repo.FindAsset(ctx, tx, centerID, assetID)
		if err != nil {
			return err
		}
		if a.Status != AssetAvailable {
			return apierr.Conflict("Актив уже выдан")
		}
		if ok, err := s.repo.HolderInCenter(ctx, tx, centerID, req.HolderKind, req.HolderID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Держатель не найден в этом центре", "holderId", "Неизвестный держатель")
		}
		iss := &AssetIssue{
			CenterID: centerID, AssetID: a.ID, HolderKind: req.HolderKind, HolderID: req.HolderID,
			Note: strings.TrimSpace(req.Note), Status: IssueActive, IssuedAt: time.Now().UTC(),
		}
		if err := s.repo.CreateIssue(ctx, tx, iss); err != nil {
			return err
		}
		a.Status = AssetIssued
		if err := s.repo.SaveAsset(ctx, tx, a); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "asset.issued", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"asset": a.ID, "issue": iss.ID, "holderKind": req.HolderKind, "holder": req.HolderID}, Reason: "Актив выдан",
		}); err != nil {
			return err
		}
		out = issueToDTO(iss)
		return nil
	})
	return out, err
}

// Return фиксирует возврат актива: выдача закрывается, актив снова доступен.
func (s *Service) Return(ctx context.Context, actor audit.Actor, centerID, issueID int64) (IssueDTO, error) {
	var out IssueDTO
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		if err := s.requireModule(ctx, tx, centerID); err != nil {
			return err
		}
		iss, err := s.repo.FindIssue(ctx, tx, centerID, issueID)
		if err != nil {
			return err
		}
		if iss.Status != IssueActive {
			return apierr.Conflict("Актив уже возвращён")
		}
		now := time.Now().UTC()
		iss.Status = IssueReturned
		iss.ReturnedAt = &now
		if err := s.repo.SaveIssue(ctx, tx, iss); err != nil {
			return err
		}
		a, err := s.repo.FindAsset(ctx, tx, centerID, iss.AssetID)
		if err != nil {
			return err
		}
		a.Status = AssetAvailable
		if err := s.repo.SaveAsset(ctx, tx, a); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "asset.returned", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"asset": a.ID, "issue": iss.ID}, Reason: "Актив возвращён",
		}); err != nil {
			return err
		}
		out = issueToDTO(iss)
		return nil
	})
	return out, err
}

// Outstanding возвращает невозвращённые выдачи центра (контроль возврата).
func (s *Service) Outstanding(ctx context.Context, centerID int64) ([]IssueDTO, error) {
	if err := s.requireModule(ctx, s.repo.DB(), centerID); err != nil {
		return nil, err
	}
	rows, err := s.repo.Outstanding(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]IssueDTO, 0, len(rows))
	for i := range rows {
		out = append(out, issueToDTO(&rows[i]))
	}
	return out, nil
}
