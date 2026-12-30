package integration_test

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/acquiring"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// B12 (CTR-FIN-060, INT-ACQ-010, BR-026): онлайн-оплата начисления родителем через эквайринг центра —
// намерение оплаты, подписанный вебхук провайдера, платёж «Принят» с распределением на начисление месяца.

type b12Env struct {
	t       *testing.T
	db      *gorm.DB
	svc     *acquiring.Service
	center  int64
	gid     int64
	student int64
	parent  int64
	charge  int64
	token   string
	secret  string
}

func newB12Env(t *testing.T, format map[string]string) *b12Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	e := &b12Env{t: t, db: db, svc: newAcquiring(db), center: center, gid: gid, student: students[0]}
	if err := db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99288"+time.Now().Format("150405.000000")[7:]).Scan(&e.parent).Error; err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, center, e.student, e.parent)
	if err := db.Raw(`INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, discount_somoni, total_somoni, paid_somoni, source)
		VALUES (?, ?, ?, '2026-01-01', 300, 0, 300, 100, 'manual') RETURNING id`, center, e.student, gid).Scan(&e.charge).Error; err != nil {
		t.Fatal(err)
	}
	conn, err := e.svc.CreateConnectionConfig(context.Background(), actor(), center, acquiring.ConnectionConfig{PaymentURL: "https://pay.example/checkout", WebhookFormat: format})
	if err != nil {
		t.Fatalf("подключение: %v", err)
	}
	e.token, e.secret = conn.Token, conn.Secret
	return e
}

func (e *b12Env) intent(key string) (acquiring.IntentDTO, error) {
	return e.svc.CreatePayIntent(context.Background(), actor(), e.parent, e.student, e.charge, key)
}

func (e *b12Env) webhook(body string) (acquiring.WebhookResult, error) {
	m := hmac.New(sha256.New, []byte(e.secret))
	m.Write([]byte(body))
	return e.svc.HandleWebhook(context.Background(), e.token, []byte(body), hex.EncodeToString(m.Sum(nil)))
}

func (e *b12Env) paid() int64 {
	var v money.Somoni
	if err := e.db.Raw(`SELECT paid_somoni FROM charges WHERE id = ?`, e.charge).Scan(&v).Error; err != nil {
		e.t.Fatal(err)
	}
	return v.Dirams() / 100
}

func (e *b12Env) payments() int64 {
	var n int64
	e.db.Raw(`SELECT count(*) FROM payments WHERE center_id = ? AND method = 'acq'`, e.center).Scan(&n)
	return n
}

func TestCTRFIN060_IntentForOutstandingIdempotent(t *testing.T) {
	e := newB12Env(t, nil)
	a, err := e.intent("pay-1")
	if err != nil || a.Amount != money.FromSomoni(200) || a.Status != acquiring.IntentCreated || a.RedirectURL == "" || a.OrderRef == "" {
		t.Fatalf("намерение на остаток долга: %+v %v", a, err)
	}
	b, err := e.intent("pay-1")
	if err != nil || b.ID != a.ID {
		t.Fatalf("повтор с тем же ключом — то же намерение: %+v %v", b, err)
	}
}

func TestCTRFIN060_WebhookPaysIntentOnce(t *testing.T) {
	e := newB12Env(t, nil)
	in, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	body := `{"eventId":"evt-1","orderRef":"` + in.OrderRef + `","amount":200,"status":"paid","cardLast4":"4242"}`
	r, err := e.webhook(body)
	if err != nil || !r.Matched || r.PaymentID == 0 {
		t.Fatalf("вебхук: %+v %v", r, err)
	}
	if e.paid() != 300 || e.payments() != 1 {
		t.Fatalf("платёж распределён на начисление: оплачено %d, платежей %d", e.paid(), e.payments())
	}
	if _, err := e.webhook(body); err != nil {
		t.Fatalf("повтор вебхука: %v", err)
	}
	if _, err := e.webhook(`{"eventId":"evt-2","orderRef":"` + in.OrderRef + `","amount":200,"status":"paid"}`); err != nil {
		t.Fatalf("другое событие по оплаченному заказу: %v", err)
	}
	if e.payments() != 1 || e.paid() != 300 {
		t.Fatalf("второй платёж не создаётся: платежей %d, оплачено %d", e.payments(), e.paid())
	}
	got, err := e.svc.GetIntent(context.Background(), e.parent, e.student, in.ID)
	if err != nil || got.Status != acquiring.IntentPaid {
		t.Fatalf("родитель видит «Оплачено»: %+v %v", got, err)
	}
}

func TestCTRFIN060_BadSignatureNoPayment(t *testing.T) {
	e := newB12Env(t, nil)
	in, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	body := `{"eventId":"evt-x","orderRef":"` + in.OrderRef + `","amount":200,"status":"paid"}`
	_, err = e.svc.HandleWebhook(context.Background(), e.token, []byte(body), "deadbeef")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeUnauthorized {
		t.Fatalf("неверная подпись: %v", err)
	}
	if e.payments() != 0 {
		t.Fatal("платёж не создан")
	}
}

func TestCTRFIN060_FailedStatusNoPayment(t *testing.T) {
	e := newB12Env(t, nil)
	in, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.webhook(`{"eventId":"evt-f","orderRef":"` + in.OrderRef + `","amount":200,"status":"declined"}`); err != nil {
		t.Fatal(err)
	}
	got, _ := e.svc.GetIntent(context.Background(), e.parent, e.student, in.ID)
	if got.Status != acquiring.IntentFailed || e.payments() != 0 {
		t.Fatalf("отказ провайдера: намерение %s, платежей %d", got.Status, e.payments())
	}
}

func TestCTRFIN060_IntentRules(t *testing.T) {
	e := newB12Env(t, nil)
	mustExecSQL(t, e.db, `UPDATE charges SET paid_somoni = total_somoni WHERE id = ?`, e.charge)
	_, err := e.intent("")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("долг погашен: %v", err)
	}
	_, err = e.svc.CreatePayIntent(context.Background(), actor(), e.parent, e.student+999, e.charge, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: %v", err)
	}
	mustExecSQL(t, e.db, `UPDATE charges SET paid_somoni = 0 WHERE id = ?`, e.charge)
	mustExecSQL(t, e.db, `UPDATE acquiring_connections SET active = false WHERE center_id = ?`, e.center)
	_, err = e.intent("")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("эквайринг не подключён: %v", err)
	}
}

func TestCTRFIN060_CustomWebhookFormat(t *testing.T) {
	e := newB12Env(t, map[string]string{"eventId": "data.id", "orderRef": "data.order", "amount": "data.sum", "status": "data.state", "paidValue": "OK"})
	in, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.webhook(`{"data":{"id":"p-77","order":"` + in.OrderRef + `","sum":"200.00","state":"OK"}}`); err != nil {
		t.Fatalf("вебхук в формате провайдера: %v", err)
	}
	if e.paid() != 300 {
		t.Fatalf("оплачено по формату провайдера: %d", e.paid())
	}
}

func TestQ035_WebhookRecordedInReadOnlySubscription(t *testing.T) {
	e := newB12Env(t, nil)
	in, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, e.db, `UPDATE centers SET subscription_state = 'read_only' WHERE id = ?`, e.center)
	if _, err := e.webhook(`{"eventId":"evt-ro","orderRef":"` + in.OrderRef + `","amount":200,"status":"paid"}`); err != nil {
		t.Fatalf("деньги уже у центра — платёж записывается в любом состоянии подписки: %v", err)
	}
	if e.paid() != 300 {
		t.Fatalf("оплачено: %d", e.paid())
	}
}

// Сценарий 25 через HTTP: подключение с форматом провайдера, оплата родителем, подписанный вебхук на публичный адрес.
func TestCTRFIN060_OnlinePaymentHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	var sid, acc, charge int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	e.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99287"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, e.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, sid, acc)
	e.db.Raw(`INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, discount_somoni, total_somoni, paid_somoni, source)
		VALUES (?, ?, ?, '2026-01-01', 180, 0, 180, 0, 'manual') RETURNING id`, e.center, sid, e.gid).Scan(&charge)
	owner, _, _ := e.tokens.Issue(auth.User{ID: 1, Login: "own", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &e.center, Active: true})
	code, body := e.call(owner, http.MethodPost, "/centers/"+strconv.FormatInt(e.center, 10)+"/acquiring/connections",
		`{"paymentUrl":"https://pay.example/checkout","webhookFormat":{"orderRef":"order","status":"state","paidValue":"OK"}}`)
	if code != http.StatusOK {
		t.Fatalf("подключение: %d %s", code, body)
	}
	var conn struct {
		Token  string `json:"token"`
		Secret string `json:"secret"`
	}
	decodeBody(t, []byte(body), &conn)
	parent, _, _ := e.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: e.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000093"})
	code, body = e.call(parent, http.MethodPost, "/me/children/"+strconv.FormatInt(sid, 10)+"/charges/"+strconv.FormatInt(charge, 10)+"/pay-online", ``)
	if code != http.StatusOK || !strings.Contains(body, "https://pay.example/checkout?") {
		t.Fatalf("оплата: %d %s", code, body)
	}
	var in struct {
		OrderRef string `json:"orderRef"`
	}
	decodeBody(t, []byte(body), &in)
	hook := `{"eventId":"h-1","order":"` + in.OrderRef + `","amount":180,"state":"OK"}`
	m := hmac.New(sha256.New, []byte(conn.Secret))
	m.Write([]byte(hook))
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/acquiring/webhooks/"+conn.Token, strings.NewReader(hook))
	req.Header.Set("X-Signature", hex.EncodeToString(m.Sum(nil)))
	e.engine.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("вебхук: %d %s", w.Code, w.Body.String())
	}
	var paid money.Somoni
	e.db.Raw(`SELECT paid_somoni FROM charges WHERE id = ?`, charge).Scan(&paid)
	if paid != money.FromSomoni(180) {
		t.Fatalf("долг погашен: %s", paid)
	}
}

// Q-053: частичная онлайн-оплата — сумма не больше остатка долга; по умолчанию — весь остаток.
func TestCTRFIN060_PartialAmount(t *testing.T) {
	e := newB12Env(t, nil)
	ctx := context.Background()
	part := money.FromSomoni(50)
	in, err := e.svc.CreatePayIntentAmount(ctx, actor(), e.parent, e.student, e.charge, &part, "")
	if err != nil || in.Amount != part {
		t.Fatalf("частичная сумма: %+v %v", in, err)
	}
	over := money.FromSomoni(500)
	_, err = e.svc.CreatePayIntentAmount(ctx, actor(), e.parent, e.student, e.charge, &over, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["amount"] == "" {
		t.Fatalf("сумма больше долга: %v", err)
	}
	if _, err := e.webhook(`{"eventId":"evt-p","orderRef":"` + in.OrderRef + `","amount":50,"status":"paid"}`); err != nil {
		t.Fatal(err)
	}
	if e.paid() != 150 {
		t.Fatalf("оплачена часть долга: %d", e.paid())
	}
}

// Срок жизни намерения: после срока — «Истекло»; новое намерение закрывает прежние неоплаченные; оплата,
// пришедшая после срока, всё равно записывается (деньги у центра, BR-026).
func TestCTRFIN060_IntentExpiry(t *testing.T) {
	e := newB12Env(t, nil)
	ctx := context.Background()
	first, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, e.db, `UPDATE acquiring_intents SET created_at = now() - interval '2 hours', expires_at = now() - interval '1 hour' WHERE id = ?`, first.ID)
	got, err := e.svc.GetIntent(ctx, e.parent, e.student, first.ID)
	if err != nil || got.Status != acquiring.IntentExpired || got.ExpiresAt == nil {
		t.Fatalf("истёкшее намерение: %+v %v", got, err)
	}
	if _, err := e.webhook(`{"eventId":"evt-late","orderRef":"` + first.OrderRef + `","amount":200,"status":"paid"}`); err != nil {
		t.Fatalf("поздняя оплата: %v", err)
	}
	if e.paid() != 300 {
		t.Fatalf("поздняя оплата засчитана: %d", e.paid())
	}
	mustExecSQL(t, e.db, `UPDATE charges SET paid_somoni = 100 WHERE id = ?`, e.charge)
	a, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	b, err := e.intent("")
	if err != nil {
		t.Fatal(err)
	}
	old, _ := e.svc.GetIntent(ctx, e.parent, e.student, a.ID)
	if old.Status != acquiring.IntentExpired || b.Status != acquiring.IntentCreated {
		t.Fatalf("новое намерение закрывает прежнее: прежнее %s, новое %s", old.Status, b.Status)
	}
}
