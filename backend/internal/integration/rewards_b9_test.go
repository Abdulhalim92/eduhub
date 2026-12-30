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
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/rewards"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// B9 (CTR-CIN-020, BR-055, BR-030): обмен баллов на награду каталога центра, выдача и отмена заказа с возвратом
// баллов лотом с исходным сроком.

type b9Env struct {
	t       *testing.T
	db      *gorm.DB
	cash    *cashier.Service
	svc     *rewards.Service
	center  int64
	student int64
	parent  int64
}

func newB9Env(t *testing.T) *b9Env {
	t.Helper()
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	cash := newCashier(db)
	e := &b9Env{t: t, db: db, cash: cash, center: center, student: students[0]}
	e.svc = rewards.NewService(rewards.NewRepository(db), identity.NewRepository(db), cash, audit.New(), idempotency.New(db))
	e.parent = e.id(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99291"+time.Now().Format("150405.000000")[7:])
	mustExecSQL(t, db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, center, e.student, e.parent)
	return e
}

func (e *b9Env) id(q string, a ...any) int64 {
	e.t.Helper()
	var v int64
	if err := e.db.Raw(q, a...).Scan(&v).Error; err != nil {
		e.t.Fatalf("%s: %v", q, err)
	}
	return v
}

func (e *b9Env) grant(points int) {
	e.t.Helper()
	if err := e.db.Transaction(func(tx *gorm.DB) error {
		_, err := e.cash.GrantPoints(context.Background(), tx, e.center, e.student, points, "test", "")
		return err
	}); err != nil {
		e.t.Fatal(err)
	}
}

func (e *b9Env) reward(price int, remaining *int) int64 {
	return e.id(`INSERT INTO rewards (center_id, name, category, price, status, remaining) VALUES (?, 'Наклейка', 'Канцелярия', ?, 'active', ?) RETURNING id`,
		e.center, price, remaining)
}

func (e *b9Env) parentRedeem(rewardID int64, key string) (rewards.OrderDTO, error) {
	return e.svc.Redeem(context.Background(), actor(), auth.RoleParent, e.parent, 0, e.student, rewardID, key)
}

func (e *b9Env) balance() int {
	return int(e.id(`SELECT COALESCE(sum(remaining), 0) FROM point_lots WHERE student_id = ? AND (expires_at IS NULL OR expires_at > now())`, e.student))
}

func intp(v int) *int { return &v }

func TestBR055_RedeemSpendsAndDecrements(t *testing.T) {
	e := newB9Env(t)
	e.grant(300)
	rid := e.reward(250, intp(3))
	o, err := e.parentRedeem(rid, "k1")
	if err != nil || o.Status != rewards.StatusPending || o.Points != 250 {
		t.Fatalf("обмен: %+v %v", o, err)
	}
	if b := e.balance(); b != 50 {
		t.Fatalf("остаток баллов %d, нужно 50", b)
	}
	if r := e.id(`SELECT remaining FROM rewards WHERE id = ?`, rid); r != 2 {
		t.Fatalf("остаток награды %d, нужно 2", r)
	}
}

func TestBR055_InsufficientOrOutOfStock(t *testing.T) {
	e := newB9Env(t)
	e.grant(100)
	_, err := e.parentRedeem(e.reward(250, nil), "k1")
	if ae := asAPIError(t, err); ae.Code != apierr.CodePointsInsufficient {
		t.Fatalf("мало баллов: %v", err)
	}
	_, err = e.parentRedeem(e.reward(10, intp(0)), "k2")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("остаток 0: %v", err)
	}
	if b := e.balance(); b != 100 {
		t.Fatalf("неудачный обмен не списывает баллы: %d", b)
	}
}

func TestBR055_IdempotentRedeem(t *testing.T) {
	e := newB9Env(t)
	e.grant(500)
	rid := e.reward(100, nil)
	a, err := e.parentRedeem(rid, "same-key")
	if err != nil {
		t.Fatal(err)
	}
	b, err := e.parentRedeem(rid, "same-key")
	if err != nil || b.ID != a.ID {
		t.Fatalf("повтор с тем же ключом — прежний заказ: %+v %v", b, err)
	}
	if bal := e.balance(); bal != 400 {
		t.Fatalf("баллы списаны один раз: %d", bal)
	}
}

func TestBR055_LastUnitConcurrent(t *testing.T) {
	e := newB9Env(t)
	e.grant(1000)
	rid := e.reward(10, intp(1))
	var wg sync.WaitGroup
	errs := make([]error, 5)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.parentRedeem(rid, "race-"+string(rune('a'+i)))
		}(i)
	}
	wg.Wait()
	ok := 0
	for _, err := range errs {
		if err == nil {
			ok++
		}
	}
	if ok != 1 || e.id(`SELECT remaining FROM rewards WHERE id = ?`, rid) != 0 || e.balance() != 990 {
		t.Fatalf("последняя единица: успешных %d, остаток награды %d, баллы %d", ok, e.id(`SELECT remaining FROM rewards WHERE id = ?`, rid), e.balance())
	}
}

func TestBR055_CancelRestoresLotWithOriginalExpiry(t *testing.T) {
	e := newB9Env(t)
	ctx := context.Background()
	e.grant(200)
	expiry := e.id(`SELECT extract(epoch FROM expires_at)::bigint FROM point_lots WHERE student_id = ? ORDER BY id LIMIT 1`, e.student)
	rid := e.reward(150, intp(5))
	o, err := e.parentRedeem(rid, "k1")
	if err != nil {
		t.Fatal(err)
	}
	_, err = e.svc.Cancel(ctx, actor(), e.center, o.ID, "")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
		t.Fatalf("отмена без причины: %v", err)
	}
	c, err := e.svc.Cancel(ctx, actor(), e.center, o.ID, "Награды нет в наличии")
	if err != nil || c.Status != rewards.StatusCancelled {
		t.Fatalf("отмена: %+v %v", c, err)
	}
	if b := e.balance(); b != 200 {
		t.Fatalf("баллы возвращены: %d", b)
	}
	restored := e.id(`SELECT extract(epoch FROM expires_at)::bigint FROM point_lots WHERE student_id = ? ORDER BY id DESC LIMIT 1`, e.student)
	if restored != expiry {
		t.Fatalf("возвратный лот с исходным сроком: %d, нужно %d", restored, expiry)
	}
	if r := e.id(`SELECT remaining FROM rewards WHERE id = ?`, rid); r != 5 {
		t.Fatalf("остаток награды восстановлен: %d", r)
	}
	if _, err := e.svc.Cancel(ctx, actor(), e.center, o.ID, "Повтор отмены"); err != nil {
		t.Fatalf("повтор отмены — прежний результат: %v", err)
	}
	if b := e.balance(); b != 200 {
		t.Fatalf("повтор отмены не возвращает баллы дважды: %d", b)
	}
}

func TestBR055_IssuedCannotBeCancelled(t *testing.T) {
	e := newB9Env(t)
	ctx := context.Background()
	e.grant(100)
	o, err := e.parentRedeem(e.reward(50, nil), "k1")
	if err != nil {
		t.Fatal(err)
	}
	if i, err := e.svc.Issue(ctx, actor(), e.center, o.ID); err != nil || i.Status != rewards.StatusIssued {
		t.Fatalf("выдача: %+v %v", i, err)
	}
	_, err = e.svc.Cancel(ctx, actor(), e.center, o.ID, "Передумали")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
		t.Fatalf("отмена выданного: %v", err)
	}
	page, err := e.svc.CenterOrders(ctx, e.center, rewards.StatusIssued, httpx.Page{Page: 1, PageSize: 10})
	if err != nil || page.Total != 1 {
		t.Fatalf("очередь заказов: %+v %v", page, err)
	}
}

func TestBR055_CatalogAndForeignChild(t *testing.T) {
	e := newB9Env(t)
	ctx := context.Background()
	e.grant(70)
	e.reward(50, intp(2))
	e.id(`INSERT INTO rewards (center_id, name, category, price, status) VALUES (?, 'Скрытая', 'Прочее', 10, 'archived') RETURNING id`, e.center)
	cat, err := e.svc.Catalog(ctx, auth.RoleParent, e.parent, 0, e.student)
	if err != nil || len(cat.Items) != 1 || cat.Balance != 70 {
		t.Fatalf("каталог ребёнка — только активные награды, баланс баллов: %+v %v", cat, err)
	}
	other := e.id(`SELECT id FROM students WHERE center_id = ? AND id <> ? LIMIT 1`, e.center, e.student)
	_, err = e.svc.Catalog(ctx, auth.RoleParent, e.parent, 0, other)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок: %v", err)
	}
}

// BR-055: разные ученики одновременно берут последнюю единицу — успешен ровно один, остальные получают 409
// (а не внутреннюю ошибку на ограничении остатка).
func TestBR055_LastUnitDifferentStudents(t *testing.T) {
	e := newB9Env(t)
	ctx := context.Background()
	other := e.id(`SELECT id FROM students WHERE center_id = ? AND id <> ? LIMIT 1`, e.center, e.student)
	for _, sid := range []int64{e.student, other} {
		if err := e.db.Transaction(func(tx *gorm.DB) error {
			_, err := e.cash.GrantPoints(ctx, tx, e.center, sid, 100, "test", "")
			return err
		}); err != nil {
			t.Fatal(err)
		}
	}
	rid := e.reward(10, intp(1))
	var wg sync.WaitGroup
	errs := make([]error, 6)
	for i := range errs {
		sid := e.student
		if i%2 == 1 {
			sid = other
		}
		wg.Add(1)
		go func(i int, sid int64) {
			defer wg.Done()
			_, errs[i] = e.svc.Redeem(ctx, actor(), auth.RoleStudent, e.parent, e.center, sid, rid, "")
		}(i, sid)
	}
	wg.Wait()
	ok := 0
	for _, err := range errs {
		if err == nil {
			ok++
			continue
		}
		if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict {
			t.Fatalf("проигравший должен получить CONFLICT, got %v", err)
		}
	}
	if ok != 1 {
		t.Fatalf("успешных обменов %d, нужен ровно один", ok)
	}
}

// BR-055 через HTTP: владелец заводит награду с остатком, родитель обменивает баллы (Idempotency-Key),
// повтор с тем же ключом не списывает второй раз, владелец выдаёт заказ.
func TestBR055_RewardsHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	var sid int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid)
	if err := e.db.Transaction(func(tx *gorm.DB) error {
		_, err := newCashier(e.db).GrantPoints(context.Background(), tx, e.center, sid, 120, "test", "")
		return err
	}); err != nil {
		t.Fatal(err)
	}
	var acc int64
	e.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99292"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, e.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, e.center, sid, acc)
	cid := strconv.FormatInt(e.center, 10)
	owner, _, _ := e.tokens.Issue(auth.User{ID: 1, Login: "own", Role: auth.RoleCenterAdmin, Name: "Владелец", TenantID: &e.center, Active: true})
	code, body := e.call(owner, http.MethodPost, "/centers/"+cid+"/rewards", `{"name":"Блокнот","category":"Канцелярия","price":100,"remaining":2,"description":"Блокнот с логотипом"}`)
	if code != http.StatusOK || !strings.Contains(body, `"remaining":2`) {
		t.Fatalf("награда: %d %s", code, body)
	}
	var rw struct {
		ID int64 `json:"id"`
	}
	decodeBody(t, []byte(body), &rw)
	parent, _, _ := e.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: e.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000095"})
	path := "/me/children/" + strconv.FormatInt(sid, 10) + "/rewards/" + strconv.FormatInt(rw.ID, 10) + "/redeem"
	var order struct {
		ID int64 `json:"id"`
	}
	for i := 0; i < 2; i++ {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, path, nil)
		req.Header.Set("Authorization", "Bearer "+parent)
		req.Header.Set("Idempotency-Key", "redeem-once")
		e.engine.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("обмен %d: %d %s", i, w.Code, w.Body.String())
		}
		decodeBody(t, w.Body.Bytes(), &order)
	}
	var lots int64
	e.db.Raw(`SELECT COALESCE(sum(remaining), 0) FROM point_lots WHERE student_id = ?`, sid).Scan(&lots)
	if lots != 20 {
		t.Fatalf("баллы списаны один раз: осталось %d, нужно 20", lots)
	}
	if code, body = e.call(owner, http.MethodPost, "/centers/"+cid+"/reward-orders/"+strconv.FormatInt(order.ID, 10)+"/issue", ``); code != http.StatusOK || !strings.Contains(body, `"status":"issued"`) {
		t.Fatalf("выдача: %d %s", code, body)
	}
}
