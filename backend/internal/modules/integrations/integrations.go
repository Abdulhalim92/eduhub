// Package integrations — пер-центровые тумблеры интеграций (PLT-CTR-040). Платформа (SuperAdmin)
// включает/выключает интеграцию для каждого центра; креды шлюзов живут в конфиге окружения.
// Отправители (SMS/Telegram/Push) и приём эквайринга спрашивают IsEnabled перед действием.
package integrations

import (
	"context"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Виды интеграций, управляемые пер-центрово.
const (
	KindSMS       = "sms"
	KindTelegram  = "telegram"
	KindPush      = "push"
	KindAcquiring = "acquiring"
)

// Kinds — полный список известных видов (порядок для вывода в админке).
var Kinds = []string{KindSMS, KindTelegram, KindPush, KindAcquiring}

func known(kind string) bool {
	for _, k := range Kinds {
		if k == kind {
			return true
		}
	}
	return false
}

// CenterIntegration — строка тумблера (center_id, kind) → enabled.
type CenterIntegration struct {
	CenterID  int64     `gorm:"column:center_id;primaryKey"`
	Kind      string    `gorm:"column:kind;primaryKey"`
	Enabled   bool      `gorm:"column:enabled"`
	UpdatedAt time.Time `gorm:"column:updated_at"`
}

// TableName задаёт имя таблицы для GORM.
func (CenterIntegration) TableName() string { return "center_integrations" }

// Repository — доступ к тумблерам интеграций.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение.
func (r *Repository) DB() *gorm.DB { return r.db }

// Enabled сообщает, включена ли интеграция у центра (нет строки = выключено).
func (r *Repository) Enabled(ctx context.Context, centerID int64, kind string) (bool, error) {
	var row CenterIntegration
	res := r.db.WithContext(ctx).Where("center_id = ? AND kind = ?", centerID, kind).Limit(1).Find(&row)
	if res.Error != nil {
		return false, res.Error
	}
	return res.RowsAffected > 0 && row.Enabled, nil
}

// Map возвращает состояние всех видов для центра (нет строки = выключено).
func (r *Repository) Map(ctx context.Context, centerID int64) (map[string]bool, error) {
	var rows []CenterIntegration
	if err := r.db.WithContext(ctx).Where("center_id = ?", centerID).Find(&rows).Error; err != nil {
		return nil, err
	}
	out := map[string]bool{}
	for _, k := range Kinds {
		out[k] = false
	}
	for _, row := range rows {
		out[row.Kind] = row.Enabled
	}
	return out, nil
}

// Set вставляет/обновляет тумблер (upsert по центру и виду).
func (r *Repository) Set(ctx context.Context, tx *gorm.DB, centerID int64, kind string, enabled bool) error {
	ci := CenterIntegration{CenterID: centerID, Kind: kind, Enabled: enabled, UpdatedAt: time.Now().UTC()}
	return tx.WithContext(ctx).Save(&ci).Error
}

// Service — чтение и правка тумблеров с аудитом.
type Service struct {
	repo  *Repository
	audit *audit.Recorder
}

// NewService создаёт сервис тумблеров.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec}
}

// IsEnabled — быстрый чек для отправителей (ошибку трактуем как «выключено», чтобы не слать вслепую).
func (s *Service) IsEnabled(ctx context.Context, centerID int64, kind string) bool {
	ok, err := s.repo.Enabled(ctx, centerID, kind)
	return err == nil && ok
}

// List возвращает состояние всех интеграций центра.
func (s *Service) List(ctx context.Context, centerID int64) (map[string]bool, error) {
	return s.repo.Map(ctx, centerID)
}

// SetRequest — тело переключения интеграции.
type SetRequest struct {
	Enabled bool `json:"enabled"`
}

// Set включает/выключает интеграцию центра (SuperAdmin), пишет в аудит.
func (s *Service) Set(ctx context.Context, actor audit.Actor, centerID int64, kind string, enabled bool) (map[string]bool, error) {
	if !known(kind) {
		return nil, apierr.Field("Неизвестная интеграция", "kind", "sms | telegram | push | acquiring")
	}
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.repo.Set(ctx, tx, centerID, kind, enabled); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "integration.toggled", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"kind": kind, "enabled": enabled}, Reason: "Переключение интеграции центра",
		})
	})
	if err != nil {
		return nil, err
	}
	return s.repo.Map(ctx, centerID)
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }
