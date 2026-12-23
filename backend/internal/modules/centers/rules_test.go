package centers

import (
	"testing"
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

func daysAgo(d int) *time.Time   { t := time.Now().AddDate(0, 0, -d); return &t }
func daysAhead(d int) *time.Time { t := time.Now().AddDate(0, 0, d); return &t }

func baseRow() Row {
	return Row{
		Status: "active", PlanName: "Про", PlanPriceDiram: money.FromSomoni(900),
		LimitStaff: 50, LimitStorageGB: 50, LimitBranches: 10,
		StaffUsed: 10, StorageUsedGB: 10, BranchesUsed: 2,
		LastLoginAt: daysAgo(0), Lessons7d: 40,
	}
}

func TestLoginDaysNeverLogged(t *testing.T) {
	days, never := loginDays(nil)
	if !never || days != 0 {
		t.Fatalf("nil lastLogin → neverLogged, got days=%d never=%v", days, never)
	}
}

func TestIsChurn(t *testing.T) {
	r := baseRow()
	r.LastLoginAt = daysAgo(11)
	if !isChurn(r) {
		t.Fatal("11 дней без входа → отток")
	}
	r.LastLoginAt = daysAgo(10)
	if isChurn(r) {
		t.Fatal("ровно 10 дней — ещё не отток (условие > 10)")
	}
	r.LastLoginAt = nil
	if isChurn(r) {
		t.Fatal("ни разу не входил — не отток")
	}
}

func TestIsExpiring(t *testing.T) {
	r := baseRow()
	r.ExpiresAt = daysAhead(14)
	if !isExpiring(r, expiringWithin) {
		t.Fatal("подписка через 14 дней → истекает")
	}
	r.ExpiresAt = daysAhead(20)
	if isExpiring(r, expiringWithin) {
		t.Fatal("подписка через 20 дней — не истекает")
	}
	r.PlanPriceDiram = 0
	r.ExpiresAt = daysAhead(5)
	if isExpiring(r, expiringWithin) {
		t.Fatal("бесплатный тариф не истекает")
	}
}

func TestNearLimit(t *testing.T) {
	r := baseRow()
	r.StaffUsed = 40 // 40/50 = 80%
	if !nearLimit(r, nearLimitPct) {
		t.Fatal("80% сотрудников → у лимита")
	}
	r.StaffUsed = 39 // 78%
	if nearLimit(r, nearLimitPct) {
		t.Fatal("78% — ещё не у лимита")
	}
	r.Status = "blocked"
	r.StaffUsed = 50
	if nearLimit(r, nearLimitPct) {
		t.Fatal("заблокированный центр не считается у лимита")
	}
}

func TestRiskScoreAt(t *testing.T) {
	now := time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)
	ago := func(d int) *time.Time { t := now.Add(-time.Duration(d) * 24 * time.Hour); return &t }
	ahead := func(d int) *time.Time { t := now.Add(time.Duration(d) * 24 * time.Hour); return &t }
	mk := func(login *time.Time, lessons int, exp *time.Time, price, balance int64) Row {
		r := baseRow()
		r.LastLoginAt, r.Lessons7d, r.ExpiresAt = login, lessons, exp
		r.PlanPriceDiram = money.Somoni(price)
		r.BalanceDiram = money.Somoni(balance)
		return r
	}
	paid := int64(90000)
	tests := []struct {
		name string
		r    Row
		want int
	}{
		{"3 дня — 0", mk(ago(3), 40, nil, paid, 0), 0},
		{"7 дней", mk(ago(7), 40, nil, paid, 0), 14},
		{"14 дней", mk(ago(14), 40, nil, paid, 0), 30},
		{"30 дней", mk(ago(30), 40, nil, paid, 0), 47},
		{"45 дней", mk(ago(45), 40, nil, paid, 0), 52},
		{"0 уроков", mk(ago(3), 0, nil, paid, 0), 20},
		{"3 урока", mk(ago(3), 3, nil, paid, 0), 10},
		{"4 урока", mk(ago(3), 4, nil, paid, 0), 10},
		{"5 уроков", mk(ago(3), 5, nil, paid, 0), 0},
		{"41 урок", mk(ago(3), 41, nil, paid, 0), 0},
		{"просрочена", mk(ago(3), 40, ago(2), paid, 0), 15},
		{"истекает через 6", mk(ago(3), 40, ahead(6), paid, 0), 8},
		{"истекает через 14", mk(ago(3), 40, ahead(14), paid, 0), 8},
		{"истекает через 15", mk(ago(3), 40, ahead(15), paid, 0), 0},
		{"через 46", mk(ago(3), 40, ahead(46), paid, 0), 0},
		{"бесплатный со сроком", mk(ago(3), 40, ago(2), 0, 0), 0},
		{"минус баланс", mk(ago(3), 40, nil, paid, -25000), 5},
		{"плюс баланс", mk(ago(3), 40, nil, paid, 12000), 0},
		{"никогда не входил", mk(nil, 40, nil, paid, 0), 0},
		{"ограничение 100", mk(ago(400), 0, ago(2), paid, -1), 95 + 0},
		{"эталон 92", mk(ago(45), 0, ago(1), paid, -25000), 92},
		{"эталон 68", mk(ago(21), 0, ahead(6), paid, 0), 68},
		{"эталон 59", mk(ago(18), 3, ahead(3), paid, -15000), 59},
		{"эталон 53", mk(ago(16), 0, ahead(46), paid, 12000), 53},
		{"эталон 15", mk(ago(5), 120, ahead(0), paid, 100), 15},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := riskScoreAt(tc.r, now); got != tc.want {
				t.Fatalf("riskScoreAt = %d, ожидалось %d", got, tc.want)
			}
		})
	}
}

func TestRiskScoreCap(t *testing.T) {
	// 55 + 20 + 15 + 5 = 95 — предел без входа; 100 недостижимо, но кэп действует.
	if got := riskScoreAt(Row{Lessons7d: 0}, time.Now()); got > 100 {
		t.Fatalf("оценка %d > 100", got)
	}
}

func TestRiskLevel(t *testing.T) {
	tests := []struct {
		score int
		want  string
	}{{0, "low"}, {34, "low"}, {35, "medium"}, {59, "medium"}, {60, "high"}, {100, "high"}}
	for _, tc := range tests {
		if got := riskLevel(tc.score); got != tc.want {
			t.Fatalf("riskLevel(%d) = %s, ожидалось %s", tc.score, got, tc.want)
		}
	}
}

func TestUsageNearFull(t *testing.T) {
	r := baseRow()
	r.StaffUsed, r.LimitStaff = 40, 50         // 80% → у лимита
	r.StorageUsedGB, r.LimitStorageGB = 50, 50 // 100% → исчерпан
	r.BranchesUsed, r.LimitBranches = 2, 10    // 20% → ни то, ни другое
	byKey := map[string]UsageItem{}
	for _, u := range toDTO(r).Usage {
		byKey[u.Key] = u
	}
	if !byKey["staff"].Near || byKey["staff"].Full {
		t.Fatalf("80%% → near, не full: %+v", byKey["staff"])
	}
	if !byKey["storage"].Full || byKey["storage"].Near {
		t.Fatalf("100%% → full, не near (метки взаимоисключающие): %+v", byKey["storage"])
	}
	if byKey["branches"].Near || byKey["branches"].Full {
		t.Fatalf("20%% → ни near, ни full: %+v", byKey["branches"])
	}
}

func TestSuggestPlan(t *testing.T) {
	plans := []PlanRef{
		{ID: "start", Name: "Старт", PriceDiram: money.FromSomoni(0)},
		{ID: "pro", Name: "Про", PriceDiram: money.FromSomoni(900)},
		{ID: "max", Name: "Макс", PriceDiram: money.FromSomoni(1500)},
	}

	// Центр на «Про» → рекомендован следующий уровень «Макс» с разницей 600 сомони.
	r := baseRow() // PlanPriceDiram = 900
	s := suggestPlan(r, plans)
	if s == nil || s.PlanID != "max" || s.Delta != money.FromSomoni(600) || s.Price != money.FromSomoni(1500) {
		t.Fatalf("ожидался апгрейд на «Макс» (+600), got %+v", s)
	}

	// Центр на самом дорогом тарифе → рекомендации нет.
	r.PlanPriceDiram = money.FromSomoni(1500)
	if s := suggestPlan(r, plans); s != nil {
		t.Fatalf("на самом дорогом тарифе рекомендации быть не должно, got %+v", s)
	}
}

func TestDTOFinanceOverdraft(t *testing.T) {
	r := baseRow()
	r.BalanceDiram = money.FromSomoni(-150)
	dto := toDTO(r)
	// Овердрафт отключён (BR-005): доступно = баланс, отрицательный баланс — статус «overdraft».
	if dto.Available != money.FromSomoni(-150) {
		t.Fatalf("available = %v, ожидалось -150 (баланс; овердрафт отключён, BR-005)", dto.Available)
	}
	if dto.FinanceStatus != "overdraft" {
		t.Fatalf("financeStatus = %s, ожидался overdraft", dto.FinanceStatus)
	}
}
