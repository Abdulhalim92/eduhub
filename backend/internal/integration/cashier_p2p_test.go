package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/money"
)

// TestCTR_FIN_060_P2PPayment — p2p-платёж вносится с номером транзакции, последними 4 цифрами и датой;
// сохраняется только маска (last4).
func TestCTR_FIN_060_P2PPayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	p, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], Amount: money.FromSomoni(300), Method: cashier.MethodP2P,
		TxNo: "TX-1001", CardLast4: "4321", P2PDate: "2026-11-01",
	}, "")
	if err != nil {
		t.Fatalf("p2p-платёж: %v", err)
	}
	if p.Method != cashier.MethodP2P || p.TxNo != "TX-1001" || p.CardLast4 != "4321" {
		t.Fatalf("реквизиты p2p не сохранены: %+v", p)
	}
	if p.PaidAt == nil {
		t.Fatal("дата перевода должна быть сохранена")
	}
}

// TestCTR_FIN_060_P2PValidation — нет номера транзакции, некорректные last4 и дата в будущем отклоняются.
func TestCTR_FIN_060_P2PValidation(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	base := func() cashier.ChargeRequest {
		return cashier.ChargeRequest{
			StudentID: students[0], Amount: money.FromSomoni(300), Method: cashier.MethodP2P,
			TxNo: "TX-2001", CardLast4: "4321", P2PDate: "2026-11-01",
		}
	}
	// Нет номера транзакции.
	r := base()
	r.TxNo = ""
	if _, err := svc.Charge(ctx, actor(), center, r, ""); asAPIError(t, err).Code != "VALIDATION" {
		t.Fatal("p2p без номера транзакции должен отклоняться")
	}
	// Некорректные last4.
	r = base()
	r.CardLast4 = "12"
	if _, err := svc.Charge(ctx, actor(), center, r, ""); asAPIError(t, err).Code != "VALIDATION" {
		t.Fatal("некорректные last4 должны отклоняться")
	}
	// Дата в будущем.
	r = base()
	r.P2PDate = time.Now().UTC().AddDate(0, 0, 1).Format("2006-01-02")
	if _, err := svc.Charge(ctx, actor(), center, r, ""); asAPIError(t, err).Code != "VALIDATION" {
		t.Fatal("дата перевода в будущем должна отклоняться")
	}
}

// TestBR_033_P2PTxUniquePerCenter — повтор номера транзакции в центре отклонён (TX_DUPLICATE).
func TestBR_033_P2PTxUniquePerCenter(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	req := cashier.ChargeRequest{
		StudentID: students[0], Amount: money.FromSomoni(300), Method: cashier.MethodP2P,
		TxNo: "TX-DUP", CardLast4: "4321", P2PDate: "2026-11-01",
	}
	if _, err := svc.Charge(ctx, actor(), center, req, ""); err != nil {
		t.Fatal(err)
	}
	// Тот же номер транзакции, другой ключ идемпотентности — отклонён.
	if _, err := svc.Charge(ctx, actor(), center, req, ""); asAPIError(t, err).Code != "TX_DUPLICATE" {
		t.Fatalf("повтор номера транзакции должен давать TX_DUPLICATE, got %v", err)
	}
}
