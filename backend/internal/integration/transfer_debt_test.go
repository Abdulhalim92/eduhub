package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// chargeRow возвращает сумму/оплату начисления связки (ученик, группа, месяц) в сомони; found=false — нет.
func chargeRow(t *testing.T, db *gorm.DB, student, group int64, period string) (total, paid money.Somoni, found bool) {
	t.Helper()
	type row struct {
		Total money.Somoni `gorm:"column:total_somoni"`
		Paid  money.Somoni `gorm:"column:paid_somoni"`
	}
	var rows []row
	if err := db.Raw("SELECT total_somoni, paid_somoni FROM charges WHERE student_id = ? AND group_id = ? AND to_char(period,'YYYY-MM') = ?", student, group, period).Scan(&rows).Error; err != nil {
		t.Fatalf("charge row: %v", err)
	}
	if len(rows) == 0 {
		return 0, 0, false
	}
	return rows[0].Total, rows[0].Paid, true
}

// secondGroup создаёт вторую группу того же преподавателя без пересечения по времени (09:00 vs 11:00).
func secondGroup(t *testing.T, cab *cabinet.Service, center, tid int64) int64 {
	t.Helper()
	g, err := cab.GroupCreate(context.Background(), center, groupInput(tid, "Пн, Ср, Пт", "11:00"))
	if err != nil {
		t.Fatalf("вторая группа: %v", err)
	}
	return g.ID
}

// TestCTR_STU_010_TransferDebt — остаток долга переносится в новую связку; старая запись сохраняется.
func TestCTR_STU_010_TransferDebt(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gidA, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	gidB := secondGroup(t, cab, center, tid)
	period := curPeriod()

	// Начисление 300 в группе A, оплата 100 → остаток 200.
	mkCharge(t, svc, center, students[0], gidA, period, 300)
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gidA, Amount: money.FromSomoni(100), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatal(err)
	}

	n, err := svc.TransferDebt(ctx, actor(), center, students[0], gidA, gidB)
	if err != nil || n != 1 {
		t.Fatalf("перенос: n=%d err=%v", n, err)
	}
	// Старая связка: остаток 0, запись сохранена (total=100=оплате).
	totalA, paidA, okA := chargeRow(t, db, students[0], gidA, period)
	if !okA || totalA != money.FromSomoni(100) || paidA != money.FromSomoni(100) {
		t.Fatalf("старое начисление должно остаться с остатком 0: total=%v paid=%v found=%v", totalA, paidA, okA)
	}
	// Новая связка: остаток 200.
	totalB, paidB, okB := chargeRow(t, db, students[0], gidB, period)
	if !okB || totalB-paidB != money.FromSomoni(200) {
		t.Fatalf("новое начисление должно иметь остаток 200: total=%v paid=%v found=%v", totalB, paidB, okB)
	}
	if auditCount(t, db, "charge.transferred_out") != 1 || auditCount(t, db, "charge.transferred_in") != 1 {
		t.Fatal("должны быть записи аудита переноса (in/out)")
	}
}

// TestCTR_STU_010_ClosedMonthNotTransferred — полностью оплаченный месяц не переносится.
func TestCTR_STU_010_ClosedMonthNotTransferred(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gidA, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	gidB := secondGroup(t, cab, center, tid)
	period := curPeriod()

	mkCharge(t, svc, center, students[0], gidA, period, 300)
	if _, err := svc.Charge(ctx, actor(), center, cashier.ChargeRequest{
		StudentID: students[0], GroupID: &gidA, Amount: money.FromSomoni(300), Method: cashier.MethodCash, Period: period,
	}, ""); err != nil {
		t.Fatal(err)
	}
	n, err := svc.TransferDebt(ctx, actor(), center, students[0], gidA, gidB)
	if err != nil || n != 0 {
		t.Fatalf("закрытый месяц не должен переноситься: n=%d err=%v", n, err)
	}
	if _, _, ok := chargeRow(t, db, students[0], gidB, period); ok {
		t.Fatal("в новой связке не должно появиться начисление за закрытый месяц")
	}
}

// TestCTR_STU_010_TransferValidation — та же группа, заблокированный центр, чужой центр.
func TestCTR_STU_010_TransferValidation(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gidA, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	gidB := secondGroup(t, cab, center, tid)

	if _, err := svc.TransferDebt(ctx, actor(), center, students[0], gidA, gidA); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("перенос в ту же группу должен отклоняться")
	}
	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	if _, err := svc.TransferDebt(ctx, actor(), centerB, students[0], gidA, gidB); asAPIError(t, err).Code != apierr.CodeValidation && asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("перенос в чужом центре должен отклоняться")
	}
	if err := db.Exec("UPDATE centers SET status = 'blocked' WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}
	if _, err := svc.TransferDebt(ctx, actor(), center, students[0], gidA, gidB); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("перенос в заблокированном центре должен отклоняться")
	}
}
