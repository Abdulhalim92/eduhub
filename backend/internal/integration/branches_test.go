package integration_test

import (
	"context"
	"fmt"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"gorm.io/gorm"
)

type branchRow struct {
	ID     int64
	Name   string
	IsMain bool
}

func branchesOf(t *testing.T, db *gorm.DB, centerID int64) []branchRow {
	t.Helper()
	var rows []branchRow
	if err := db.Raw("SELECT id, name, is_main FROM branches WHERE center_id = ? ORDER BY id", centerID).Scan(&rows).Error; err != nil {
		t.Fatal(err)
	}
	return rows
}

func TestBranchesUpDownUp(t *testing.T) {
	_, url := freshDB(t)
	if err := migrate.Down(url); err != nil {
		t.Fatalf("down: %v", err)
	}
	if err := migrate.Up(url); err != nil {
		t.Fatalf("up: %v", err)
	}
}

func TestBranchesFindOrCreateOnWrites(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	cab := newCabinet(db)
	ctx := context.Background()
	center := legacyCenter(t, db)
	st := &cabinet.Staff{CenterID: center, Name: "Учитель Два", Role: "teacher", Phone: "+992 90 222 22 22", Status: "active", HiredAt: time.Now()}
	mustExec(t, db, st)

	in := groupInput(st.ID, "Пн, Ср, Пт", "09:00")
	in.Branch = "Первый филиал"
	if _, err := cab.GroupCreate(ctx, center, in); err != nil {
		t.Fatal(err)
	}
	bs := branchesOf(t, db, center)
	if len(bs) != 1 || !bs[0].IsMain || bs[0].Name != "Первый филиал" {
		t.Fatalf("первый филиал должен быть главным: %+v", bs)
	}

	in2 := groupInput(st.ID, "Вт, Чт, Сб", "14:00")
	in2.Name = "Группа Б"
	in2.Branch = "  первый ФИЛИАЛ "
	if _, err := cab.GroupCreate(ctx, center, in2); err != nil {
		t.Fatal(err)
	}
	if got := branchesOf(t, db, center); len(got) != 1 {
		t.Fatalf("существующий филиал должен переиспользоваться: %+v", got)
	}

	in3 := groupInput(st.ID, "Вт, Чт, Сб", "14:00")
	in3.Name = "Группа Б"
	in3.Branch = "Второй"
	if _, err := cab.GroupCreate(ctx, center, in3); err == nil {
		t.Fatal("ожидался конфликт расписания преподавателя")
	}
	if got := branchesOf(t, db, center); len(got) != 1 {
		t.Fatalf("откат транзакции не должен оставлять филиал: %+v", got)
	}
	in3.StartTime = "18:00"
	g3, err := cab.GroupCreate(ctx, center, in3)
	if err != nil {
		t.Fatal(err)
	}
	bs = branchesOf(t, db, center)
	if len(bs) != 2 || bs[1].IsMain {
		t.Fatalf("второй филиал не главный: %+v", bs)
	}
	if n := countOf(t, db, `SELECT count(*) FROM groups WHERE id = ? AND branch_id = ?`, g3.ID, bs[1].ID); n != 1 {
		t.Fatal("группа не привязана к филиалу")
	}

	// Изменение группы: смена филиала.
	in3.Branch = "ПЕРВЫЙ филиал"
	if _, err := cab.GroupUpdate(ctx, center, g3.ID, in3); err != nil {
		t.Fatal(err)
	}
	if n := countOf(t, db, `SELECT count(*) FROM groups WHERE id = ? AND branch_id = ?`, g3.ID, bs[0].ID); n != 1 {
		t.Fatal("после изменения группа должна ссылаться на первый филиал")
	}

	// Заявка на публикацию.
	msvc := newModeration(db)
	sub, err := msvc.Submit(ctx, actor(), center, branchInput("ул. Рудаки, 10"))
	if err != nil {
		t.Fatal(err)
	}
	if n := countOf(t, db, `SELECT count(*) FROM branch_submissions s JOIN branches b ON b.id = s.branch_id
		WHERE s.id = ? AND b.name = 'Филиал Тест'`, sub.ID); n != 1 {
		t.Fatal("заявка не привязана к филиалу")
	}
	if len(branchesOf(t, db, center)) != 3 {
		t.Fatalf("ожидалось 3 филиала: %+v", branchesOf(t, db, center))
	}
}

func TestBranchesSingleMainPerCenter(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := legacyCenter(t, db)
	if err := db.Exec(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'A', TRUE)`, center).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Exec(`INSERT INTO branches (center_id, name, is_main) VALUES (?, 'B', TRUE)`, center).Error; err == nil {
		t.Fatal("второй главный филиал центра должен отклоняться БД")
	}
	if err := db.Exec(`INSERT INTO branches (center_id, name) VALUES (?, ' a')`, center).Error; err != nil {
		t.Fatalf("имя с пробелом отличается: %v", err)
	}
	if err := db.Exec(`INSERT INTO branches (center_id, name) VALUES (?, 'a')`, center).Error; err == nil {
		t.Fatal("дубль имени без учёта регистра должен отклоняться")
	}
}

// legacyCenter создаёт центр прямой вставкой с минимальным набором полей (остальное — значения по умолчанию).
func legacyCenter(t *testing.T, db *gorm.DB) int64 {
	t.Helper()
	var id int64
	err := db.Raw(`INSERT INTO centers (name, city, owner, phone, plan_id, status, staff_used, storage_used_gb, branches_used)
		VALUES (?, 'Душанбе', 'Владелец', '+992 90 000 00 00', 'pro', 'active', 0, 1, 1) RETURNING id`,
		fmt.Sprintf("Центр %d", time.Now().UnixNano())).Scan(&id).Error
	if err != nil {
		t.Fatal(err)
	}
	return id
}
