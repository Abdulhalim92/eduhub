package integration_test

import (
	"encoding/json"
	"strconv"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

type incomeBody struct {
	Period   string `json:"period"`
	Accruals []struct {
		TeacherID int64        `json:"teacherId"`
		Amount    money.Somoni `json:"amount"`
	} `json:"accruals"`
	Entries []struct {
		TeacherID int64        `json:"teacherId"`
		Kind      string       `json:"kind"`
		Amount    money.Somoni `json:"amount"`
	} `json:"entries"`
	Net money.Somoni `json:"net"`
}

// LRN-TCH / CTR-PAY-010/030: преподаватель видит только свои начисления, записи и выплаты.
func TestTeacherIncomeSelfOnly(t *testing.T) {
	e := newTeacherEnv(t)
	cash := newCashier(e.db)
	jsvc := newJournal(e.db)
	ctx := t.Context()

	lessonOn := func(date string) int64 {
		l, err := jsvc.OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: date})
		if err != nil {
			t.Fatal(err)
		}
		return l.ID
	}
	l1, l2, l3 := e.lesson, lessonOn("2026-01-12"), lessonOn("2026-01-19")
	acc := func(teacher, lesson int64, somoni int64, at string) {
		if err := e.db.Exec(`INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, amount_somoni, scheme_type, at)
			VALUES (?, ?, ?, ?, 'fixed', ?)`, e.center, teacher, lesson, money.FromSomoni(somoni), at).Error; err != nil {
			t.Fatal(err)
		}
	}
	acc(e.tid, l1, 300, "2026-03-10T10:00:00Z")
	acc(e.tid, l2, 999, "2026-04-02T10:00:00Z") // другой месяц
	acc(e.other, l3, 777, "2026-03-11T10:00:00Z")

	entry := func(teacher int64, kind string, somoni int64) {
		if _, err := cash.CreateSalaryEntry(ctx, actor(), e.center, cashier.CreateSalaryEntryRequest{
			TeacherID: teacher, Kind: kind, Amount: money.FromSomoni(somoni), Period: "2026-03", Reason: "тест"}); err != nil {
			t.Fatal(err)
		}
	}
	entry(e.tid, cashier.SalaryBonus, 100)
	entry(e.tid, cashier.SalaryFine, 20)
	entry(e.other, cashier.SalaryBonus, 5)

	payout := func(teacher int64, period string, somoni int64) {
		if err := e.db.Exec(`INSERT INTO salary_payouts (center_id, teacher_id, period, amount_somoni, paid_by)
			VALUES (?, ?, ?, ?, 'x')`, e.center, teacher, period+"-01", money.FromSomoni(somoni)).Error; err != nil {
			t.Fatal(err)
		}
	}
	payout(e.tid, "2026-02", 50)
	payout(e.other, "2026-03", 500)

	own := e.token(e.center, &e.tid)
	code, body := e.call(own, "GET", "/me/teacher/salary/accruals?period=2026-03", "")
	if code != 200 {
		t.Fatalf("accruals: %d %s", code, body)
	}
	var inc incomeBody
	if err := json.Unmarshal([]byte(body), &inc); err != nil {
		t.Fatal(err)
	}
	if inc.Period != "2026-03" || len(inc.Accruals) != 1 || inc.Accruals[0].TeacherID != e.tid ||
		inc.Accruals[0].Amount != money.FromSomoni(300) || len(inc.Entries) != 2 {
		t.Fatalf("неожиданный ответ: %s", body)
	}
	for _, en := range inc.Entries {
		if en.TeacherID != e.tid {
			t.Fatalf("чужая запись: %s", body)
		}
	}
	if inc.Net != money.FromSomoni(380) {
		t.Fatalf("net = %v, ожидалось 380 (%s)", inc.Net, body)
	}

	// Итог совпадает с ведомостью администратора (выплата считает ту же формулу).
	pay, err := cash.MarkSalaryPayout(ctx, actor(), e.center, cashier.PayoutRequest{TeacherID: e.tid, Period: "2026-03", Method: cashier.PayoutCash, ReceiptNote: "Расписка"}, "")
	if err != nil {
		t.Fatal(err)
	}
	if pay.Amount != inc.Net {
		t.Fatalf("выплата %d != net %d", pay.Amount, inc.Net)
	}

	code, body = e.call(own, "GET", "/me/teacher/salary/payouts", "")
	if code != 200 {
		t.Fatalf("payouts: %d %s", code, body)
	}
	var payouts []struct {
		TeacherID int64        `json:"teacherId"`
		Period    string       `json:"period"`
		Amount    money.Somoni `json:"amount"`
	}
	if err := json.Unmarshal([]byte(body), &payouts); err != nil {
		t.Fatal(err)
	}
	if len(payouts) != 2 || payouts[0].Period != "2026-03" || payouts[1].Period != "2026-02" ||
		payouts[0].TeacherID != e.tid || payouts[1].TeacherID != e.tid {
		t.Fatalf("выплаты: %s", body)
	}
	if strings.Contains(body, "channel") || strings.Contains(body, "requisites") {
		t.Fatalf("лишние поля: %s", body)
	}

	// Другой преподаватель того же центра видит только своё.
	oth := e.token(e.center, &e.other)
	_, body = e.call(oth, "GET", "/me/teacher/salary/payouts", "")
	if strings.Count(body, `"teacherId":`+strconv.FormatInt(e.tid, 10)) != 0 || strings.Count(body, `"teacherId"`) != 1 {
		t.Fatalf("утечка выплат: %s", body)
	}

	// Другой центр с тем же StaffID: ничего не видно.
	otherCenter := makeCenter(t, e.db, "pro", 0, 0, 0)
	foreign := e.token(otherCenter, &e.tid)
	_, body = e.call(foreign, "GET", "/me/teacher/salary/payouts", "")
	if strings.TrimSpace(body) != "[]" {
		t.Fatalf("чужой центр: %s", body)
	}
	_, body = e.call(foreign, "GET", "/me/teacher/salary/accruals?period=2026-03", "")
	if err := json.Unmarshal([]byte(body), &inc); err != nil || len(inc.Accruals) != 0 || len(inc.Entries) != 0 || inc.Net != 0 {
		t.Fatalf("чужой центр accruals: %s", body)
	}
}

func TestTeacherIncomeGuards(t *testing.T) {
	e := newTeacherEnv(t)
	own := e.token(e.center, &e.tid)
	adm, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleCenterAdmin, Name: "А", Phone: "+992900000002"})
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name, tok, path string
		want            int
	}{
		{"неверный период", own, "/me/teacher/salary/accruals?period=2026-13", 400},
		{"мусор в периоде", own, "/me/teacher/salary/accruals?period=abc", 400},
		{"без периода", own, "/me/teacher/salary/accruals", 200},
		{"без StaffID accruals", e.token(e.center, nil), "/me/teacher/salary/accruals", 403},
		{"без StaffID payouts", e.token(e.center, nil), "/me/teacher/salary/payouts", 403},
		{"админ accruals", adm, "/me/teacher/salary/accruals", 403},
		{"админ payouts", adm, "/me/teacher/salary/payouts", 403},
	} {
		if code, body := e.call(tc.tok, "GET", tc.path, ""); code != tc.want {
			t.Errorf("%s: %d (want %d) %s", tc.name, code, tc.want, body)
		}
	}
}
