package cashier

import (
	"context"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"gorm.io/gorm"
)

// autoRule — активное групповое автоправило баллов. Таблицу coin_rules ведёт cabinet; читаем сырым SQL
// (одна БД), чтобы не импортировать cabinet.
type autoRule struct {
	ID        int64  `gorm:"column:id"`
	Name      string `gorm:"column:name"`
	Threshold int    `gorm:"column:threshold"`
	Coin      int    `gorm:"column:coin"`
}

// activeGroupCoinRules возвращает активные автоправила области «группа» центра (CTR-CIN-010, Q-019).
func (r *Repository) activeGroupCoinRules(ctx context.Context, centerID int64) ([]autoRule, error) {
	var out []autoRule
	err := r.db.WithContext(ctx).Table("coin_rules").
		Select("id, name, threshold, coin").
		Where("center_id = ? AND active = TRUE AND scope = ?", centerID, "group").
		Order("id").Scan(&out).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: active group coin rules: %w", err)
	}
	return out, nil
}

// studentsMeetingTestAvg возвращает id активных учеников центра (состоящих в группе), чей средний
// score_pct сданных за период [from, to) тестов своей группы не ниже threshold (CTR-CIN-010, Q-019).
func (r *Repository) studentsMeetingTestAvg(ctx context.Context, centerID int64, from, to time.Time, threshold int) ([]int64, error) {
	var ids []int64
	err := r.db.WithContext(ctx).
		Table("students s").
		Joins("JOIN test_submissions ts ON ts.student_id = s.id").
		Joins("JOIN tests t ON t.id = ts.test_id AND t.group_id = s.group_id").
		Where("s.center_id = ? AND s.status = ? AND s.group_id IS NOT NULL AND ts.graded_at >= ? AND ts.graded_at < ?",
			centerID, "active", from, to).
		Group("s.id").
		Having("AVG(ts.score_pct) >= ?", threshold).
		Pluck("s.id", &ids).Error
	if err != nil {
		return nil, fmt.Errorf("cashier: students meeting test avg: %w", err)
	}
	return ids, nil
}

// insertCoinRuleGrant фиксирует факт начисления по правилу (идемпотентность: UNIQUE(rule,student,period)).
// Возвращает true, если строка вставлена (в этом периоде ещё не начисляли).
func (r *Repository) insertCoinRuleGrant(ctx context.Context, tx *gorm.DB, centerID, ruleID, studentID int64, period string, coin int) (bool, error) {
	res := tx.WithContext(ctx).Exec(
		`INSERT INTO coin_rule_grants (center_id, rule_id, student_id, period, coin)
		 VALUES (?, ?, ?, ?, ?) ON CONFLICT (rule_id, student_id, period) DO NOTHING`,
		centerID, ruleID, studentID, period, coin)
	if res.Error != nil {
		return false, fmt.Errorf("cashier: insert coin rule grant: %w", res.Error)
	}
	return res.RowsAffected == 1, nil
}

// RunAutoCoinRules исполняет активные автоправила баллов области «группа» за текущий месяц (CTR-CIN-010,
// Q-019): ученику, чей средний балл за тесты месяца не ниже порога правила, один раз за месяц начисляется
// награда. Идемпотентно (coin_rule_grants). Вызывается планировщиком ночью. Возвращает число начислений.
func (s *Service) RunAutoCoinRules(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error) {
	period := now.Format("2006-01")
	from := time.Date(now.Year(), now.Month(), 1, 0, 0, 0, 0, time.UTC)
	to := from.AddDate(0, 1, 0)

	rules, err := s.repo.activeGroupCoinRules(ctx, centerID)
	if err != nil {
		return 0, err
	}
	granted := 0
	for _, rule := range rules {
		ids, err := s.repo.studentsMeetingTestAvg(ctx, centerID, from, to, rule.Threshold)
		if err != nil {
			return granted, err
		}
		for _, sid := range ids {
			did := false
			if err := s.db.Transaction(func(tx *gorm.DB) error {
				inserted, err := s.repo.insertCoinRuleGrant(ctx, tx, centerID, rule.ID, sid, period, rule.Coin)
				if err != nil {
					return err
				}
				if !inserted {
					return nil // награда за этот период уже начислена
				}
				if _, err := s.GrantPoints(ctx, tx, centerID, sid, rule.Coin, "coin_rule", "Автоправило: "+rule.Name); err != nil {
					return err
				}
				did = true
				return nil
			}); err != nil {
				return granted, err
			}
			if did {
				granted++
			}
		}
	}
	if granted > 0 {
		if err := s.db.Transaction(func(tx *gorm.DB) error {
			return s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "coin.auto_granted", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"granted": granted, "period": period}, Reason: "Ночное начисление по автоправилам баллов",
			})
		}); err != nil {
			return granted, err
		}
	}
	return granted, nil
}
