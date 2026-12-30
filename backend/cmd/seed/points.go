// Партии баллов учеников (сроки сгорания, BR-030).

package main

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"gorm.io/gorm"
)

type lotGap struct {
	ID       int64
	Coin     int
	JoinedAt time.Time
	Active   int
}

// seedPointLots приводит point_lots (источник истины, BR-030) в соответствие с кэшем students.coin:
// ученику, у которого coin больше суммы remaining активных лотов, создаётся лот на разницу.
// Кэш coin не меняется. Идемпотентен; одна транзакция на центр.
// granted_at = joined_at (now, если пуст или в будущем); expires_at = granted_at + coin_ttl_days
// (по умолчанию 180). Если срок уже в прошлом, expires_at = now + ttl, чтобы демо-баллы не сгорели сразу.
func seedPointLots(ctx context.Context, db *gorm.DB) error {
	var centerIDs []int64
	if err := db.WithContext(ctx).Table("students").Where("coin > 0").Distinct().Order("center_id").Pluck("center_id", &centerIDs).Error; err != nil {
		return fmt.Errorf("seed lots: центры: %w", err)
	}
	now := time.Now().UTC()
	created := 0
	for _, cid := range centerIDs {
		err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
			ttl := 180
			var ttls []int
			if err := tx.Table("cash_settings").Where("center_id = ?", cid).Pluck("coin_ttl_days", &ttls).Error; err != nil {
				return err
			}
			if len(ttls) > 0 && ttls[0] > 0 {
				ttl = ttls[0]
			}
			var gaps []lotGap
			err := tx.Raw(`SELECT s.id, s.coin, s.joined_at,
					COALESCE(SUM(l.remaining) FILTER (WHERE l.expires_at IS NULL OR l.expires_at > ?), 0) AS active
				FROM students s LEFT JOIN point_lots l ON l.student_id = s.id
				WHERE s.center_id = ? AND s.coin > 0
				GROUP BY s.id, s.coin, s.joined_at
				HAVING s.coin > COALESCE(SUM(l.remaining) FILTER (WHERE l.expires_at IS NULL OR l.expires_at > ?), 0)
				ORDER BY s.id`, now, cid, now).Scan(&gaps).Error
			if err != nil {
				return err
			}
			for _, g := range gaps {
				granted := g.JoinedAt.UTC()
				if granted.IsZero() || granted.After(now) {
					granted = now
				}
				expires := granted.AddDate(0, 0, ttl)
				if !expires.After(now) {
					expires = now.AddDate(0, 0, ttl)
				}
				diff := g.Coin - g.Active
				if err := tx.Exec(`INSERT INTO point_lots (center_id, student_id, amount, remaining, granted_at, expires_at, source)
					VALUES (?, ?, ?, ?, ?, ?, 'seed')`, cid, g.ID, diff, diff, granted, expires).Error; err != nil {
					return err
				}
				created++
			}
			return nil
		})
		if err != nil {
			return fmt.Errorf("seed lots: центр %d: %w", cid, err)
		}
	}
	slog.Info("point lots seeded", "created", created)
	return nil
}
