package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// B14 (CTR-PAY-040, CTR-PAY-030, BR-054, Q-054): способ получения зарплаты, реквизиты маской, подтверждение
// выплаты (номер транзакции или расписка), частичные выплаты и статус месяца, справка о доходе.

type b14Env struct {
	*teacherEnv
	cash *cashier.Service
}

func newB14Env(t *testing.T) *b14Env {
	t.Helper()
	e := &b14Env{teacherEnv: newTeacherEnv(t)}
	e.cash = newCashier(e.db)
	e.cash.SetSecretKey(make([]byte, 32))
	mustExecSQL(t, e.db, `INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, amount_somoni, scheme_type, at)
		VALUES (?, ?, ?, 300, 'fixed', '2026-03-10T10:00:00Z')`, e.center, e.tid, e.lesson)
	return e
}

func (e *b14Env) pay(req cashier.PayoutRequest, key string) (cashier.SalaryPayoutDTO, error) {
	req.TeacherID, req.Period = e.tid, "2026-03"
	return e.cash.MarkSalaryPayout(context.Background(), actor(), e.center, req, key)
}

func amt(v int64) *money.Somoni { s := money.FromSomoni(v); return &s }

func TestBR054_RequisitesMaskedAndEncrypted(t *testing.T) {
	e := newB14Env(t)
	ctx := context.Background()
	m, err := e.cash.SetPayoutMethod(ctx, actor(), e.center, e.tid, cashier.PayoutMethodRequest{Method: cashier.PayoutCard, Requisites: "4111 1111 1111 1234"})
	if err != nil || m.Mask != "1234" || m.Method != cashier.PayoutCard {
		t.Fatalf("способ получения: %+v %v", m, err)
	}
	var enc []byte
	if err := e.db.Raw(`SELECT requisites_enc FROM staff_payout_methods WHERE staff_id = ?`, e.tid).Row().Scan(&enc); err != nil {
		t.Fatal(err)
	}
	if len(enc) == 0 || strings.Contains(string(enc), "4111") {
		t.Fatal("реквизиты хранятся зашифрованными")
	}
	mine, err := e.cash.MyPayoutMethod(ctx, e.center, e.tid)
	if err != nil || mine.Mask != "1234" {
		t.Fatalf("преподаватель видит маску: %+v %v", mine, err)
	}
	full, err := e.cash.OwnerPayoutRequisites(ctx, actor(), e.center, e.tid)
	if err != nil || full.Requisites != "4111 1111 1111 1234" {
		t.Fatalf("владелец видит полностью: %+v %v", full, err)
	}
	_, err = e.cash.SetPayoutMethod(ctx, actor(), e.center, e.tid, cashier.PayoutMethodRequest{Method: cashier.PayoutCard})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["requisites"] == "" {
		t.Fatalf("карта без реквизитов: %v", err)
	}
	if m, err := e.cash.SetPayoutMethod(ctx, actor(), e.center, e.tid, cashier.PayoutMethodRequest{Method: cashier.PayoutCash}); err != nil || m.Mask != "" {
		t.Fatalf("наличные в центре — без реквизитов: %+v %v", m, err)
	}
}

func TestBR054_ConfirmationRequired(t *testing.T) {
	e := newB14Env(t)
	_, err := e.pay(cashier.PayoutRequest{Method: cashier.PayoutCard}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["txNo"] == "" {
		t.Fatalf("безналичная без номера транзакции: %v", err)
	}
	_, err = e.pay(cashier.PayoutRequest{Method: cashier.PayoutCash}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["receiptNote"] == "" {
		t.Fatalf("наличные без расписки: %v", err)
	}
	_, err = e.pay(cashier.PayoutRequest{Method: "crypto", TxNo: "x"}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["method"] == "" {
		t.Fatalf("неизвестный способ: %v", err)
	}
}

func TestCTRPAY040_PartialPayoutsStatus(t *testing.T) {
	e := newB14Env(t)
	ctx := context.Background()
	if _, err := e.pay(cashier.PayoutRequest{Amount: amt(100), Method: cashier.PayoutCash, ReceiptNote: "Расписка №1"}, ""); err != nil {
		t.Fatalf("частичная выплата: %v", err)
	}
	months, err := e.cash.TeacherSalaryMonths(ctx, e.center, e.tid, "2026-03", "2026-03")
	if err != nil || len(months) != 1 || months[0].Status != cashier.MonthPartial || months[0].Paid != money.FromSomoni(100) {
		t.Fatalf("статус «Частично»: %+v %v", months, err)
	}
	_, err = e.pay(cashier.PayoutRequest{Amount: amt(500), Method: cashier.PayoutCash, ReceiptNote: "Расписка №2"}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["amount"] == "" {
		t.Fatalf("больше остатка: %v", err)
	}
	rest, err := e.pay(cashier.PayoutRequest{Method: cashier.PayoutBank, TxNo: "BANK-77"}, "")
	if err != nil || rest.Amount != money.FromSomoni(200) || rest.Method != cashier.PayoutBank {
		t.Fatalf("выплата остатка: %+v %v", rest, err)
	}
	months, _ = e.cash.TeacherSalaryMonths(ctx, e.center, e.tid, "2026-03", "2026-03")
	if months[0].Status != cashier.MonthPaid {
		t.Fatalf("статус «Выплачено»: %+v", months)
	}
	_, err = e.pay(cashier.PayoutRequest{Method: cashier.PayoutCash, ReceiptNote: "Ещё"}, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("месяц выплачен полностью: %v", err)
	}
}

func TestCTRPAY040_IdempotentPayout(t *testing.T) {
	e := newB14Env(t)
	a, err := e.pay(cashier.PayoutRequest{Amount: amt(50), Method: cashier.PayoutWallet, TxNo: "W-1"}, "payout-key")
	if err != nil {
		t.Fatal(err)
	}
	b, err := e.pay(cashier.PayoutRequest{Amount: amt(50), Method: cashier.PayoutWallet, TxNo: "W-1"}, "payout-key")
	if err != nil || b.ID != a.ID {
		t.Fatalf("повтор с тем же ключом — та же выплата: %+v %v", b, err)
	}
	var n int64
	e.db.Raw(`SELECT count(*) FROM salary_payouts WHERE teacher_id = ?`, e.tid).Scan(&n)
	if n != 1 {
		t.Fatalf("выплат %d, нужна 1", n)
	}
}

func TestCTRPAY040_IncomeCertificate(t *testing.T) {
	e := newB14Env(t)
	if _, err := e.pay(cashier.PayoutRequest{Method: cashier.PayoutCash, ReceiptNote: "Расписка №5"}, ""); err != nil {
		t.Fatal(err)
	}
	c, err := e.cash.IncomeCertificate(context.Background(), e.center, e.tid, "2026-01", "2026-03")
	if err != nil || c.TotalAccrued != money.FromSomoni(300) || c.TotalPaid != money.FromSomoni(300) || len(c.Months) != 3 || c.CenterName == "" {
		t.Fatalf("справка о доходе: %+v %v", c, err)
	}
}

// BR-054 через HTTP: преподаватель задаёт способ и видит маску; полные реквизиты — только владельцу.
func TestBR054_PayoutMethodHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	code, body := e.call(teacher, http.MethodPut, "/me/teacher/payout-method", `{"method":"wallet","requisites":"+992 90 123 45 67"}`)
	if code != http.StatusOK || !strings.Contains(body, `"mask":"4567"`) || strings.Contains(body, "123 45") {
		t.Fatalf("способ получения: %d %s", code, body)
	}
	owner, _, _ := e.tokens.Issue(auth.User{ID: 1, Login: "own", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &e.center, Active: true})
	path := "/centers/" + strconv.FormatInt(e.center, 10) + "/salary/payout-methods/" + strconv.FormatInt(e.tid, 10)
	if code, body = e.call(owner, http.MethodGet, path, ""); code != http.StatusOK || !strings.Contains(body, "+992 90 123 45 67") {
		t.Fatalf("владелец: %d %s", code, body)
	}
}

// Q-054: параллельные частичные выплаты не превышают итог месяца (300 = ровно 3 выплаты по 100).
func TestCTRPAY040_ConcurrentPartialPayouts(t *testing.T) {
	e := newB14Env(t)
	var wg sync.WaitGroup
	errs := make([]error, 6)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.pay(cashier.PayoutRequest{Amount: amt(100), Method: cashier.PayoutWallet, TxNo: "W-" + strconv.Itoa(i)}, "")
		}(i)
	}
	wg.Wait()
	ok := 0
	for _, err := range errs {
		if err == nil {
			ok++
		}
	}
	var total money.Somoni
	e.db.Raw(`SELECT COALESCE(sum(amount_somoni), 0) FROM salary_payouts WHERE teacher_id = ?`, e.tid).Scan(&total)
	if ok != 3 || total != money.FromSomoni(300) {
		t.Fatalf("успешных выплат %d, сумма %s — нужно 3 и 300", ok, total)
	}
}
