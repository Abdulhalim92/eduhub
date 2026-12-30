package integration_test

import (
	"context"
	"encoding/json"
	"strconv"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cashier"
)

// Миграция 0059: UP → DOWN → UP на заполненных таблицах; значения переносятся точно (3500 дирам → 35.00).
func TestMoneyPercentDiscountFractionalInJSON(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 350)

	rule, err := svc.CreateRule(ctx, actor(), center, cashier.CreateRuleRequest{Name: "15%", Kind: cashier.DiscountPercent, Percent: 15})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.AssignDiscount(ctx, actor(), center, students[0], cashier.AssignRequest{RuleID: rule.ID, Reason: "скидка 15%"}); err != nil {
		t.Fatal(err)
	}
	period := curPeriod()
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period); err != nil {
		t.Fatal(err)
	}
	list, err := svc.ListCharges(ctx, center, students[0], period)
	if err != nil || len(list) != 1 {
		t.Fatalf("начисления: %+v %v", list, err)
	}
	b, _ := json.Marshal(list[0])
	if !strings.Contains(string(b), `"discount":52.50`) || !strings.Contains(string(b), `"total":297.50`) {
		t.Fatalf("ожидалась скидка 52.50 и итог 297.50: %s", b)
	}
	if list[0].Discount.Dirams() != 5250 {
		t.Fatalf("скидка = %d дирам, ожидалось 5250", list[0].Discount.Dirams())
	}
}

// Сумма с тремя знаками отклоняется как 400 VALIDATION, с двумя — принимается и возвращается как 52.50.
func TestMoneyAPIRejectsThirdDecimal(t *testing.T) {
	e := newTeacherEnv(t)
	tok, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleCenterAdmin, Name: "Админ", Phone: "+992900000002"})
	if err != nil {
		t.Fatal(err)
	}
	path := "/centers/" + strconv.FormatInt(e.center, 10) + "/expenses"
	code, body := e.call(tok, "POST", path, `{"category":"rent","amount":52.505,"note":"аренда"}`)
	if code != 400 || !strings.Contains(body, "VALIDATION") || !strings.Contains(body, `"fields":{"amount":`) {
		t.Fatalf("52.505 должно давать 400 VALIDATION с fields.amount, got %d %s", code, body)
	}
	code, body = e.call(tok, "POST", path, `{"category":"rent","amount":"abc","note":"аренда"}`)
	if code != 400 || !strings.Contains(body, `"fields":{"amount":`) {
		t.Fatalf("нечисло должно давать 400, got %d %s", code, body)
	}
	code, body = e.call(tok, "POST", path, `{"category":"rent","amount":52.5,"note":"аренда"}`)
	if code != 201 && code != 200 {
		t.Fatalf("52.5 должно приниматься, got %d %s", code, body)
	}
	if !strings.Contains(body, `"amount":52.50`) {
		t.Fatalf("ответ должен содержать amount 52.50: %s", body)
	}
}

// Необязательное тело закрытия смены и сверки: пустое тело принимается,
// некорректное — 400 VALIDATION с полем, а не молча «нет значения».
func TestCashierOptionalBodyRejectsInvalid(t *testing.T) {
	e := newTeacherEnv(t)
	tok, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleCenterAdmin, Name: "Админ", Phone: "+992900000002"})
	if err != nil {
		t.Fatal(err)
	}
	base := "/centers/" + strconv.FormatInt(e.center, 10)
	code, body := e.call(tok, "POST", base+"/cash/shifts", `{"cashierName":"Кассир"}`)
	if code != 200 && code != 201 {
		t.Fatalf("открытие смены: %d %s", code, body)
	}
	var sh struct {
		ID int64 `json:"id"`
	}
	if err := json.Unmarshal([]byte(body), &sh); err != nil || sh.ID == 0 {
		t.Fatalf("id смены: %v %s", err, body)
	}
	closePath := base + "/cash/shifts/" + strconv.FormatInt(sh.ID, 10) + "/close"
	code, body = e.call(tok, "POST", closePath, `{"countedCash":10.005}`)
	if code != 400 || !strings.Contains(body, `"fields":{"countedCash":`) {
		t.Fatalf("countedCash 10.005 должно давать 400 с fields.countedCash, got %d %s", code, body)
	}
	code, body = e.call(tok, "POST", closePath, `{"countedCash":`)
	if code != 400 {
		t.Fatalf("обрезанный JSON должен давать 400, got %d %s", code, body)
	}
	code, body = e.call(tok, "POST", base+"/payments/999999/reconcile", `{"selfConfirm":"yes"}`)
	if code != 400 || !strings.Contains(body, `"fields":{"selfConfirm":`) {
		t.Fatalf("selfConfirm строкой должно давать 400 с fields.selfConfirm, got %d %s", code, body)
	}
	code, body = e.call(tok, "POST", closePath, ``)
	if code != 200 {
		t.Fatalf("закрытие без тела должно проходить, got %d %s", code, body)
	}
}
