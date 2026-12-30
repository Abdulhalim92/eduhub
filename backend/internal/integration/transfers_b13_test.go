package integration_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/transfers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// B13 (CTR-FIN-065, BR-053, BR-033): заявка родителя о переводе — подтверждение кассиром создаёт p2p-платёж
// «Принят» на начисление месяца, отклонение — с причиной, номер транзакции уникален в центре.

type b13Env struct {
	t       *testing.T
	db      *gorm.DB
	svc     *transfers.Service
	center  int64
	gid     int64
	student int64
	parent  int64
}

func newB13Env(t *testing.T) *b13Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	e := &b13Env{t: t, db: db, center: center, gid: gid, student: students[0]}
	e.svc = transfers.NewService(transfers.NewRepository(db), identity.NewRepository(db), newCashier(db), audit.New(), idempotency.New(db))
	if err := db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99290"+time.Now().Format("150405.000000")[7:]).Scan(&e.parent).Error; err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, center, e.student, e.parent)
	mustExecSQL(t, db, `INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, discount_somoni, total_somoni, paid_somoni, source)
		VALUES (?, ?, ?, '2026-01-01', 300, 0, 300, 0, 'manual')`, center, e.student, gid)
	return e
}

func (e *b13Env) request(tx string, amount int64) (transfers.TransferRequestDTO, error) {
	return e.svc.Create(context.Background(), e.parent, e.student, transfers.CreateRequest{
		GroupID: e.gid, Period: "2026-01", Amount: money.FromSomoni(amount), TxNo: tx, CardLast4: "4242", TransferredOn: "2026-01-10",
	}, "")
}

func (e *b13Env) paid() int64 {
	var v money.Somoni
	if err := e.db.Raw(`SELECT paid_somoni FROM charges WHERE student_id = ? AND group_id = ?`, e.student, e.gid).Scan(&v).Error; err != nil {
		e.t.Fatal(err)
	}
	return v.Dirams() / 100
}

func TestBR053_ConfirmCreatesP2PPayment(t *testing.T) {
	e := newB13Env(t)
	r, err := e.request("TX-1001", 300)
	if err != nil || r.Status != transfers.StatusPending {
		t.Fatalf("заявка: %+v %v", r, err)
	}
	c, err := e.svc.Confirm(context.Background(), actor(), e.center, r.ID)
	if err != nil || c.Status != transfers.StatusConfirmed || c.PaymentID == nil {
		t.Fatalf("подтверждение: %+v %v", c, err)
	}
	var method, tx string
	if err := e.db.Raw(`SELECT method, tx_no FROM payments WHERE id = ?`, *c.PaymentID).Row().Scan(&method, &tx); err != nil {
		t.Fatalf("платёж: %v", err)
	}
	if method != "p2p" || tx != "TX-1001" || e.paid() != 300 {
		t.Fatalf("платёж p2p на начисление: method=%s tx=%s оплачено=%d", method, tx, e.paid())
	}
	again, err := e.svc.Confirm(context.Background(), actor(), e.center, r.ID)
	if err != nil || again.PaymentID == nil || *again.PaymentID != *c.PaymentID || e.paid() != 300 {
		t.Fatalf("повтор подтверждения — прежний результат без второго платежа: %+v %v", again, err)
	}
}

func TestBR053_RejectRequiresReason(t *testing.T) {
	e := newB13Env(t)
	ctx := context.Background()
	r, err := e.request("TX-2001", 100)
	if err != nil {
		t.Fatal(err)
	}
	_, err = e.svc.Reject(ctx, actor(), e.center, r.ID, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
		t.Fatalf("отклонение без причины: %v", err)
	}
	rj, err := e.svc.Reject(ctx, actor(), e.center, r.ID, "Перевод не поступил")
	if err != nil || rj.Status != transfers.StatusRejected || rj.Reason != "Перевод не поступил" {
		t.Fatalf("отклонение: %+v %v", rj, err)
	}
	_, err = e.svc.Confirm(ctx, actor(), e.center, r.ID)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("подтверждение отклонённой: %v", err)
	}
	page, err := e.svc.ChildRequests(ctx, e.parent, e.student, httpx.Page{Page: 1, PageSize: 10})
	if err != nil || page.Total != 1 || page.Items[0].Reason == "" {
		t.Fatalf("родитель видит причину: %+v %v", page, err)
	}
}

func TestBR033_DuplicateTxRejected(t *testing.T) {
	e := newB13Env(t)
	if _, err := e.request("TX-3001", 100); err != nil {
		t.Fatal(err)
	}
	_, err := e.request("TX-3001", 100)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeTxDuplicate {
		t.Fatalf("повтор номера транзакции: %v", err)
	}
}

func TestBR053_CreateValidation(t *testing.T) {
	e := newB13Env(t)
	ctx := context.Background()
	cases := map[string]transfers.CreateRequest{
		"amount":        {GroupID: e.gid, Period: "2026-01", Amount: 0, TxNo: "TX-4001", CardLast4: "4242", TransferredOn: "2026-01-10"},
		"cardLast4":     {GroupID: e.gid, Period: "2026-01", Amount: money.FromSomoni(10), TxNo: "TX-4002", CardLast4: "42", TransferredOn: "2026-01-10"},
		"transferredOn": {GroupID: e.gid, Period: "2026-01", Amount: money.FromSomoni(10), TxNo: "TX-4003", CardLast4: "4242", TransferredOn: "2999-01-01"},
		"period":        {GroupID: e.gid, Period: "2026-05", Amount: money.FromSomoni(10), TxNo: "TX-4004", CardLast4: "4242", TransferredOn: "2026-01-10"},
	}
	for field, req := range cases {
		_, err := e.svc.Create(ctx, e.parent, e.student, req, "")
		if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields[field] == "" {
			t.Fatalf("%s: ждали VALIDATION с fields.%s, got %v", field, field, err)
		}
	}
	other := e.student + 999
	valid := transfers.CreateRequest{GroupID: e.gid, Period: "2026-01", Amount: money.FromSomoni(10), TxNo: "TX-4005", CardLast4: "4242", TransferredOn: "2026-01-10"}
	_, err := e.svc.Create(ctx, e.parent, other, valid, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: %v", err)
	}
}

func TestBR053_WithdrawByParent(t *testing.T) {
	e := newB13Env(t)
	ctx := context.Background()
	r, err := e.request("TX-5001", 100)
	if err != nil {
		t.Fatal(err)
	}
	w, err := e.svc.Withdraw(ctx, e.parent, e.student, r.ID)
	if err != nil || w.Status != transfers.StatusWithdrawn {
		t.Fatalf("отзыв: %+v %v", w, err)
	}
	if _, err := e.request("TX-5001", 100); err != nil {
		t.Fatalf("номер отозванной заявки можно отправить снова: %v", err)
	}
}

func TestBR053_ConcurrentConfirmOnePayment(t *testing.T) {
	e := newB13Env(t)
	r, err := e.request("TX-6001", 150)
	if err != nil {
		t.Fatal(err)
	}
	var wg sync.WaitGroup
	errs := make([]error, 5)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.svc.Confirm(context.Background(), actor(), e.center, r.ID)
		}(i)
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			t.Fatalf("параллельное подтверждение должно вернуть прежний результат: %v", err)
		}
	}
	var n int64
	e.db.Raw(`SELECT count(*) FROM payments WHERE tx_no = 'TX-6001'`).Scan(&n)
	if n != 1 || e.paid() != 150 {
		t.Fatalf("ровно один платёж: %d, оплачено %d", n, e.paid())
	}
}

// BR-053 через HTTP: родитель подаёт заявку (повтор с тем же Idempotency-Key — та же заявка), владелец подтверждает.
func TestBR053_TransfersHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	var acc int64
	e.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99289"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, e.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, sid, acc)
	mustExecSQL(t, e.db, `INSERT INTO charges (center_id, student_id, group_id, period, base_somoni, discount_somoni, total_somoni, paid_somoni, source)
		VALUES (?, ?, ?, '2026-01-01', 250, 0, 250, 0, 'manual')`, e.center, sid, e.gid)
	parent, _, _ := e.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: e.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000094"})
	body := `{"groupId":` + strconv.FormatInt(e.gid, 10) + `,"period":"2026-01","amount":250,"txNo":"HTTP-77","cardLast4":"1234","transferredOn":"2026-01-11"}`
	var ids []int64
	for i := 0; i < 2; i++ {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, "/me/children/"+strconv.FormatInt(sid, 10)+"/transfer-requests", strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+parent)
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Idempotency-Key", "transfer-once")
		e.engine.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("заявка %d: %d %s", i, w.Code, w.Body.String())
		}
		var r struct {
			ID int64 `json:"id"`
		}
		decodeBody(t, w.Body.Bytes(), &r)
		ids = append(ids, r.ID)
	}
	if ids[0] != ids[1] {
		t.Fatalf("повтор с тем же ключом — та же заявка: %v", ids)
	}
	owner, _, _ := e.tokens.Issue(auth.User{ID: 1, Login: "own", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &e.center, Active: true})
	path := "/centers/" + strconv.FormatInt(e.center, 10) + "/transfer-requests/" + strconv.FormatInt(ids[0], 10) + "/confirm"
	if code, resp := e.call(owner, http.MethodPost, path, ``); code != http.StatusOK || !strings.Contains(resp, `"status":"confirmed"`) {
		t.Fatalf("подтверждение: %d %s", code, resp)
	}
}
