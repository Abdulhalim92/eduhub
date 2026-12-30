// Package branches — филиал как запись центра (CTR-ORG-010, BR-044): «найти или создать» по названию.
package branches

import (
	"context"
	"fmt"
	"strings"

	"gorm.io/gorm"
)

const insertSQL = `INSERT INTO branches (center_id, name, is_main)
VALUES (?, ?, ? AND NOT EXISTS (SELECT 1 FROM branches WHERE center_id = ? AND is_main))
ON CONFLICT DO NOTHING`

// EnsureID возвращает id филиала центра по lower(trim(name)); при отсутствии создаёт его
// (первый филиал центра становится главным). Пустое название — nil без ошибки.
// Вызывать внутри транзакции операции, которая пишет название филиала.
func EnsureID(ctx context.Context, tx *gorm.DB, centerID int64, name string) (*int64, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return nil, nil
	}
	db := tx.WithContext(ctx)
	// Вторая попытка: параллельная транзакция могла занять главный слот или то же имя.
	for _, wantMain := range []bool{true, false} {
		if id, ok, err := find(db, centerID, name); err != nil {
			return nil, err
		} else if ok {
			return &id, nil
		}
		if err := db.Exec(insertSQL, centerID, name, wantMain, centerID).Error; err != nil {
			return nil, fmt.Errorf("branches: create: %w", err)
		}
	}
	id, ok, err := find(db, centerID, name)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, fmt.Errorf("branches: ensure %d: филиал не найден после создания", centerID)
	}
	return &id, nil
}

func find(db *gorm.DB, centerID int64, name string) (int64, bool, error) {
	var ids []int64
	if err := db.Raw("SELECT id FROM branches WHERE center_id = ? AND lower(name) = lower(?) LIMIT 1", centerID, name).Scan(&ids).Error; err != nil {
		return 0, false, fmt.Errorf("branches: find: %w", err)
	}
	if len(ids) == 0 {
		return 0, false, nil
	}
	return ids[0], true, nil
}

// Name возвращает название филиала по id; nil или неизвестный id — пустая строка.
func Name(ctx context.Context, tx *gorm.DB, id *int64) (string, error) {
	if id == nil {
		return "", nil
	}
	var names []string
	if err := tx.WithContext(ctx).Raw("SELECT name FROM branches WHERE id = ?", *id).Scan(&names).Error; err != nil {
		return "", fmt.Errorf("branches: name: %w", err)
	}
	if len(names) == 0 {
		return "", nil
	}
	return names[0], nil
}

// NameSQL — выражение названия филиала по столбцу branch_id таблицы alias (для SELECT ... AS branch).
func NameSQL(alias string) string {
	return "COALESCE((SELECT bn.name FROM branches bn WHERE bn.id = " + alias + ".branch_id), '')"
}
