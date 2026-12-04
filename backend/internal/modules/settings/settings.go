// Package settings — настройки платформы (ключ-значение) с allow-list допустимых ключей (security.md).
// Состав настроек — допущение (Q-037); значения хранятся, но в поведение модулей пока не вшиваются.
package settings

import (
	"context"
	"sort"
	"strconv"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// definition — описание известной настройки: подпись, значение по умолчанию и валидатор ввода.
type definition struct {
	Label    string
	Default  string
	validate func(string) *apierr.Error
}

// registry — allow-list настроек платформы. Неизвестный ключ в запросе отклоняется (NOT_FOUND).
var registry = map[string]definition{
	"child_self_login_age": {
		Label:    "Возраст самостоятельного входа ребёнка",
		Default:  "14",
		validate: validateAge,
	},
}

func validateAge(v string) *apierr.Error {
	n, err := strconv.Atoi(v)
	if err != nil || n < 5 || n > 18 {
		return apierr.Field("Возраст — целое число от 5 до 18", "value", "От 5 до 18")
	}
	return nil
}

// Item — настройка для ответа: текущее значение и значение по умолчанию.
type Item struct {
	Key     string `json:"key"`
	Label   string `json:"label"`
	Value   string `json:"value"`
	Default string `json:"default"`
}

// ListResponse — все известные настройки платформы.
type ListResponse struct {
	Items []Item `json:"items"`
}

// SetRequest — тело PUT /settings/{key}.
type SetRequest struct {
	Value string `json:"value"`
}

// Service читает и изменяет настройки платформы.
type Service struct {
	repo  *Repository
	audit *audit.Recorder
}

// NewService создаёт сервис настроек.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec}
}

// List возвращает все известные настройки (хранимое значение поверх значения по умолчанию).
func (s *Service) List(ctx context.Context) (ListResponse, error) {
	stored, err := s.repo.All(ctx)
	if err != nil {
		return ListResponse{}, err
	}
	items := make([]Item, 0, len(registry))
	for key, def := range registry {
		value := def.Default
		if v, ok := stored[key]; ok {
			value = v
		}
		items = append(items, Item{Key: key, Label: def.Label, Value: value, Default: def.Default})
	}
	sort.Slice(items, func(a, b int) bool { return items[a].Key < items[b].Key })
	return ListResponse{Items: items}, nil
}

// Set изменяет одну настройку платформы (неизвестный ключ — NOT_FOUND, некорректное значение — VALIDATION).
func (s *Service) Set(ctx context.Context, actor audit.Actor, key, value string) (Item, error) {
	def, ok := registry[key]
	if !ok {
		return Item{}, apierr.NotFound("Неизвестная настройка")
	}
	if aerr := def.validate(value); aerr != nil {
		return Item{}, aerr
	}
	before, found, err := s.repo.Value(ctx, key)
	if err != nil {
		return Item{}, err
	}
	if !found {
		before = def.Default
	}
	err = s.repo.DB().Transaction(func(tx *gorm.DB) error {
		if err := s.repo.UpsertTx(ctx, tx, key, value); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "settings.updated", EntityType: "setting", EntityID: key, EntityName: def.Label,
			Before: map[string]any{"value": before}, After: map[string]any{"value": value},
			Reason: "Изменение настройки платформы",
		})
	})
	if err != nil {
		return Item{}, err
	}
	return Item{Key: key, Label: def.Label, Value: value, Default: def.Default}, nil
}
