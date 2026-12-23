package integration_test

import (
	"context"
	"github.com/line/eduhub-backend/pkg/money"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
)

// CTR-DSH-010 крит.3: дашборд возвращает ближайшие занятия активных групп.
func TestDashboardUpcoming(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)
	mustExec(t, db, &cabinet.CenterProfile{CenterID: center, Direction: "Математика", Description: "d", Logo: "l", Banner: "b"})
	teacher, err := cab.AddStaff(ctx, actor(), center, staffReq(1, cabinet.RoleTeacher))
	if err != nil {
		t.Fatal(err)
	}
	// Группа во всех днях недели с открытым окном дат — ближайшее занятие есть всегда.
	in := cabinet.GroupInput{
		Name: "Группа Расписания", Course: "Базовый курс", Branch: "Главный филиал", TeacherID: teacher.Staff.ID,
		Schedule: "Пн–Пт", StartTime: "10:00", DurationMin: 90, HWPoints: 5, VisitPoints: 1,
		ExamDay: 5, ExamPoints: 50, Capacity: 16, StartsAt: "2026-01-01", EndsAt: "2030-12-31",
	}
	if _, err := cab.GroupCreate(ctx, center, in); err != nil {
		t.Fatalf("создание группы: %v", err)
	}
	dash, err := cab.Dashboard(ctx, center)
	if err != nil {
		t.Fatalf("дашборд: %v", err)
	}
	if len(dash.Upcoming) == 0 || len(dash.Upcoming) > 3 {
		t.Fatalf("ожидалось 1..3 ближайших занятия, got %d", len(dash.Upcoming))
	}
	u := dash.Upcoming[0]
	if u.Start != "10:00" || u.End != "11:30" || u.When == "" || u.Group == "" {
		t.Fatalf("занятие некорректно: %+v", u)
	}
}

// CTR-PRF-010 крит.4: профиль возвращает последние операции по балансу.
func TestProfileLedger(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	fin := newFinance(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)
	mustExec(t, db, &cabinet.CenterProfile{CenterID: center, Direction: "Математика", Description: "d", Logo: "l", Banner: "b"})
	if _, err := fin.TopUp(ctx, actor(), center, evidence(500), "idem-prof-1"); err != nil {
		t.Fatalf("пополнение: %v", err)
	}
	prof, err := cab.Profile(ctx, center)
	if err != nil {
		t.Fatalf("профиль: %v", err)
	}
	if len(prof.Ledger) == 0 {
		t.Fatal("ожидалась хотя бы одна операция по балансу")
	}
	if prof.Ledger[0].Amount != money.FromSomoni(500) {
		t.Fatalf("сумма операции = %v, ожидалось 500", prof.Ledger[0].Amount)
	}
}

// PLT-MKT-060: каталог курсов для центра содержит список направлений.
func TestCatalogDirections(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	m, _ := newMarketplace(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)
	res, err := m.Catalog(ctx, center)
	if err != nil {
		t.Fatalf("каталог: %v", err)
	}
	if len(res.Directions) == 0 {
		t.Fatal("ожидался непустой список направлений")
	}
}

// RequestDTO при выставленном счёте несёт сумму счёта (invoice: {id, amount}).
func TestRequestInvoiceAmount(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	m, _ := newMarketplace(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)
	courseID := makeCourse(t, db, "published", 1200, 6, 2)
	if _, err := m.CreateRequest(ctx, actor(), center, courseID, "хочу курс"); err != nil {
		t.Fatalf("заявка: %v", err)
	}
	reqs, err := m.CenterRequests(ctx, center)
	if err != nil || len(reqs) != 1 {
		t.Fatalf("заявки центра: %+v / %v", reqs, err)
	}
	if _, err := m.Process(ctx, actor(), reqs[0].ID, "invoice", ""); err != nil {
		t.Fatalf("выставление счёта: %v", err)
	}
	after, err := m.CenterRequests(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if after[0].Invoice == nil || after[0].Invoice.Amount != money.FromSomoni(1200) {
		t.Fatalf("ожидалась сумма счёта 1200: %+v", after[0].Invoice)
	}
}
