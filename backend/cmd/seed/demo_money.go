package main

import (
	"fmt"
	"github.com/line/eduhub-backend/pkg/money"
	"time"
)

var ruMonths = []string{"январь", "февраль", "март", "апрель", "май", "июнь", "июль", "август", "сентябрь", "октябрь", "ноябрь", "декабрь"}

type demoDiscount struct {
	kind    string
	percent int
	amount  int64
}

// buildDiscounts: правила скидок и назначения (одно отозвано, одно правило в архиве).
func (e *demoEnv) buildDiscounts() {
	family := e.id(`INSERT INTO discount_rules (center_id, name, kind, percent, valid_until, status)
		VALUES (?, 'Семейная скидка 10%', 'percent', 10, NULL, 'active') RETURNING id`, demoCenterID)
	large := e.id(`INSERT INTO discount_rules (center_id, name, kind, amount_somoni, valid_until, status)
		VALUES (?, 'Многодетная семья, 50 сомони', 'fixed', 50, ?, 'active') RETURNING id`, demoCenterID, e.now.AddDate(0, 6, 0))
	old := e.id(`INSERT INTO discount_rules (center_id, name, kind, percent, valid_until, status)
		VALUES (?, 'Акция «Начало учебного года» 15%', 'percent', 15, ?, 'archived') RETURNING id`, demoCenterID, e.now.AddDate(0, -2, 0))
	var all []demoStudent
	for _, g := range e.groups {
		if g.Name == demoGroupA || g.Name == demoGroupB {
			all = append(all, g.Students...)
		}
	}
	for i, s := range all {
		switch {
		case i%7 == 2:
			e.exec(`INSERT INTO discount_assignments (center_id, rule_id, student_id, reason) VALUES (?, ?, ?, 'Брат/сестра учатся в центре')`,
				demoCenterID, family, s.ID)
		case i%9 == 4:
			e.exec(`INSERT INTO discount_assignments (center_id, rule_id, student_id, reason) VALUES (?, ?, ?, 'Многодетная семья, справка предоставлена')`,
				demoCenterID, large, s.ID)
		case i == 5:
			e.exec(`INSERT INTO discount_assignments (center_id, rule_id, student_id, reason, status, revoked_at)
				VALUES (?, ?, ?, 'Акция начала учебного года', 'revoked', ?)`, demoCenterID, old, s.ID, e.now.AddDate(0, -1, 0))
		}
	}
}

func (e *demoEnv) activeDiscounts() map[int64]demoDiscount {
	var rows []struct {
		StudentID   int64
		Kind        string
		Percent     int
		AmountDiram money.Somoni
	}
	e.scan(&rows, `SELECT a.student_id, r.kind, r.percent, r.amount_somoni FROM discount_assignments a
		JOIN discount_rules r ON r.id = a.rule_id WHERE a.center_id = ? AND a.status = 'active'`, demoCenterID)
	out := make(map[int64]demoDiscount, len(rows))
	for _, r := range rows {
		out[r.StudentID] = demoDiscount{kind: r.Kind, percent: r.Percent, amount: r.AmountDiram.Dirams()}
	}
	return out
}

func (e *demoEnv) shiftFor(ts time.Time) int64 {
	d := ts.In(tjt)
	key := d.Format("2006-01-02")
	if id, ok := e.shifts[key]; ok {
		return id
	}
	date := time.Date(d.Year(), d.Month(), d.Day(), 0, 0, 0, 0, time.UTC)
	opened := atTime(date, "09:00")
	status := "closed"
	var closed any = atTime(date, "19:00")
	if !date.Before(e.today) {
		status, closed = "open", nil
		if opened.After(e.now) {
			opened = e.now.Add(-time.Hour)
		}
	}
	id := e.id(`INSERT INTO cash_shifts (center_id, cashier_name, opened_at, closed_at, status) VALUES (?, ?, ?, ?, ?) RETURNING id`,
		demoCenterID, e.cashier, opened, closed, status)
	e.shifts[key] = id
	return id
}

func (e *demoEnv) spendPoints(studentID int64, points int) {
	var lots []struct {
		ID        int64
		Remaining int
	}
	e.scan(&lots, `SELECT id, remaining FROM point_lots WHERE student_id = ? AND remaining > 0
		AND (expires_at IS NULL OR expires_at > now()) ORDER BY expires_at, id`, studentID)
	left := points
	for _, l := range lots {
		if left == 0 {
			break
		}
		take := min(l.Remaining, left)
		e.exec("UPDATE point_lots SET remaining = remaining - ? WHERE id = ?", take, l.ID)
		left -= take
	}
	e.exec("UPDATE students SET coin = coin - ?, updated_at = now() WHERE id = ?", points-left, studentID)
}

type payPart struct {
	amount int64
	method string
	dayOff int
}

// buildCharges: начисления за 3 месяца и платежи разными способами, кассовые смены, пара возвратов.
func (e *demoEnv) buildCharges() {
	e.exec("INSERT INTO cash_settings (center_id) VALUES (?) ON CONFLICT (center_id) DO NOTHING", demoCenterID)
	rate := int(e.id("SELECT coin_rate FROM cash_settings WHERE center_id = ?", demoCenterID))
	if rate < 1 {
		rate = 10
	}
	disc := e.activeDiscounts()
	methods := []string{"cash", "cash", "card", "pos", "p2p", "cash"}
	refunds := 0
	for _, mo := range []int{-2, -1, 0} {
		period := monthStart(e.today, mo)
		next := period.AddDate(0, 1, 0)
		for gi, g := range e.groups {
			for si := range g.Students {
				s := g.Students[si]
				if e.err != nil {
					return
				}
				if s.Blocked || !s.Joined.Before(next) {
					continue
				}
				base := g.Price
				var d int64
				if x, ok := disc[s.ID]; ok {
					if x.kind == "percent" {
						d = money.FromDirams(base).Percent(int64(x.percent)).Dirams()
					} else {
						d = min(x.amount, base)
					}
				}
				total := base - d
				h := int((s.ID + int64(mo+3)*3 + int64(gi)) % 10)
				var target int64
				switch mo {
				case -2:
					target = pick(h < 8, total, h == 8, total/2/100*100)
				case -1:
					target = pick(h < 6, total, h < 8, total/2/100*100)
				default:
					target = pick(h < 4, total, h < 6, total/2/100*100)
				}
				refund := mo == -1 && refunds < 3 && s.ID%7 == 3 && target == total
				var parts []payPart
				paid := target
				if refund {
					refunds++
					parts = []payPart{{total, "cash", 3}}
					paid = 0
				} else if target > 0 {
					rest := target
					if s.Coin >= 80 && s.ID%4 == 1 && mo >= -1 {
						parts = append(parts, payPart{int64(80 / rate * 100), "points", 2})
						rest -= int64(80 / rate * 100)
						g.Students[si].Coin -= 80
					}
					m := methods[int((s.ID+int64(mo+3))%int64(len(methods)))]
					if target == total && s.ID%5 == 0 {
						first := rest * 6 / 10 / 100 * 100
						parts = append(parts, payPart{first, m, 2}, payPart{rest - first, "cash", 9})
					} else {
						parts = append(parts, payPart{rest, m, 2 + int(s.ID%18)})
					}
				}
				created := period
				if created.After(e.today) {
					created = e.today
				}
				cid := e.id(`INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, total_somoni, paid_somoni, source, discount_somoni, created_at)
					VALUES (?, ?, ?, ?, ?, ?, ?, 'monthly', ?, ?) ON CONFLICT DO NOTHING RETURNING id`,
					demoCenterID, s.ID, g.ID, period, money.FromDirams(base), money.FromDirams(total), money.FromDirams(paid), money.FromDirams(d), atTime(created, "03:00"))
				if cid == 0 {
					continue
				}
				for _, p := range parts {
					e.payment(cid, s.ID, g, period, p, refund)
				}
			}
		}
	}
}

func pick(c1 bool, v1 int64, c2 bool, v2 int64) int64 {
	switch {
	case c1:
		return v1
	case c2:
		return v2
	}
	return 0
}

func (e *demoEnv) payment(chargeID, studentID int64, g *demoGroup, period time.Time, p payPart, refund bool) {
	day := period.AddDate(0, 0, p.dayOff)
	if day.After(e.today) {
		day = e.today
	}
	ts := atTime(day, "10:00").Add(time.Duration(studentID%8) * time.Hour)
	if ts.After(e.now) {
		ts = e.now.Add(-time.Duration(1+studentID%30) * time.Minute)
	}
	purpose := fmt.Sprintf("Оплата за %s · %s", ruMonths[period.Month()-1], g.Course)
	var shift, txNo, last4, paidAt, refundedAt any
	cashier := ""
	discountCoin := 0
	status, reason := "paid", ""
	switch p.method {
	case "points":
		purpose, discountCoin = "Оплата баллами", 80
	case "cash", "pos", "card", "p2p":
		shift, cashier = e.shiftFor(ts), e.cashier
		if p.method != "cash" {
			paidAt = ts
		}
		e.txSeq++
		switch p.method {
		case "card":
			txNo, last4 = fmt.Sprintf("CARD%08d", e.txSeq), fmt.Sprintf("%04d", 1000+studentID%9000)
		case "p2p":
			txNo = fmt.Sprintf("P2P%08d", e.txSeq)
		}
	}
	if refund {
		status, reason = "refunded", "Ученик перешёл в другую группу, возврат за неиспользованный месяц"
		r := ts.Add(48 * time.Hour)
		if r.After(e.now) {
			r = e.now
		}
		refundedAt = r
	}
	if txNo == nil {
		txNo = ""
	}
	if last4 == nil {
		last4 = ""
	}
	e.exec(`INSERT INTO payments (center_id, student_id, group_id, purpose, amount_somoni, discount_coin, discount_somoni, final_somoni, method,
			lessons, shift_id, status, refund_reason, receipt_no, cashier_name, refunded_at, created_at, tx_no, card_last4, paid_at, charge_id)
		VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?, 0, ?, ?, ?, 'R-' || nextval('receipt_no_seq')::text, ?, ?, ?, ?, ?, ?, ?)`,
		demoCenterID, studentID, g.ID, purpose, money.FromDirams(p.amount), discountCoin, money.FromDirams(p.amount), p.method, shift, status, reason, cashier,
		refundedAt, ts, txNo, last4, paidAt, chargeID)
	if p.method == "points" {
		e.spendPoints(studentID, discountCoin)
	}
}

// buildExpenses: регулярные расходы с материализацией по месяцам и разовые расходы по категориям.
func (e *demoEnv) buildExpenses() {
	rent := e.id(`INSERT INTO recurring_expenses (center_id, category, amount_somoni, note) VALUES (?, 'Аренда', 5000, 'Аренда помещения') RETURNING id`, demoCenterID)
	net := e.id(`INSERT INTO recurring_expenses (center_id, category, amount_somoni, note) VALUES (?, 'Интернет и связь', 300, 'Интернет, тариф «Бизнес»') RETURNING id`, demoCenterID)
	clamp := func(d time.Time) time.Time {
		if d.After(e.today) {
			return e.today
		}
		return d
	}
	for _, mo := range []int{-2, -1, 0} {
		period := monthStart(e.today, mo)
		for _, r := range []struct {
			id     int64
			cat    string
			amount int64
			note   string
		}{{rent, "Аренда", 500000, "Аренда помещения"}, {net, "Интернет и связь", 30000, "Интернет, тариф «Бизнес»"}} {
			e.exec(`INSERT INTO expenses (center_id, category, amount_somoni, note, spent_on, period, recurring_id) VALUES (?, ?, ?, ?, ?, ?, ?)
				ON CONFLICT DO NOTHING`, demoCenterID, r.cat, money.FromDirams(r.amount), r.note, clamp(period.AddDate(0, 0, 4)), period, r.id)
		}
		for i, x := range []struct {
			cat    string
			amount int64
			note   string
		}{
			{"Коммунальные услуги", 38000 + int64(mo+3)*1500, "Электричество и вода"},
			{"Маркетинг", 45000, "Реклама в социальных сетях"},
			{"Канцелярия и материалы", 12000 + int64(mo+3)*800, "Маркеры, бумага, тетради"},
		} {
			e.exec(`INSERT INTO expenses (center_id, category, amount_somoni, note, spent_on) VALUES (?, ?, ?, ?, ?)`,
				demoCenterID, x.cat, money.FromDirams(x.amount), x.note, clamp(period.AddDate(0, 0, 8+i*6)))
		}
		if mo == -1 {
			e.exec(`INSERT INTO expenses (center_id, category, amount_somoni, note, spent_on) VALUES (?, 'Ремонт и обслуживание', 800, 'Ремонт проектора', ?)`,
				demoCenterID, clamp(period.AddDate(0, 0, 14)))
			e.exec(`INSERT INTO expenses (center_id, category, amount_somoni, note, spent_on, status, reversal_reason, reversed_at)
				VALUES (?, 'Ремонт и обслуживание', 800, 'Ремонт проектора (дубль)', ?, 'reversed', 'Счёт внесён дважды', ?)`,
				demoCenterID, clamp(period.AddDate(0, 0, 14)), atTime(clamp(period.AddDate(0, 0, 15)), "12:00"))
		}
	}
}
