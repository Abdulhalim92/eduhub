package centers

import (
	"math"
	"time"
)

// Бизнес-правила центров (на проде — на сервере, как указано в api.js).
const (
	churnDays      = 10 // дней без входа, после которых центр в оттоке
	expiringWithin = 14 // дней до конца подписки для признака «истекает»
	nearLimitPct   = 80 // порог «у лимита» (BR-021)
)

// loginDays — сколько дней назад был последний вход (0, если не входил).
func loginDays(lastLoginAt *time.Time) (days int, neverLogged bool) {
	if lastLoginAt == nil {
		return 0, true
	}
	d := int(math.Floor(time.Since(*lastLoginAt).Hours() / 24))
	if d < 0 {
		d = 0
	}
	return d, false
}

// expiresInDays — сколько дней до конца подписки (nil, если не истекает).
func expiresInDays(expiresAt *time.Time) *int {
	if expiresAt == nil {
		return nil
	}
	d := int(math.Ceil(time.Until(*expiresAt).Hours() / 24))
	return &d
}

func isActive(r Row) bool { return r.Status == "active" }

// isExpiring: активный платный центр с подпиской, истекающей в пределах within дней.
func isExpiring(r Row, within int) bool {
	if !isActive(r) || r.PlanPriceDiram == 0 || r.ExpiresAt == nil {
		return false
	}
	ed := expiresInDays(r.ExpiresAt)
	return ed != nil && *ed <= within
}

// isChurn: активный центр, который входил, но не заходил больше churnDays дней.
func isChurn(r Row) bool {
	days, never := loginDays(r.LastLoginAt)
	return isActive(r) && !never && days > churnDays
}

// Оценка риска оттока (BR-045): веса и пороги.
const (
	riskLoginMax        = 55.0 // предел вклада «дни без входа»
	riskLoginGraceDays  = 3    // до этого числа дней вклад 0
	riskLoginTauDays    = 14.0 // постоянная времени экспоненты
	riskNoLessons       = 20   // 0 занятий за 7 дней
	riskFewLessons      = 10   // 1..4 занятия за 7 дней
	riskFewLessonsMax   = 4
	riskSubExpired      = 15 // подписка платного тарифа просрочена
	riskSubExpiring     = 8  // истекает в ближайшие expiringWithin дней
	riskNegativeBalance = 5
	riskScoreMax        = 100
	riskHighFrom        = 60
	riskMediumFrom      = 35
)

// riskScore — оценка риска оттока (0..100) на текущий момент.
func riskScore(r Row) int { return riskScoreAt(r, time.Now()) }

// riskScoreAt — чистая формула BR-045 на момент now.
// Центр без входа: дни без входа = 0 (как в loginDays), вклад 0.
func riskScoreAt(r Row, now time.Time) int {
	days := 0
	if r.LastLoginAt != nil {
		days = int(math.Floor(now.Sub(*r.LastLoginAt).Hours() / 24))
		if days < 0 {
			days = 0
		}
	}
	s := 0
	if days > riskLoginGraceDays {
		s += int(math.Round(riskLoginMax * (1 - math.Exp(-float64(days-riskLoginGraceDays)/riskLoginTauDays))))
	}
	switch {
	case r.Lessons7d == 0:
		s += riskNoLessons
	case r.Lessons7d <= riskFewLessonsMax:
		s += riskFewLessons
	}
	if r.PlanPriceDiram > 0 && r.ExpiresAt != nil {
		left := int(math.Ceil(r.ExpiresAt.Sub(now).Hours() / 24))
		switch {
		case left < 0:
			s += riskSubExpired
		case left <= expiringWithin:
			s += riskSubExpiring
		}
	}
	if r.BalanceDiram < 0 {
		s += riskNegativeBalance
	}
	if s > riskScoreMax {
		s = riskScoreMax
	}
	return s
}

func riskLevel(score int) string {
	switch {
	case score >= riskHighFrom:
		return "high"
	case score >= riskMediumFrom:
		return "medium"
	default:
		return "low"
	}
}

func pct(used, limit int) int {
	if limit == 0 {
		return 0
	}
	return int(math.Round(float64(used) / float64(limit) * 100))
}

// nearLimit: активный центр, где любой из трёх лимитов заполнен на >= threshold%.
func nearLimit(r Row, threshold int) bool {
	if !isActive(r) {
		return false
	}
	return pct(r.StaffUsed, r.LimitStaff) >= threshold ||
		pct(r.StorageUsedGB, r.LimitStorageGB) >= threshold ||
		pct(r.BranchesUsed, r.LimitBranches) >= threshold
}
