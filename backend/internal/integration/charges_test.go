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

func chargeCount(t *testing.T, db *gorm.DB, centerID int64) int64 {
	t.Helper()
	var n int64
	if err := db.Table("charges").Where("center_id = ?", centerID).Count(&n).Error; err != nil {
		t.Fatalf("count charges: %v", err)
	}
	return n
}

// setGroupPrice задаёт цену группы через кабинет (проверяет и сохранение цены в groups).
func setGroupPrice(t *testing.T, cab *cabinet.Service, center, gid, tid int64, somoni int) {
	t.Helper()
	in := groupInput(tid, "Пн, Ср, Пт", "09:00")
	in.Price = money.FromSomoni(int64(somoni))
	g, err := cab.GroupUpdate(context.Background(), center, gid, in)
	if err != nil {
		t.Fatalf("установка цены группы: %v", err)
	}
	if g.Price != money.FromSomoni(int64(somoni)) {
		t.Fatalf("цена группы не сохранилась: %s", g.Price)
	}
}

// TestCTR_FIN_050_MonthlyGenerate — месячная задача создаёт начисление на активного ученика по цене
// группы; повтор за тот же период ничего не создаёт.
func TestCTR_FIN_050_MonthlyGenerate(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	period := curPeriod()

	n, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period)
	if err != nil {
		t.Fatalf("генерация: %v", err)
	}
	if n != len(students) { // оба ученика journalGroup в группе
		t.Fatalf("ожидалось %d начислений, got %d", len(students), n)
	}
	list, err := svc.ListCharges(ctx, center, students[0], period)
	if err != nil || len(list) != 1 {
		t.Fatalf("список начислений ученика: %+v / %v", list, err)
	}
	if list[0].Total != money.FromSomoni(300) || list[0].Base != money.FromSomoni(300) || list[0].Source != cashier.ChargeMonthly {
		t.Fatalf("начисление неверно: %+v", list[0])
	}
	// Повтор — без дублей.
	n2, err := svc.GenerateMonthlyCharges(ctx, actor(), center, period)
	if err != nil || n2 != 0 {
		t.Fatalf("повтор не должен создавать начислений: %d / %v", n2, err)
	}
	if chargeCount(t, db, center) != int64(len(students)) {
		t.Fatalf("после двух запусков должно быть %d начислений, got %d", len(students), chargeCount(t, db, center))
	}
}

// TestCTR_FIN_050_FuturePriceOnly — новая цена группы не меняет существующее начисление; следующий
// период берёт новую цену (CTR-SET-010, крит.3).
func TestCTR_FIN_050_FuturePriceOnly(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)

	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-03"); err != nil {
		t.Fatal(err)
	}
	setGroupPrice(t, cab, center, gid, tid, 400)
	march, err := svc.ListCharges(ctx, center, students[0], "2026-03")
	if err != nil || march[0].Total != money.FromSomoni(300) {
		t.Fatalf("начисление марта не должно меняться с новой ценой: %+v / %v", march, err)
	}
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, "2026-04"); err != nil {
		t.Fatal(err)
	}
	april, err := svc.ListCharges(ctx, center, students[0], "2026-04")
	if err != nil || april[0].Total != money.FromSomoni(400) {
		t.Fatalf("начисление апреля должно быть по новой цене 400: %+v / %v", april, err)
	}
}

// TestBR_032_CorrectWithReason — корректировка с причиной пишет «было→стало» в аудит; без причины
// отклоняется.
func TestBR_032_CorrectWithReason(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, tid, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()
	setGroupPrice(t, cab, center, gid, tid, 300)
	if _, err := svc.GenerateMonthlyCharges(ctx, actor(), center, curPeriod()); err != nil {
		t.Fatal(err)
	}
	list0, err := svc.ListCharges(ctx, center, students[0], curPeriod())
	if err != nil || len(list0) == 0 {
		t.Fatalf("начисление ученика не найдено: %+v / %v", list0, err)
	}
	ch := list0[0].ID

	if _, err := svc.CorrectCharge(ctx, actor(), center, ch, money.FromSomoni(150), ""); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("корректировка без причины должна отклоняться")
	}
	out, err := svc.CorrectCharge(ctx, actor(), center, ch, money.FromSomoni(150), "вступил 15 марта")
	if err != nil || out.Total != money.FromSomoni(150) {
		t.Fatalf("корректировка: %+v / %v", out, err)
	}
	if auditCount(t, db, "charge.corrected") != 1 {
		t.Fatal("должна быть запись аудита charge.corrected")
	}
}

// TestCTR_FIN_050_Overdue — непогашенное начисление за прошлый месяц просрочено; за текущий — нет.
func TestCTR_FIN_050_Overdue(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	past, err := svc.CreateCharge(ctx, actor(), center, cashier.CreateChargeRequest{
		StudentID: students[0], GroupID: gid, Period: "2026-01", Amount: money.FromSomoni(300),
	})
	if err != nil || !past.Overdue {
		t.Fatalf("начисление за январь должно быть просрочено: %+v / %v", past, err)
	}
	cur, err := svc.CreateCharge(ctx, actor(), center, cashier.CreateChargeRequest{
		StudentID: students[0], GroupID: gid, Period: curPeriod(), Amount: money.FromSomoni(300),
	})
	if err != nil || cur.Overdue {
		t.Fatalf("начисление за текущий месяц не должно быть просрочено: %+v / %v", cur, err)
	}
	// Частичная оплата (посев paid_somoni; полная привязка платежей — шаг 3.6): остаток 200, всё ещё просрочен.
	if err := db.Exec("UPDATE charges SET paid_somoni = ? WHERE id = ?", money.FromSomoni(100), past.ID).Error; err != nil {
		t.Fatal(err)
	}
	list, err := svc.ListCharges(ctx, center, students[0], "2026-01")
	if err != nil || list[0].Outstanding != money.FromSomoni(200) || !list[0].Overdue {
		t.Fatalf("остаток 200 и просрочка: %+v / %v", list, err)
	}
	// Полное погашение — не просрочен.
	if err := db.Exec("UPDATE charges SET paid_somoni = ? WHERE id = ?", money.FromSomoni(300), past.ID).Error; err != nil {
		t.Fatal(err)
	}
	list, _ = svc.ListCharges(ctx, center, students[0], "2026-01")
	if list[0].Outstanding != money.FromSomoni(0) || list[0].Overdue {
		t.Fatalf("погашенное начисление не должно быть просрочено: %+v", list[0])
	}
}

// TestCTR_FIN_050_ManualAndConflict — ручное начисление с кастомной суммой; повтор (ученик,группа,месяц)
// отклонён; чужой центр не видит.
func TestCTR_FIN_050_ManualAndConflict(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	svc := newCashier(db)
	ctx := context.Background()

	ch, err := svc.CreateCharge(ctx, actor(), center, cashier.CreateChargeRequest{
		StudentID: students[0], GroupID: gid, Period: "2026-05", Amount: money.FromSomoni(150), Note: "середина месяца",
	})
	if err != nil || ch.Total != money.FromSomoni(150) || ch.Source != cashier.ChargeManual {
		t.Fatalf("ручное начисление: %+v / %v", ch, err)
	}
	if _, err := svc.CreateCharge(ctx, actor(), center, cashier.CreateChargeRequest{
		StudentID: students[0], GroupID: gid, Period: "2026-05", Amount: money.FromSomoni(200),
	}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повтор (ученик,группа,месяц) должен давать CONFLICT")
	}
	centerB := makeCenter(t, db, "pro", 0, 0, 0)
	lb, err := svc.ListCharges(ctx, centerB, 0, "2026-05")
	if err != nil || len(lb) != 0 {
		t.Fatalf("у другого центра не должно быть начислений: %+v / %v", lb, err)
	}
}
