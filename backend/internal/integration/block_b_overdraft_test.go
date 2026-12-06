package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/ledger"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// Блок B: овердрафт отключён (спека 2.9, BR-005, Q-002). Лимит в БД не расширяет
// доступные средства — ни в списании, ни в «доступно» (settlement/centerDto).

// Списание ограничено балансом, даже если у центра остался ненулевой лимит овердрафта.
func TestOverdraftDisabled_ChargeLimitedToBalance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()

	// Баланс 100, «старый» лимит овердрафта 2000: раньше позволял списать до 2100.
	id := makeCenter(t, db, "pro", 100, 2000, 0)

	// Списание сверх баланса отклоняется (минус запрещён).
	err := db.Transaction(func(tx *gorm.DB) error {
		_, e := ledger.Charge(ctx, tx, id, money.FromSomoni(150), ledger.Meta{ActorName: "test", Method: "test"})
		return e
	})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation {
		t.Fatalf("списание сверх баланса должно отклоняться (BR-005), got code=%s", ae.Code)
	}

	// Граница: списание ровно на баланс проходит, остаток 0.
	err = db.Transaction(func(tx *gorm.DB) error {
		_, e := ledger.Charge(ctx, tx, id, money.FromSomoni(100), ledger.Meta{ActorName: "test", Method: "test"})
		return e
	})
	if err != nil {
		t.Fatalf("списание ровно на баланс должно проходить: %v", err)
	}
}

// centerDto: «доступно» равно балансу (лимит овердрафта не прибавляется).
func TestOverdraftDisabled_AvailableEqualsBalance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()

	id := makeCenter(t, db, "pro", 2400, 2000, 0) // пример из баг-репорта: было «доступно» 4400
	dto, err := newCenters(db).DTOByID(ctx, id)
	if err != nil {
		t.Fatal(err)
	}
	if dto.Available != money.FromSomoni(2400) {
		t.Fatalf("available должно равняться балансу 2400, got %d", dto.Available.Somoni())
	}
}

// settlement: «доступно» равно балансу.
func TestOverdraftDisabled_SettlementAvailableEqualsBalance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	ctx := context.Background()

	id := makeCenter(t, db, "pro", 2400, 2000, 0)
	s, err := newBilling(db).Settlement(ctx, id)
	if err != nil {
		t.Fatal(err)
	}
	if s.Available != money.FromSomoni(2400) {
		t.Fatalf("settlement.available должно равняться балансу 2400, got %d", s.Available.Somoni())
	}
}
