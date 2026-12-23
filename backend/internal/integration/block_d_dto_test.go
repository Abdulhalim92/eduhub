package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/sms"
	"github.com/line/eduhub-backend/pkg/money"
)

// D1: списки начислений и оплат содержат имя ученика и название группы.
func TestChargeAndPaymentDTOHaveNames(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	teacher, err := cab.AddStaff(ctx, actor(), center, staffReq(1, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	grp, err := cab.GroupCreate(ctx, center, groupInput(teacher.Staff.ID, "Пн, Ср, Пт", "09:00"))
	if err != nil {
		t.Fatal(err)
	}
	stud, err := cab.AddStudent(ctx, actor(), center, cabinet.AddStudentRequest{Name: "Иван Иванов", Phone: "+992900000001", Login: "stud01"})
	if err != nil {
		t.Fatal(err)
	}

	mustExec(t, db, &cashier.Charge{
		CenterID: center, StudentID: stud.Student.ID, GroupID: grp.ID, Period: time.Now().UTC(),
		BaseDiram: money.FromSomoni(100), TotalDiram: money.FromSomoni(100), Source: "manual",
	})
	gid := grp.ID
	mustExec(t, db, &cashier.Payment{
		CenterID: center, StudentID: stud.Student.ID, GroupID: &gid, Purpose: "month",
		AmountDiram: money.FromSomoni(100), FinalDiram: money.FromSomoni(100), Method: "cash",
		Status: "paid", ReceiptNo: "R-1", CashierName: "Касса",
	})

	csvc := newCashier(db)
	charges, err := csvc.ListCharges(ctx, center, 0, "")
	if err != nil {
		t.Fatal(err)
	}
	if len(charges) != 1 || charges[0].StudentName != "Иван Иванов" || charges[0].GroupName != grp.Name {
		t.Fatalf("начисление должно содержать имя ученика и название группы: %+v", charges)
	}
	payments, err := csvc.ListPayments(ctx, center, "")
	if err != nil {
		t.Fatal(err)
	}
	if len(payments) != 1 || payments[0].StudentName != "Иван Иванов" || payments[0].GroupName != grp.Name {
		t.Fatalf("оплата должна содержать имя ученика и название группы: %+v", payments)
	}
}

// D2: settlement содержит проводки (ledger) и остаток SMS.
func TestSettlementHasLedgerAndSMSBalance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 500, 0, 0) // стартовый баланс пишет проводку topup

	mustExec(t, db, &sms.Package{ID: "p1", SMS: 1000, PriceDiram: money.FromSomoni(100), Active: true})
	mustExec(t, db, &sms.Sale{ID: "S-1", CenterID: center, PackageID: "p1", SMS: 1000, Remaining: 250, PriceDiram: money.FromSomoni(100), Status: "paid"})

	s, err := newBilling(db).Settlement(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if len(s.Ledger) == 0 {
		t.Fatal("settlement.ledger должен содержать проводки по балансу")
	}
	if s.SMSBalance != 250 {
		t.Fatalf("settlement.smsBalance=%d, ожидалось 250", s.SMSBalance)
	}
}

// D3: запрос пополнения в settlement содержит название центра.
func TestTopUpRequestDTOHasCenterName(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	if _, err := newBilling(db).RequestTopUp(ctx, actor(), center, billing.TopUpRequestInput{Amount: money.FromSomoni(100), Note: "тест"}); err != nil {
		t.Fatal(err)
	}
	s, err := newBilling(db).Settlement(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if len(s.TopUpRequests) != 1 || s.TopUpRequests[0].CenterName == "" {
		t.Fatalf("запрос пополнения должен содержать centerName: %+v", s.TopUpRequests)
	}
}

// D4: дашборд отдаёт число заблокированных центров в attention.
func TestDashboardAttentionBlocked(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()
	now := time.Now().UTC()
	far := now.AddDate(0, 0, 50)

	seedCenter(t, db, &centers.Center{Name: "Активный", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})
	seedCenter(t, db, &centers.Center{Name: "Заблок 1", Status: "blocked", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})
	seedCenter(t, db, &centers.Center{Name: "Заблок 2", Status: "blocked", StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1, LastLoginAt: &now, ExpiresAt: &far})

	res, err := newOverview(db).Dashboard(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if res.Attention.Blocked != 2 {
		t.Fatalf("attention.blocked=%d, ожидалось 2", res.Attention.Blocked)
	}
}
