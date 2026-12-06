package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// Посещаемость на дашборде считается по реальным отметкам, а не синтетикой: у центра без занятий
// все дни недели — 0 (раньше отдавались выдуманные 70–95%).
func TestDashboardWeekZeroWithoutAttendance(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	res, err := cab.Dashboard(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Week) != 7 {
		t.Fatalf("ожидалось 7 точек недели, got %d", len(res.Week))
	}
	for _, w := range res.Week {
		if w.Percent != 0 {
			t.Fatalf("у центра без отметок посещаемость дня %s должна быть 0, got %d", w.Day, w.Percent)
		}
	}
}

// Посещаемость на дашборде: 1 present из 2 отметок за сегодня → 50% в точке текущего дня недели.
func TestDashboardWeekFromAttendance(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, gid, _, students := journalGroup(t, db)
	ctx := context.Background()

	today := time.Now().UTC().Truncate(24 * time.Hour)
	les := &journal.Lesson{
		CenterID: center, GroupID: gid, Date: today, StartTime: "09:00", DurationMin: 60,
		Status: journal.LessonConducted, CreatedAt: time.Now(), UpdatedAt: time.Now(),
	}
	mustExec(t, db, les)
	mustExec(t, db, &journal.Attendance{LessonID: les.ID, StudentID: students[0], Status: journal.AttPresent, CreatedAt: time.Now(), UpdatedAt: time.Now()})
	mustExec(t, db, &journal.Attendance{LessonID: les.ID, StudentID: students[1], Status: journal.AttAbsent, CreatedAt: time.Now(), UpdatedAt: time.Now()})

	res, err := cab.Dashboard(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	idx := (int(today.Weekday()) + 6) % 7 // time.Weekday: Вс=0..Сб=6 → weekDays: Пн=0..Вс=6
	if res.Week[idx].Percent != 50 {
		t.Fatalf("1 present из 2 за сегодня → 50%%, got %d (день %s)", res.Week[idx].Percent, res.Week[idx].Day)
	}
}

// Диалог смены тарифа отдаёт по каждому варианту использование лимитов на новом тарифе (after) и
// баланс после списания, а также историю смен (пустую, если смен ещё не было).
func TestPlanChangeInfoHasAfterBalanceHistory(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	ctx := context.Background()
	center := makeCenter(t, db, "start", 1000, 0, 3) // на бесплатном «Старт», баланс 1000, 3 сотрудника

	info, err := newBilling(db).PlanChangeInfo(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	var pro *billing.PlanOption
	for i := range info.Options {
		if info.Options[i].ID == "pro" {
			pro = &info.Options[i]
		}
	}
	if pro == nil {
		t.Fatalf("ожидался вариант «pro»: %+v", info.Options)
	}
	if len(pro.After) != 3 {
		t.Fatalf("after должен содержать 3 лимита (staff/storage/branches), got %d", len(pro.After))
	}
	if pro.BalanceAfter != money.FromSomoni(100) { // 1000 − 900
		t.Fatalf("balanceAfter = %d, ожидалось 100", pro.BalanceAfter.Somoni())
	}
	if info.History == nil {
		t.Fatal("history должен быть не nil (пустой список, если смен не было)")
	}
}
