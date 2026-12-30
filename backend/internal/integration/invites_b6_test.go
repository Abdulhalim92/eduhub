package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/invites"
	"github.com/line/eduhub-backend/internal/modules/planlimits"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// B6 (BR-041, SYS-ACC-040, BR-023, BR-044): приглашение в штат по логину существующего аккаунта; приглашённый
// резервирует место по лимиту наравне с активным; 7 дней на ответ; права — только после принятия.

type b6Env struct {
	*b10Env
	svc    *invites.Service
	branch int64
	limit  int
}

func newB6Env(t *testing.T) *b6Env {
	t.Helper()
	base := newB10Env(t)
	e := &b6Env{b10Env: base, svc: invites.NewService(invites.NewRepository(base.db), audit.New())}
	e.branch = base.id(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'Филиал Б6', FALSE) RETURNING id`, base.center)
	e.db.Raw(`SELECT p.limit_staff FROM centers c JOIN plans p ON p.id = c.plan_id WHERE c.id = ?`, base.center).Scan(&e.limit)
	return e
}

// freeSeats оставляет в лимите ровно n свободных мест.
func (e *b6Env) freeSeats(n int) {
	mustExecSQL(e.t, e.db, `UPDATE centers SET staff_used = ? WHERE id = ?`, e.limit-n, e.center)
}

func (e *b6Env) person(prefix string) (int64, string) {
	id := e.account(prefix)
	var phone string
	e.db.Raw(`SELECT phone FROM accounts WHERE id = ?`, id).Scan(&phone)
	return id, phone
}

func (e *b6Env) invite(phone, role string, branch *int64) (invites.InviteDTO, error) {
	return e.svc.Create(context.Background(), actor(), e.center, invites.CreateRequest{Phone: phone, Role: role, BranchID: branch})
}

func TestBR041_InviteReservesSeat(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(1)
	a, phoneA := e.person("+99271")
	_, phoneB := e.person("+99272")
	inv, err := e.invite(phoneA, "teacher", nil)
	if err != nil || inv.Status != invites.StatusInvited {
		t.Fatalf("приглашение: %+v, %v", inv, err)
	}
	// Место занято приглашённым: второе приглашение и прямое добавление отклоняются.
	if _, err := e.invite(phoneB, "teacher", nil); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("приглашение сверх лимита — 409, получено %v", err)
	}
	if _, err := newCabinet(e.db).AddStaff(context.Background(), actor(), e.center, staffReq(7, cabinet.RoleTeacher)); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("добавление сверх лимита с учётом приглашённых — 409, получено %v", err)
	}
	// Отклонение освобождает место; права до принятия не действуют.
	var m int64
	e.db.Raw(`SELECT count(*) FROM memberships WHERE account_id = ? AND tenant_id = ?`, a, e.center).Scan(&m)
	if m != 0 {
		t.Fatal("до принятия членства быть не должно")
	}
	if err := e.svc.Decline(context.Background(), actor(), a, inv.ID); err != nil {
		t.Fatalf("отклонение: %v", err)
	}
	if _, err := e.invite(phoneB, "teacher", nil); err != nil {
		t.Fatalf("после отклонения место свободно: %v", err)
	}
}

func TestBR041_AcceptCreatesMembership(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(3)
	ctx := context.Background()
	a, phone := e.person("+99273")
	inv, err := e.invite(phone, "cashier", &e.branch)
	if err != nil {
		t.Fatal(err)
	}
	mine, err := e.svc.Mine(ctx, a)
	if err != nil || len(mine) != 1 || mine[0].Role != "cashier" || mine[0].BranchName != "Филиал Б6" || mine[0].CenterName == "" || mine[0].ExpiresAt.Sub(mine[0].InvitedAt) != 7*24*time.Hour {
		t.Fatalf("входящие приглашения (центр, роль, филиал, срок): %+v, %v", mine, err)
	}
	// Чужое приглашение принять нельзя.
	if _, err := e.svc.Accept(ctx, actor(), e.parent, inv.ID); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужое приглашение — 404, получено %v", err)
	}
	var usedBefore int
	e.db.Raw(`SELECT staff_used FROM centers WHERE id = ?`, e.center).Scan(&usedBefore)
	got, err := e.svc.Accept(ctx, actor(), a, inv.ID)
	if err != nil || got.Status != invites.StatusAccepted {
		t.Fatalf("принятие: %+v, %v", got, err)
	}
	var row struct {
		Status   string
		BranchID *int64
	}
	e.db.Raw(`SELECT status, branch_id FROM memberships WHERE account_id = ? AND tenant_id = ? AND role = 'cashier'`, a, e.center).Scan(&row)
	if row.Status != "active" || row.BranchID == nil || *row.BranchID != e.branch {
		t.Fatalf("членство после принятия: %+v", row)
	}
	var staff int64
	e.db.Raw(`SELECT count(*) FROM staff WHERE center_id = ? AND account_id = ? AND role = 'cashier' AND status = 'active'`, e.center, a).Scan(&staff)
	var usedAfter int
	e.db.Raw(`SELECT staff_used FROM centers WHERE id = ?`, e.center).Scan(&usedAfter)
	if staff != 1 || usedAfter != usedBefore+1 {
		t.Fatalf("сотрудник после принятия: %d, мест %d → %d", staff, usedBefore, usedAfter)
	}
	if _, err := e.svc.Accept(ctx, actor(), a, inv.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повторное принятие — 409, получено %v", err)
	}
	var n int64
	e.db.Raw(`SELECT count(*) FROM audit_log WHERE action IN ('staff.invite.created', 'staff.invite.accepted')`).Scan(&n)
	if n != 2 {
		t.Fatalf("записей аудита приглашения %d, нужно 2", n)
	}
}

func TestBR041_InviteRules(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(5)
	ctx := context.Background()
	_, phone := e.person("+99274")
	if _, err := e.invite("+992 99 999 99 99", "teacher", nil); asAPIError(t, err).Fields["phone"] == "" {
		t.Fatalf("аккаунт не найден — fields.phone, получено %v", err)
	}
	if _, err := e.invite(phone, "owner", nil); asAPIError(t, err).Fields["role"] == "" {
		t.Fatalf("роль владельца не приглашается — fields.role, получено %v", err)
	}
	if _, err := e.invite(phone, "admin", nil); asAPIError(t, err).Fields["branchId"] == "" {
		t.Fatalf("администратор без филиала — fields.branchId, получено %v", err)
	}
	foreign := e.id(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'Чужой', TRUE) RETURNING id`, makeCenter(t, e.db, "pro", 0, 0, 0))
	if _, err := e.invite(phone, "admin", &foreign); asAPIError(t, err).Fields["branchId"] == "" {
		t.Fatalf("филиал другого центра — fields.branchId, получено %v", err)
	}
	inv, err := e.invite(phone, "teacher", nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.invite(phone, "teacher", nil); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повторное приглашение того же человека — 409, получено %v", err)
	}
	// Сотрудник центра уже в штате — приглашать нельзя (преподаватель группы связан с аккаунтом).
	tAcc, tPhone := e.person("+99275")
	mustExecSQL(t, e.db, `UPDATE staff SET account_id = ?, phone = ? WHERE id = ?`, tAcc, tPhone, e.tid)
	if _, err := e.invite(tPhone, "cashier", &e.branch); asAPIError(t, err).Fields["phone"] == "" {
		t.Fatalf("уже сотрудник — fields.phone, получено %v", err)
	}
	// Отзыв: из входящих исчезает, принять нельзя; повторный отзыв — 409.
	if _, err := e.svc.Revoke(ctx, actor(), e.center, inv.ID); err != nil {
		t.Fatalf("отзыв: %v", err)
	}
	invitee := e.id(`SELECT id FROM accounts WHERE phone = ?`, phone)
	if mine, _ := e.svc.Mine(ctx, invitee); len(mine) != 0 {
		t.Fatalf("отозванное приглашение во входящих: %+v", mine)
	}
	if _, err := e.svc.Accept(ctx, actor(), invitee, inv.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("принять отозванное — 409, получено %v", err)
	}
	if _, err := e.svc.Revoke(ctx, actor(), e.center, inv.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повторный отзыв — 409, получено %v", err)
	}
}

func TestBR041_ExpiredCannotAccept(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(1)
	ctx := context.Background()
	a, phone := e.person("+99276")
	inv, err := e.invite(phone, "teacher", nil)
	if err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, e.db, `UPDATE staff_invites SET expires_at = now() - interval '1 minute' WHERE id = ?`, inv.ID)
	if _, err := e.svc.Accept(ctx, actor(), a, inv.ID); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("истёкшее приглашение — 409, получено %v", err)
	}
	// Истёкшее место уже не занимает, даже до прогона задачи.
	_, phone2 := e.person("+99277")
	if _, err := e.invite(phone2, "teacher", nil); err != nil {
		t.Fatalf("истёкшее приглашение не должно занимать место: %v", err)
	}
	n, err := e.svc.ExpireDue(ctx, time.Now())
	if err != nil || n != 1 {
		t.Fatalf("задача истечения: %d, %v", n, err)
	}
	var status string
	e.db.Raw(`SELECT status FROM staff_invites WHERE id = ?`, inv.ID).Scan(&status)
	var audits int64
	e.db.Raw(`SELECT count(*) FROM audit_log WHERE action = 'staff.invite.expired'`).Scan(&audits)
	if status != invites.StatusExpired || audits != 1 {
		t.Fatalf("после задачи: статус %s, аудит %d", status, audits)
	}
}

func TestBR041_ConcurrentInvitesRespectLimit(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(2)
	phones := make([]string, 6)
	for i := range phones {
		_, phones[i] = e.person("+9927" + strconv.Itoa(8+i%2) + strconv.Itoa(i))
	}
	var wg sync.WaitGroup
	errs := make([]error, len(phones))
	for i := range phones {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.invite(phones[i], "teacher", nil)
		}(i)
	}
	wg.Wait()
	var pending int64
	e.db.Raw(`SELECT count(*) FROM staff_invites WHERE center_id = ? AND status = 'invited'`, e.center).Scan(&pending)
	if pending != 2 {
		t.Fatalf("приглашений %d при двух свободных местах", pending)
	}
}

// Принятие и отзыв одного приглашения одновременно: ровно одно действие проходит, второе получает 409;
// членство есть тогда и только тогда, когда приглашение принято (блокировка строки приглашения).
func TestBR041_ConcurrentAcceptRevoke(t *testing.T) {
	e := newB6Env(t)
	const rounds = 8
	e.freeSeats(rounds)
	ctx := context.Background()
	for i := 0; i < rounds; i++ {
		acc, phone := e.person("+99285" + strconv.Itoa(i))
		inv, err := e.invite(phone, "teacher", nil)
		if err != nil {
			t.Fatal(err)
		}
		var wg sync.WaitGroup
		var acceptErr, revokeErr error
		wg.Add(2)
		go func() { defer wg.Done(); _, acceptErr = e.svc.Accept(ctx, actor(), acc, inv.ID) }()
		go func() { defer wg.Done(); _, revokeErr = e.svc.Revoke(ctx, actor(), e.center, inv.ID) }()
		wg.Wait()
		if (acceptErr == nil) == (revokeErr == nil) {
			t.Fatalf("раунд %d: должно пройти ровно одно действие: принятие %v, отзыв %v", i, acceptErr, revokeErr)
		}
		for _, err := range []error{acceptErr, revokeErr} {
			if err != nil && asAPIError(t, err).Code != apierr.CodeConflict {
				t.Fatalf("раунд %d: проигравшее действие — 409, получено %v", i, err)
			}
		}
		var status string
		var members int64
		e.db.Raw(`SELECT status FROM staff_invites WHERE id = ?`, inv.ID).Scan(&status)
		e.db.Raw(`SELECT count(*) FROM memberships WHERE account_id = ? AND tenant_id = ?`, acc, e.center).Scan(&members)
		if (status == invites.StatusAccepted) != (members == 1) || (acceptErr == nil) != (status == invites.StatusAccepted) {
			t.Fatalf("раунд %d: статус %s, членств %d, принятие %v", i, status, members, acceptErr)
		}
	}
}

// Срок ответа считается по часам сервиса: через 7 дней после приглашения принять нельзя.
func TestBR041_ExpiryByServiceClock(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(1)
	ctx := context.Background()
	a, phone := e.person("+99286")
	inv, err := e.invite(phone, "teacher", nil)
	if err != nil {
		t.Fatal(err)
	}
	e.svc.SetClock(func() time.Time { return inv.ExpiresAt.Add(time.Second) })
	err = e.svc.Decline(ctx, actor(), a, inv.ID)
	if ae := asAPIError(t, err); ae.Code != apierr.CodeConflict || ae.Message != "Срок приглашения истёк" {
		t.Fatalf("после срока — 409 «Срок приглашения истёк», получено %v", err)
	}
	e.svc.SetClock(func() time.Time { return inv.ExpiresAt.Add(-time.Second) })
	if err := e.svc.Decline(ctx, actor(), a, inv.ID); err != nil {
		t.Fatalf("до срока отклонение проходит: %v", err)
	}
}

func TestBR044_InvitesRevokedOnDowngrade(t *testing.T) {
	e := newB6Env(t)
	e.freeSeats(2)
	_, p1 := e.person("+99281")
	_, p2 := e.person("+99282")
	first, err := e.invite(p1, "teacher", nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.invite(p2, "teacher", nil); err != nil {
		t.Fatal(err)
	}
	var active int
	e.db.Raw(`SELECT count(*) FROM staff WHERE center_id = ? AND status = 'active'`, e.center).Scan(&active)
	// Новый лимит вмещает активных и одно приглашение: позднее приглашение отозвано, раннее остаётся.
	err = e.db.Transaction(func(tx *gorm.DB) error {
		res, err := planlimits.NewService(audit.New()).ApplyPlanLimits(context.Background(), tx, actor(), e.center,
			planlimits.Limits{Staff: active + 1, Branches: 10, StorageGB: 100}, planlimits.ReasonDowngrade)
		if err == nil && len(res.RevokedInvites) != 1 {
			t.Errorf("отозвано приглашений %d, нужно 1", len(res.RevokedInvites))
		}
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	var statuses []string
	e.db.Raw(`SELECT status FROM staff_invites WHERE center_id = ? ORDER BY id`, e.center).Scan(&statuses)
	if len(statuses) != 2 || statuses[0] != "invited" || statuses[1] != "revoked" {
		t.Fatalf("статусы приглашений после понижения: %v (первое %d)", statuses, first.ID)
	}
}

// HTTP: владелец приглашает, приглашённый видит и принимает; маршруты центра — в матрице ролей.
func TestBR041_InvitesHTTP(t *testing.T) {
	h := newRolesHarness(t)
	var acc int64
	phone := "+99285" + time.Now().Format("150405.000000")[7:]
	h.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, phone).Scan(&acc)
	base := "/centers/" + strconv.FormatInt(h.center, 10) + "/staff/invites"
	code, body := h.callS(h.owner, http.MethodPost, base, `{"phone":"`+phone+`","role":"teacher"}`)
	if code != http.StatusOK || !strings.Contains(body, `"status":"invited"`) {
		t.Fatalf("приглашение: %d %s", code, body)
	}
	if code, body := h.callS(h.owner, http.MethodGet, base, ""); code != http.StatusOK || !strings.Contains(body, phone) {
		t.Fatalf("список приглашений: %d %s", code, body)
	}
	other := makeCenter(t, h.db, "pro", 0, 0, 0)
	invitee, _, err := h.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: other, Role: auth.RoleParent, Name: "Гость", Phone: phone})
	if err != nil {
		t.Fatal(err)
	}
	code, body = h.callS(invitee, http.MethodGet, "/me/invites", "")
	if code != http.StatusOK || !strings.Contains(body, `"role":"teacher"`) {
		t.Fatalf("входящие: %d %s", code, body)
	}
	var iid int64
	h.db.Raw(`SELECT id FROM staff_invites WHERE account_id = ?`, acc).Scan(&iid)
	if code, body := h.callS(invitee, http.MethodPost, "/me/invites/"+strconv.FormatInt(iid, 10)+"/accept", ""); code != http.StatusOK || !strings.Contains(body, `"status":"accepted"`) {
		t.Fatalf("принятие: %d %s", code, body)
	}
}

func (h *rolesHarness) callS(token, method, path, body string) (int, string) {
	code, b := h.do(token, method, path, body)
	return code, string(b)
}
