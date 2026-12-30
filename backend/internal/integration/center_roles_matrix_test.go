package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"testing"
)

// roleMatrix — эталон доступа кабинета центра (docs/spec 01-roles, BR-038/BR-054):
// O — только владелец, A — владелец и администратор, K — владелец, администратор и кассир,
// P — маршрут платформы (центр-роли закрыты).
const roleMatrix = `
K GET /centers/:id/profile
A GET /centers/:id/people, GET /centers/:id/dashboard, GET /centers/:id/schedule, GET /centers/:id/staff, POST /centers/:id/staff, DELETE /centers/:id/staff/:sid, POST /centers/:id/staff/invites, GET /centers/:id/staff/invites, POST /centers/:id/staff/invites/:iid/revoke, GET /centers/:id/rooms, POST /centers/:id/rooms, PATCH /centers/:id/rooms/:rid, GET /centers/:id/schedule/exceptions, POST /centers/:id/schedule/exceptions, DELETE /centers/:id/schedule/exceptions/:eid
A GET /centers/:id/users, POST /centers/:id/students, PATCH /centers/:id/students/:sid/status
A GET /centers/:id/groups, GET /centers/:id/groups/:gid, POST /centers/:id/groups, PATCH /centers/:id/groups/:gid, POST /centers/:id/groups/:gid/students, DELETE /centers/:id/groups/:gid/students/:sid
A POST /centers/:id/access, GET /centers/:id/rewards, GET /centers/:id/coin-rules
O POST /centers/:id/rewards, PATCH /centers/:id/rewards/:rid, POST /centers/:id/coin-rules, PATCH /centers/:id/coin-rules/:crid, GET /centers/:id/analytics, POST /centers/:id/students/:sid/coin
A GET /centers/:id/groups/:gid/lessons, POST /centers/:id/groups/:gid/lessons, GET /centers/:id/lessons/:lid, POST /centers/:id/lessons/:lid/substitute
A GET /centers/:id/groups/:gid/point-budget, PUT /centers/:id/groups/:gid/point-budget, GET /centers/:id/grade-scale
O POST /centers/:id/groups/:gid/points
A POST /centers/:id/tests, GET /centers/:id/tests/:tid, POST /centers/:id/tests/:tid/submit
K GET /centers/:id/payments/:pid/receipt.pdf, GET /centers/:id/cash/settings, POST /centers/:id/cash/shifts, GET /centers/:id/cash/shifts/current, POST /centers/:id/cash/shifts/:sid/close, GET /centers/:id/cash/shifts/:sid
K POST /centers/:id/payments, GET /centers/:id/payments, POST /centers/:id/points/pay, GET /centers/:id/reports/debtors
K GET /centers/:id/transfer-requests, POST /centers/:id/transfer-requests/:rid/confirm, POST /centers/:id/transfer-requests/:rid/reject
O PUT /centers/:id/cash/settings, PUT /centers/:id/grade-scale, GET /centers/:id/audit, GET /centers/:id/invoices/:invId/invoice.pdf, GET /centers/:id/invoices/:invId/act.pdf, GET /centers/:id/salary/teachers/:sid/statement.pdf, GET /centers/:id/contract-template, PUT /centers/:id/contract-template, GET /centers/:id/salary/schemes, PUT /centers/:id/salary/schemes, GET /centers/:id/salary/accruals, POST /centers/:id/salary/entries, GET /centers/:id/salary/entries, POST /centers/:id/salary/payouts, GET /centers/:id/salary/payouts, GET /centers/:id/salary/payout-methods/:sid
A POST /centers/:id/payments/:pid/refund, POST /centers/:id/payments/:pid/reconcile
A POST /centers/:id/expenses, GET /centers/:id/expenses, POST /centers/:id/expenses/:eid/reverse
O GET /centers/:id/expenses/recurring, POST /centers/:id/expenses/recurring, POST /centers/:id/expenses/recurring/:rid/disable, POST /centers/:id/expenses/recurring/run, GET /centers/:id/reports/profit, POST /centers/:id/points/burn
A POST /centers/:id/charges, GET /centers/:id/charges, PATCH /centers/:id/charges/:cid, POST /centers/:id/charges/generate, POST /centers/:id/students/:sid/transfer-debt
A GET /centers/:id/discount-rules, GET /centers/:id/students/:sid/discounts, POST /centers/:id/students/:sid/discounts, POST /centers/:id/students/:sid/family-discounts, POST /centers/:id/discount-assignments/:aid/revoke
O POST /centers/:id/discount-rules, POST /centers/:id/discount-rules/:rid/archive
A GET /centers/:id/leads, POST /centers/:id/leads, POST /centers/:id/leads/:lid/:action
A POST /centers/:id/files, POST /centers/:id/files/:fid/confirm, GET /centers/:id/files/:fid/download, GET /centers/:id/files, DELETE /centers/:id/files/:fid
A POST /centers/:id/assets, GET /centers/:id/assets, POST /centers/:id/assets/:aid/issue, POST /centers/:id/asset-issues/:iid/return, GET /centers/:id/asset-issues
O POST /centers/:id/acquiring/connections, GET /centers/:id/acquiring/connections, GET /centers/:id/acquiring/unmatched
A GET /centers/:id/branches, PUT /centers/:id/branches/:bid
O POST /centers/:id/branches
A GET /centers/:id/courses, GET /centers/:id/courses/catalog, POST /centers/:id/courses, GET /centers/:id/course-requests
A GET /centers/:id/courses/:cid/permissions, POST /centers/:id/courses/:cid/permissions, DELETE /centers/:id/courses/:cid/permissions/:sid, PUT /centers/:id/groups/:gid/course, DELETE /centers/:id/groups/:gid/course
O POST /centers/:id/course-requests, DELETE /centers/:id/course-requests/:rid, POST /centers/:id/course-requests/:rid/pay-online
A GET /centers/:id/students/:sid/guardians, POST /centers/:id/students/:sid/guardians, DELETE /centers/:id/students/:sid/guardians/:aid
A GET /centers/:id/nps, GET /centers/:id/ratings
A GET /centers/:id/reward-orders, POST /centers/:id/reward-orders/:oid/issue, POST /centers/:id/reward-orders/:oid/cancel
O GET /centers/:id/settlement, POST /centers/:id/invoices/:invId/pay-online, POST /centers/:id/invoices/:invId/pay-from-balance, POST /centers/:id/topup-request
P GET /centers/:id, PUT /centers/:id/manager, POST /centers/:id/contact, POST /centers/:id/admin-access, POST /centers/:id/status
P GET /centers/:id/integrations, PUT /centers/:id/integrations/:kind
P GET /centers/:id/finance, POST /centers/:id/balance/top-up, POST /centers/:id/balance/reverse, PUT /centers/:id/overdraft
P GET /centers/:id/plan-change, POST /centers/:id/plan-change, POST /centers/:id/invoice
`

func parseRoleMatrix() map[string]string {
	out := map[string]string{}
	for _, line := range strings.Split(strings.TrimSpace(roleMatrix), "\n") {
		kind, rest := line[:1], line[2:]
		for _, item := range strings.Split(rest, ",") {
			out[strings.TrimSpace(item)] = kind
		}
	}
	return out
}

// TestRoles_CenterRoutesMatrix перебирает все маршруты /centers/:id* × роли центра и проверяет полноту эталона.
func TestRoles_CenterRoutesMatrix(t *testing.T) {
	h := newRolesHarness(t)
	ref := parseRoleMatrix()
	center := strconv.FormatInt(h.center, 10)
	type actor struct {
		name, token string
		rank        int // 1 — владелец, 2 — администратор, 3 — кассир
	}
	actors := []actor{
		{"center_admin", h.webOwner, 1}, {"owner", h.owner, 1}, {"admin", h.adminA, 2}, {"cashier", h.cashierA, 3},
	}
	need := map[string]int{"O": 1, "A": 2, "K": 3, "P": 0}
	seen := map[string]bool{}
	n := 0
	for _, rt := range h.engine.Routes() {
		if !strings.HasPrefix(rt.Path, "/centers/:id") {
			continue
		}
		key := rt.Method + " " + rt.Path
		kind, ok := ref[key]
		if !ok {
			t.Errorf("маршрут %s отсутствует в эталонной матрице", key)
			continue
		}
		seen[key] = true
		path := strings.Replace(rt.Path, ":id", center, 1)
		for strings.Contains(path, ":") {
			i := strings.Index(path, ":")
			j := strings.Index(path[i:], "/")
			if j < 0 {
				path = path[:i] + "999999"
			} else {
				path = path[:i] + "999999" + path[i+j:]
			}
		}
		for _, a := range actors {
			code, _ := h.do(a.token, rt.Method, path, "")
			n++
			if kind != "P" && a.rank <= need[kind] {
				if code == http.StatusForbidden {
					t.Errorf("%s %s: роль %s должна проходить, got 403", rt.Method, rt.Path, a.name)
				}
			} else if code != http.StatusForbidden {
				t.Errorf("%s %s: роль %s должна получать 403, got %d", rt.Method, rt.Path, a.name, code)
			}
		}
	}
	for key := range ref {
		if !seen[key] {
			t.Errorf("эталон содержит несуществующий маршрут %s", key)
		}
	}
	if n == 0 {
		t.Fatal("маршруты не найдены")
	}
}
