package integration_test

import (
	"context"
	"fmt"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/ledger"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/finance"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

var centerSeq int64

func makeCenter(t *testing.T, db *gorm.DB, planID string, balance, overdraft int64, staff int) int64 {
	t.Helper()
	n := atomic.AddInt64(&centerSeq, 1)
	c := &centers.Center{
		Name: fmt.Sprintf("Центр %d-%d", time.Now().UnixNano(), n), City: "Душанбе", Owner: "Владелец", Phone: "+992 90 000 00 00",
		PlanID: planID, Status: "active", BalanceDiram: money.FromSomoni(balance), OverdraftLimitDiram: money.FromSomoni(overdraft),
		StaffUsed: staff, StorageUsedGB: 1, BranchesUsed: 1,
	}
	mustExec(t, db, c)
	// Стартовый баланс — через проводку, чтобы кэш баланса = сумме проводок (money.md).
	if balance != 0 {
		entryType := "topup"
		if balance < 0 {
			entryType = "charge"
		}
		mustExec(t, db, &ledger.Entry{
			CenterID: c.ID, At: time.Now(), Type: entryType,
			AmountDiram: money.FromSomoni(balance), BalanceAfterDiram: money.FromSomoni(balance),
			Method: "Стартовый баланс", ActorName: "seed",
		})
	}
	return c.ID
}

func newBilling(db *gorm.DB) *billing.Service {
	return billing.NewService(billing.NewRepository(db), audit.New(), idempotency.New(db))
}

func newFinance(db *gorm.DB) *finance.Service {
	c := centers.NewService(centers.NewRepository(db), audit.New())
	return finance.NewService(finance.NewRepository(db), c, newBilling(db), audit.New(), idempotency.New(db))
}

func evidence(amount int64) billing.EvidenceInput {
	return billing.EvidenceInput{Method: "Безнал (Р/С)", Reference: "ПП № 7", ReceivedAmount: money.FromSomoni(amount), ReceivedOn: time.Now().Format("2006-01-02"), Confirmed: true}
}

func centerBalance(t *testing.T, db *gorm.DB, id int64) money.Somoni {
	t.Helper()
	var bal money.Somoni
	if err := db.Raw("SELECT balance_somoni FROM centers WHERE id = ?", id).Scan(&bal).Error; err != nil {
		t.Fatal(err)
	}
	return bal
}

func ledgerSum(t *testing.T, db *gorm.DB, id int64) money.Somoni {
	t.Helper()
	var sum *money.Somoni
	if err := db.Raw("SELECT sum(amount_somoni) FROM ledger WHERE center_id = ?", id).Scan(&sum).Error; err != nil {
		t.Fatal(err)
	}
	if sum == nil {
		return 0
	}
	return *sum
}

// --- finance: пополнение ---

func TestTopUpIncreasesBalance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	id := makeCenter(t, db, "pro", 0, 0, 1)
	fin := newFinance(db)
	ctx := context.Background()

	dto, err := fin.TopUp(ctx, actor(), id, evidence(500), "")
	if err != nil {
		t.Fatalf("пополнение: %v", err)
	}
	if dto.Balance != money.FromSomoni(500) {
		t.Fatalf("баланс после пополнения = %v, ожидалось 500", dto.Balance)
	}
	if centerBalance(t, db, id) != money.FromDirams(50000) {
		t.Fatalf("баланс в БД (дирамы) = %v, ожидалось 50000", centerBalance(t, db, id))
	}
	// Кэш баланса совпадает с суммой проводок (money.md).
	if ledgerSum(t, db, id) != centerBalance(t, db, id) {
		t.Fatalf("баланс (%v) не равен сумме проводок (%v)", centerBalance(t, db, id), ledgerSum(t, db, id))
	}
}

func TestTopUpRejectsBadEvidence(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	id := makeCenter(t, db, "pro", 0, 0, 1)
	fin := newFinance(db)
	ctx := context.Background()

	future := evidence(500)
	future.ReceivedOn = time.Now().AddDate(0, 0, 1).Format("2006-01-02")
	if _, err := fin.TopUp(ctx, actor(), id, future, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("дата в будущем должна отклоняться")
	}
	noConfirm := evidence(500)
	noConfirm.Confirmed = false
	if _, err := fin.TopUp(ctx, actor(), id, noConfirm, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("без подтверждения должно отклоняться")
	}
	if centerBalance(t, db, id) != 0 {
		t.Fatal("баланс не должен меняться при отклонённых пополнениях")
	}
}

func TestTopUpIdempotent(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	id := makeCenter(t, db, "pro", 0, 0, 1)
	fin := newFinance(db)
	ctx := context.Background()

	key := "idem-topup-1"
	if _, err := fin.TopUp(ctx, actor(), id, evidence(500), key); err != nil {
		t.Fatal(err)
	}
	if _, err := fin.TopUp(ctx, actor(), id, evidence(500), key); err != nil {
		t.Fatal(err)
	}
	if centerBalance(t, db, id) != money.FromDirams(50000) {
		t.Fatalf("повтор с тем же ключом не должен удваивать пополнение: баланс %v", centerBalance(t, db, id))
	}
	var n int64
	db.Raw("SELECT count(*) FROM ledger WHERE center_id = ? AND type = 'topup'", id).Scan(&n)
	if n != 1 {
		t.Fatalf("ожидалась одна проводка пополнения, получено %d", n)
	}
}

// --- billing: оплата ---

func TestPayFromBalanceSuccessAndInsufficient(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()

	// Достаточно средств: баланс 2000, счёт продления 900.
	rich := makeCenter(t, db, "pro", 2000, 0, 1)
	inv, err := bill.RenewalInvoice(ctx, actor(), rich)
	if err != nil {
		t.Fatalf("счёт продления: %v", err)
	}
	paid, err := bill.PayFromBalance(ctx, actor(), inv.ID, "")
	if err != nil {
		t.Fatalf("оплата с баланса: %v", err)
	}
	if paid.Status != billing.StatusPaid || paid.Channel == nil || *paid.Channel != "balance" {
		t.Fatalf("счёт должен быть оплачен каналом balance: %+v", paid)
	}
	if centerBalance(t, db, rich) != money.FromDirams(110000) {
		t.Fatalf("баланс после списания 900 = %v, ожидалось 110000 дирам", centerBalance(t, db, rich))
	}

	// Недостаточно средств: баланс 0, овердрафт 0.
	poor := makeCenter(t, db, "pro", 0, 0, 1)
	inv2, err := bill.RenewalInvoice(ctx, actor(), poor)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := bill.PayFromBalance(ctx, actor(), inv2.ID, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("нехватка средств должна отклонять списание")
	}
	got, _ := bill.Get(ctx, inv2.ID)
	if got.Status != billing.StatusPending {
		t.Fatal("при отказе счёт остаётся открытым")
	}
	if centerBalance(t, db, poor) != 0 {
		t.Fatal("баланс не должен меняться при отказе")
	}
}

func TestConfirmPaymentMismatchSuccessAndRepeat(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)
	inv, err := bill.RenewalInvoice(ctx, actor(), id)
	if err != nil {
		t.Fatal(err)
	}
	// Сумма не совпадает со счётом (900) → отказ.
	if _, err := bill.ConfirmPayment(ctx, actor(), inv.ID, evidence(800), ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("несовпадение суммы должно отклоняться (частичная оплата не поддерживается)")
	}
	// Верная сумма → оплачен.
	paid, err := bill.ConfirmPayment(ctx, actor(), inv.ID, evidence(900), "")
	if err != nil {
		t.Fatalf("подтверждение оплаты: %v", err)
	}
	if paid.Status != billing.StatusPaid {
		t.Fatal("счёт должен стать оплаченным")
	}
	// Повторное подтверждение → CONFLICT (необратимо).
	if _, err := bill.ConfirmPayment(ctx, actor(), inv.ID, evidence(900), ""); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторное подтверждение оплаченного счёта запрещено")
	}
}

func TestCancelRequiresReasonAndPending(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)
	inv, err := bill.RenewalInvoice(ctx, actor(), id)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := bill.Cancel(ctx, actor(), inv.ID, "нет"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("причина короче 5 символов должна отклоняться")
	}
	cancelled, err := bill.Cancel(ctx, actor(), inv.ID, "дубликат счёта")
	if err != nil {
		t.Fatal(err)
	}
	if cancelled.Status != billing.StatusCancelled {
		t.Fatal("счёт должен стать отменённым")
	}
}

// --- смена тарифа ---

func TestRequestPlanChangeInvoiceThenPayChangesPlan(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "start", 0, 0, 1)

	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "рост центра"}, "")
	if err != nil {
		t.Fatalf("смена тарифа счётом: %v", err)
	}
	if res.Mode != "invoice" || res.Invoice == nil {
		t.Fatalf("ожидался режим invoice: %+v", res)
	}
	// Тариф пока не изменился (BR-001).
	if planOf(t, db, id) != "start" {
		t.Fatal("до оплаты тариф не меняется")
	}
	// Второй счёт на смену тарифа запрещён (BR-007).
	if _, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "ещё раз"}, ""); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("второй открытый счёт на смену тарифа запрещён")
	}
	// Оплата счёта → тариф сменился.
	if _, err := bill.ConfirmPayment(ctx, actor(), res.Invoice.ID, evidence(900), ""); err != nil {
		t.Fatal(err)
	}
	if planOf(t, db, id) != "pro" {
		t.Fatal("после оплаты тариф должен стать pro (BR-001)")
	}
}

// TestScheduledDowngrade — понижение тарифа вступает в силу в конце оплаченного периода (Q-003,
// PLT-TRF-020): запрос помечает запланированный тариф без счёта; планировщик применяет его по истечении.
func TestScheduledDowngrade(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	seedBasicPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 1000, 0, 1)
	future := time.Now().UTC().AddDate(0, 0, 10)
	if err := db.Exec("UPDATE centers SET expires_at = ? WHERE id = ?", future, id).Error; err != nil {
		t.Fatal(err)
	}

	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "basic", Reason: "сокращение расходов"}, "d1")
	if err != nil {
		t.Fatalf("понижение: %v", err)
	}
	if res.Mode != "scheduled" {
		t.Fatalf("ожидался режим scheduled: %+v", res)
	}
	if planOf(t, db, id) != "pro" {
		t.Fatal("тариф пока не меняется — понижение в конце периода")
	}
	var sched string
	db.Raw("SELECT coalesce(scheduled_plan_id,'') FROM centers WHERE id = ?", id).Scan(&sched)
	if sched != "basic" {
		t.Fatalf("scheduled_plan_id = %q, ожидалось basic", sched)
	}
	var invCnt int64
	db.Raw("SELECT count(*) FROM invoices WHERE center_id = ? AND kind = ?", id, billing.KindPlanChange).Scan(&invCnt)
	if invCnt != 0 {
		t.Fatal("при понижении счёт на смену тарифа не выставляется")
	}

	// До истечения периода — не применяется.
	if applied, err := bill.ApplyScheduledDowngrade(ctx, actor(), id, time.Now().UTC()); err != nil || applied {
		t.Fatalf("до истечения понижение не применяется (applied=%v, err=%v)", applied, err)
	}
	if planOf(t, db, id) != "pro" {
		t.Fatal("тариф всё ещё pro до истечения периода")
	}

	// После истечения — тариф становится basic, расписание очищено.
	applied, err := bill.ApplyScheduledDowngrade(ctx, actor(), id, future.AddDate(0, 0, 1))
	if err != nil || !applied {
		t.Fatalf("после истечения понижение должно примениться (applied=%v, err=%v)", applied, err)
	}
	if planOf(t, db, id) != "basic" {
		t.Fatal("тариф должен стать basic после истечения периода")
	}
	db.Raw("SELECT coalesce(scheduled_plan_id,'') FROM centers WHERE id = ?", id).Scan(&sched)
	if sched != "" {
		t.Fatal("scheduled_plan_id должен очиститься после применения")
	}
}

func TestRequestPlanChangeFreeImmediate(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)

	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "start", Reason: "понижение"}, "")
	if err != nil {
		t.Fatal(err)
	}
	if res.Mode != "applied" {
		t.Fatalf("переход на бесплатный тариф — сразу: %+v", res)
	}
	if planOf(t, db, id) != "start" {
		t.Fatal("тариф должен стать start немедленно")
	}
}

func TestRequestPlanChangeBalanceMode(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "start", 1000, 0, 1)

	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "оплата с баланса", PayFromBalance: true}, "")
	if err != nil {
		t.Fatalf("смена с баланса: %v", err)
	}
	if res.Mode != "paid" {
		t.Fatalf("ожидался режим paid: %+v", res)
	}
	if planOf(t, db, id) != "pro" {
		t.Fatal("тариф должен смениться сразу при оплате с баланса")
	}
	if centerBalance(t, db, id) != money.FromDirams(10000) {
		t.Fatalf("баланс после списания 900 из 1000 = %v дирам, ожидалось 10000", centerBalance(t, db, id))
	}
}

func TestRequestPlanChangeDeferNeedsConfirm(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "start", 0, 0, 1)

	// Отсрочка без подтверждения → отказ (PLT-TRF-030).
	if _, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "срочно нужен тариф", DeferPayment: true}, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("отсрочка без подтверждения должна отклоняться")
	}
	// С подтверждением → тариф меняется сразу, счёт открыт.
	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "срочно нужен тариф", DeferPayment: true, DeferConfirmed: true}, "")
	if err != nil {
		t.Fatalf("отсрочка: %v", err)
	}
	if res.Mode != "deferred" || planOf(t, db, id) != "pro" {
		t.Fatalf("отсрочка: тариф должен смениться сразу, режим deferred: %+v", res)
	}
	// Отмена отсрочённого счёта откатывает тариф (PLT-TRF-030).
	if _, err := bill.Cancel(ctx, actor(), res.Invoice.ID, "центр передумал"); err != nil {
		t.Fatalf("отмена отсрочённого: %v", err)
	}
	if planOf(t, db, id) != "start" {
		t.Fatal("после отмены отсрочённого счёта тариф должен вернуться на start")
	}
}

// TestDeferredPlanChangeAutoBlock — по истечении 7-дневной отсрочки неоплаченный счёт ведёт к
// авто-блокировке по BR-034 (Q-004, PLT-TRF-030): отсрочка = grace, затем read_only -> suspended;
// оплата отсрочённого счёта продлевает подписку и возвращает доступ.
func TestDeferredPlanChangeAutoBlock(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	csvc := centers.NewService(centers.NewRepository(db), audit.New())
	ctx := context.Background()
	id := makeCenter(t, db, "start", 0, 0, 1)

	res, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "pro", Reason: "срочно нужен тариф", DeferPayment: true, DeferConfirmed: true}, "f1")
	if err != nil {
		t.Fatalf("отсрочка: %v", err)
	}
	if res.Mode != "deferred" || planOf(t, db, id) != "pro" {
		t.Fatalf("ожидался deferred + pro: %+v", res)
	}

	// expires_at ~ сейчас (grace-окно = отсрочка), а не now+30.
	var exp time.Time
	if err := db.Raw("SELECT expires_at FROM centers WHERE id = ?", id).Scan(&exp).Error; err != nil {
		t.Fatal(err)
	}
	if time.Until(exp) > 24*time.Hour {
		t.Fatalf("expires_at должен быть ~сейчас (grace = отсрочка), got %v", exp)
	}

	// Через 8 дней без оплаты — read_only; через 13 — всё ещё read_only (BR-034).
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, exp.AddDate(0, 0, 8)); err != nil || state != centers.SubReadOnly {
		t.Fatalf("через 8 дней без оплаты ожидался read_only (state=%s, err=%v)", state, err)
	}
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, exp.AddDate(0, 0, 13)); err != nil || state != centers.SubReadOnly {
		t.Fatalf("через 13 дней ожидался read_only (state=%s, err=%v)", state, err)
	}

	// Оплата отсрочённого счёта — подписка продлена на 30 дней, доступ возвращён.
	if _, err := bill.ConfirmPayment(ctx, actor(), res.Invoice.ID, evidence(900), "p1"); err != nil {
		t.Fatalf("оплата отсрочённого: %v", err)
	}
	var exp2 time.Time
	db.Raw("SELECT expires_at FROM centers WHERE id = ?", id).Scan(&exp2)
	if time.Until(exp2) < 20*24*time.Hour {
		t.Fatalf("после оплаты подписка должна продлиться ~на 30 дней, got %v", exp2)
	}
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, time.Now().UTC()); err != nil || state != centers.SubActive {
		t.Fatalf("после оплаты ожидался active (state=%s, err=%v)", state, err)
	}
}

// TestBR003_OverdueRenewalStopsSubscriptionNoPenalty — неоплата продления ведёт к остановке подписки
// по BR-003/BR-034 без начисления пеней (Q-005): истёкший период -> read_only -> suspended; никаких
// проводок/штрафов не создаётся; оплата продления возвращает полный доступ.
func TestBR003_OverdueRenewalStopsSubscriptionNoPenalty(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	csvc := centers.NewService(centers.NewRepository(db), audit.New())
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)

	// Период закончился 8 дней назад: после 7-дневного льготного срока — «только чтение» (BR-034).
	db.Exec("UPDATE centers SET expires_at = ? WHERE id = ?", time.Now().UTC().AddDate(0, 0, -8), id)
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, time.Now().UTC()); err != nil || state != centers.SubReadOnly {
		t.Fatalf("ожидался read_only (state=%s, err=%v)", state, err)
	}

	// Без пени: остановка подписки не создаёт проводок и не меняет баланс.
	var ledgerCnt int64
	db.Raw("SELECT count(*) FROM ledger WHERE center_id = ?", id).Scan(&ledgerCnt)
	if ledgerCnt != 0 || centerBalance(t, db, id) != 0 {
		t.Fatalf("при просрочке не должно быть проводок/изменения баланса (без пени): ledger=%v, balance=%v", ledgerCnt, centerBalance(t, db, id))
	}

	// Позже, но до срока перехода на «Старт» — по-прежнему «только чтение» (BR-034).
	db.Exec("UPDATE centers SET expires_at = ? WHERE id = ?", time.Now().UTC().AddDate(0, 0, -13), id)
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, time.Now().UTC()); err != nil || state != centers.SubReadOnly {
		t.Fatalf("ожидался read_only (state=%s, err=%v)", state, err)
	}

	// Оплата счёта на продление возвращает доступ: подписка active (BR-034).
	inv, err := bill.RenewalInvoice(ctx, actor(), id)
	if err != nil {
		t.Fatalf("счёт на продление: %v", err)
	}
	if _, err := bill.ConfirmPayment(ctx, actor(), inv.ID, evidence(900), "r1"); err != nil {
		t.Fatalf("оплата продления: %v", err)
	}
	if state, _, err := csvc.RecomputeSubscriptionState(ctx, actor(), id, time.Now().UTC()); err != nil || state != centers.SubActive {
		t.Fatalf("после оплаты продления ожидался active (state=%s, err=%v)", state, err)
	}
}

// TestOwnerSettlementPayFromBalanceAndTopUp — кабинет центра (CTR-STL-010, Q-018): центр оплачивает
// свой счёт с баланса, не может трогать чужой; создаёт запрос пополнения; платформа видит и закрывает.
func TestOwnerSettlementPayFromBalanceAndTopUp(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 1000, 0, 1)
	other := makeCenter(t, db, "pro", 0, 0, 1)

	inv, err := bill.RenewalInvoice(ctx, actor(), id)
	if err != nil {
		t.Fatalf("счёт на продление: %v", err)
	}

	// Чужой центр не может оплатить этот счёт с баланса (NOT_FOUND).
	if _, err := bill.OwnerPayFromBalance(ctx, actor(), other, inv.ID, "x1"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("счёт другого центра должен быть недоступен для оплаты")
	}

	// Свой центр оплачивает счёт списанием с баланса (Q-018).
	dto, err := bill.OwnerPayFromBalance(ctx, actor(), id, inv.ID, "x2")
	if err != nil {
		t.Fatalf("оплата с баланса: %v", err)
	}
	if dto.Status != billing.StatusPaid {
		t.Fatalf("счёт должен быть оплачен, got %s", dto.Status)
	}
	if centerBalance(t, db, id) != money.FromDirams(10000) {
		t.Fatalf("баланс после оплаты 900 из 1000 = %v дирам, ожидалось 10000", centerBalance(t, db, id))
	}

	// Settlement отражает остаток 100 сомони и отсутствие открытых счетов.
	set, err := bill.Settlement(ctx, id)
	if err != nil {
		t.Fatal(err)
	}
	if set.Balance != money.FromSomoni(100) || len(set.Invoices) != 0 {
		t.Fatalf("settlement: ожидался баланс 100 и 0 открытых счетов, got balance=%v invoices=%v", set.Balance, len(set.Invoices))
	}

	// Запрос пополнения: невалидная сумма отклоняется, валидная создаёт pending.
	if _, err := bill.RequestTopUp(ctx, actor(), id, billing.TopUpRequestInput{Amount: 0}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("нулевая сумма пополнения должна отклоняться")
	}
	req, err := bill.RequestTopUp(ctx, actor(), id, billing.TopUpRequestInput{Amount: money.FromSomoni(500), Note: "пополните, пожалуйста"})
	if err != nil || req.Status != billing.TopUpPending || req.Amount != money.FromSomoni(500) {
		t.Fatalf("запрос пополнения: %+v / %v", req, err)
	}

	// Платформа видит pending-запрос и закрывает его.
	list, err := bill.ListTopUpRequests(ctx, billing.TopUpPending)
	if err != nil || len(list) != 1 || list[0].CenterID != id {
		t.Fatalf("ожидался 1 pending-запрос центра %d, got %+v / %v", id, list, err)
	}
	if res, err := bill.ResolveTopUpRequest(ctx, actor(), req.ID); err != nil || res.Status != billing.TopUpResolved {
		t.Fatalf("резолв запроса: %+v / %v", res, err)
	}
	if list2, _ := bill.ListTopUpRequests(ctx, billing.TopUpPending); len(list2) != 0 {
		t.Fatal("после резолва pending-запросов быть не должно")
	}
	// Повторный резолв — конфликт.
	if _, err := bill.ResolveTopUpRequest(ctx, actor(), req.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторный резолв должен отклоняться (CONFLICT)")
	}
}

func TestRequestPlanChangeDoesNotFit(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	bill := newBilling(db)
	ctx := context.Background()
	// Центр на pro с 20 сотрудниками не вмещается в start (лимит 5).
	id := makeCenter(t, db, "pro", 0, 0, 20)
	_, err := bill.RequestPlanChange(ctx, actor(), id, billing.PlanChangeRequest{PlanID: "start", Reason: "понижение"}, "")
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["plan"] == "" {
		t.Fatalf("тариф, в который центр не вмещается, недоступен (BR-008): %+v", ae)
	}
}

// --- овердрафт ---

// TestSetOverdraftDisabled — в первой версии овердрафт отключён (Q-002, PLT-BAL-050):
// изменение лимита недоступно, лимит остаётся 0.
func TestSetOverdraftDisabled(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	fin := newFinance(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 1000, 0, 1)

	up := money.FromSomoni(500)
	if _, err := fin.SetOverdraft(ctx, actor(), id, finance.SetOverdraftRequest{Limit: &up, Reason: "повышение по договорённости"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("изменение лимита овердрафта должно отклоняться (Q-002)")
	}
	var lim money.Somoni
	if err := db.Raw("SELECT overdraft_limit_somoni FROM centers WHERE id = ?", id).Scan(&lim).Error; err != nil {
		t.Fatal(err)
	}
	if lim != 0 {
		t.Fatalf("лимит овердрафта должен остаться 0, got %d", lim)
	}
}

// TestReverseTopUp — сторно ошибочного пополнения (Q-033, PLT-BAL-030, BR-010):
// причина обязательна, исходная проводка сохраняется, повтор запрещён.
func TestReverseTopUp(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	fin := newFinance(db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 0, 0, 1)

	if _, err := fin.TopUp(ctx, actor(), id, evidence(500), "k1"); err != nil {
		t.Fatalf("пополнение: %v", err)
	}
	var topupID int64
	if err := db.Raw("SELECT id FROM ledger WHERE center_id = ? AND type = 'topup' ORDER BY id DESC LIMIT 1", id).Scan(&topupID).Error; err != nil {
		t.Fatal(err)
	}

	if _, err := fin.ReverseTopUp(ctx, actor(), id, finance.ReverseRequest{EntryID: topupID, Reason: " нет"}, "r0"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("короткая причина должна отклоняться")
	}
	if _, err := fin.ReverseTopUp(ctx, actor(), id, finance.ReverseRequest{EntryID: 999999, Reason: "ошибочное пополнение"}, "r1"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("несуществующее пополнение — NOT_FOUND")
	}

	dto, err := fin.ReverseTopUp(ctx, actor(), id, finance.ReverseRequest{EntryID: topupID, Reason: "ошибочное пополнение"}, "r2")
	if err != nil {
		t.Fatalf("сторно: %v", err)
	}
	if dto.Balance != money.FromSomoni(0) {
		t.Fatalf("баланс после сторно = %v, ожидалось 0", dto.Balance)
	}
	var origCnt, stornoCnt int64
	db.Raw("SELECT count(*) FROM ledger WHERE id = ?", topupID).Scan(&origCnt)
	if origCnt != 1 {
		t.Fatal("исходная проводка пополнения должна сохраниться")
	}
	db.Raw("SELECT count(*) FROM ledger WHERE center_id = ? AND type = 'storno' AND reference = ?", id, fmt.Sprintf("%d", topupID)).Scan(&stornoCnt)
	if stornoCnt != 1 {
		t.Fatal("должна быть одна сторнирующая проводка")
	}

	if _, err := fin.ReverseTopUp(ctx, actor(), id, finance.ReverseRequest{EntryID: topupID, Reason: "повторное сторно"}, "r3"); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторное сторно должно отклоняться (CONFLICT)")
	}
}

// --- конкурентность (BR-005) ---

func TestConcurrentChargesRespectAvailable(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	id := makeCenter(t, db, "pro", 1000, 0, 1) // хватает ровно на 10 списаний по 100

	const workers = 20
	var wg sync.WaitGroup
	var ok int64
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			err := db.Transaction(func(tx *gorm.DB) error {
				_, e := ledger.Charge(ctx, tx, id, money.FromSomoni(100), ledger.Meta{Method: "test", ActorName: "Админ"})
				return e
			})
			if err == nil {
				atomic.AddInt64(&ok, 1)
			}
		}()
	}
	wg.Wait()

	if ok != 10 {
		t.Fatalf("успешных списаний должно быть ровно 10, получено %d", ok)
	}
	if bal := centerBalance(t, db, id); bal != 0 {
		t.Fatalf("итоговый баланс = %d дирам, ожидалось 0 (не ниже допустимого, BR-005)", bal)
	}
	if ledgerSum(t, db, id) != centerBalance(t, db, id) {
		t.Fatal("баланс должен совпадать с суммой проводок")
	}
}

func planOf(t *testing.T, db *gorm.DB, centerID int64) string {
	t.Helper()
	var plan string
	if err := db.Raw("SELECT plan_id FROM centers WHERE id = ?", centerID).Scan(&plan).Error; err != nil {
		t.Fatal(err)
	}
	return plan
}
