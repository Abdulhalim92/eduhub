package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

func studentOverpay(t *testing.T, db *gorm.DB, studentID int64) money.Somoni {
	t.Helper()
	var d money.Somoni
	db.Raw("SELECT COALESCE(overpay_somoni,0) FROM students WHERE id = ?", studentID).Scan(&d)
	return d
}

func outstandingOf(t *testing.T, svc *cashier.Service, center, student int64, period string) money.Somoni {
	t.Helper()
	list, err := svc.ListCharges(context.Background(), center, student, period)
	if err != nil || len(list) != 1 {
		t.Fatalf("начисление ученика: %+v / %v", list, err)
	}
	return list[0].Outstanding
}

// mkCharge создаёт ручное начисление на 300 за период и возвращает его.
func mkCharge(t *testing.T, svc *cashier.Service, center, student, gid int64, period string, somoni int) {
	t.Helper()
	if _, err := svc.CreateCharge(context.Background(), actor(), center, cashier.CreateChargeRequest{
		StudentID: student, GroupID: gid, Period: period, Amount: money.FromSomoni(int64(somoni)),
	}); err != nil {
		t.Fatalf("начисление: %v", err)
	}
}

// TestCTR_FIN_020_PartialPayment — платёж меньше начисления уменьшает долг; месяц текущий → не просрочен.
func TestCTR_FIN_020_PartialPayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)

	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatalf("оплата: %v", err)
	}
	if outstandingOf(t, svc, center, students[0], period) != money.FromSomoni(200) {
		t.Fatalf("долг должен быть 200")
	}
	list, _ := svc.ListCharges(ctx, center, students[0], period)
	if list[0].Overdue {
		t.Fatal("текущий месяц не должен быть просрочен")
	}
}

// TestCTR_FIN_020_Overpayment — переплата закрывает месяц, остаток оседает лишним остатком ученика.
func TestCTR_FIN_020_Overpayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)

	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(350), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatal(err)
	}
	if outstandingOf(t, svc, center, students[0], period) != 0 {
		t.Fatal("месяц должен быть закрыт (долг 0)")
	}
	if studentOverpay(t, db, students[0]) != money.FromSomoni(50) {
		t.Fatalf("лишний остаток ученика должен быть 50, got %v", studentOverpay(t, db, students[0]))
	}
}

// TestCTR_FIN_020_AccumulatePayments — два платежа по одному начислению накапливают погашение.
func TestCTR_FIN_020_AccumulatePayments(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	pay := func(somoni int64) {
		if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
			StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(somoni), Method: cashier.MethodCash, Period: period,
		}, ""); err != nil {
			t.Fatal(err)
		}
	}
	pay(100)
	pay(100)
	if outstandingOf(t, svc, center, students[0], period) != money.FromSomoni(100) {
		t.Fatalf("после 100+100 долг должен быть 100, got %v", outstandingOf(t, svc, center, students[0], period))
	}
}

// TestCTR_FIN_020_NoChargeForPeriod — оплата за месяц без начисления отклонена.
func TestCTR_FIN_020_NoChargeForPeriod(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: "2026-07",
	}, ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("оплата за месяц без начисления должна отклоняться")
	}
}

// TestCTR_FIN_020_IdempotentPeriodPayment — повтор с тем же ключом не гасит начисление дважды.
func TestCTR_FIN_020_IdempotentPeriodPayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	req := cashier.ChargeRequest{StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: period}
	p1, err := svc.Charge(ctx, actor(), center, req, "k-alloc")
	if err != nil {
		t.Fatal(err)
	}
	p2, err := svc.Charge(ctx, actor(), center, req, "k-alloc")
	if err != nil || p2.ID != p1.ID {
		t.Fatalf("повтор ключа должен вернуть тот же платёж: %+v / %v", p2, err)
	}
	if outstandingOf(t, svc, center, students[0], period) != money.FromSomoni(200) {
		t.Fatalf("повтор не должен гасить дважды, долг должен быть 200, got %v", outstandingOf(t, svc, center, students[0], period))
	}
}

// TestCTR_FIN_020_RefundReversesAllocation — сторно платежа с месяцем восстанавливает долг и снимает переплату.
func TestCTR_FIN_020_RefundReversesAllocation(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	p, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(350), Method: cashier.MethodCash, Period: period,
	}, "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Refund(ctx, actor(), center, p.ID, "ошибка"); err != nil {
		t.Fatal(err)
	}
	if outstandingOf(t, svc, center, students[0], period) != money.FromSomoni(300) {
		t.Fatalf("сторно должно восстановить долг 300, got %v", outstandingOf(t, svc, center, students[0], period))
	}
	if studentOverpay(t, db, students[0]) != 0 {
		t.Fatalf("сторно должно снять переплату, got %v", studentOverpay(t, db, students[0]))
	}
}

// TestCTR_FIN_020_BlockedCenterRejectsHuman — человек не вносит платёж в заблокированном центре.
func TestCTR_FIN_020_BlockedCenterRejectsHuman(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	period := curPeriod()
	mkCharge(t, svc, center, students[0], gid, period, 300)
	if err := db.Exec("UPDATE centers SET status = 'blocked' WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gid, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: period,
	}, ""); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("оплата человеком в заблокированном центре должна отклоняться")
	}
}
