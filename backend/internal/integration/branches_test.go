package integration_test

import (
	"context"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/migrate"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/journal"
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

func TestBranchesBackfill(t *testing.T) {
	db, url := freshDB(t)
	seedProPlan(t, db)
	if err := migrate.To(url, 47); err != nil {
		t.Fatal(err)
	}
	c1 := legacyCenter(t, db)
	c2 := legacyCenter(t, db)
	c3 := legacyCenter(t, db)
	st := &cabinet.Staff{CenterID: c1, Name: "Учитель Один", Role: "teacher", Phone: "+992 90 111 11 11", Status: "active", HiredAt: time.Now()}
	mustExec(t, db, st)

	sub := func(center int64, name, ts string) {
		t.Helper()
		if err := db.Exec(`INSERT INTO branch_submissions (center_id, branch, city, address, gps_lat, gps_lng, geo_lat, geo_lng, status, created_at)
			VALUES (?, ?, 'Душанбе', 'ул. 1', 0, 0, 0, 0, 'pending', ?)`, center, name, ts).Error; err != nil {
			t.Fatal(err)
		}
	}
	grp := func(center int64, name, branch, ts string) {
		t.Helper()
		if err := db.Exec(`INSERT INTO groups (center_id, name, course, branch, status, start_time, duration_min, created_at)
			VALUES (?, ?, 'Курс', ?, 'active', '09:00', 90, ?)`, center, name, branch, ts).Error; err != nil {
			t.Fatal(err)
		}
	}
	shift := func(center, teacher int64, branch, ts string) {
		t.Helper()
		if err := db.Exec(`INSERT INTO teacher_shifts (center_id, teacher_id, branch, started_at) VALUES (?, ?, ?, ?)`, center, teacher, branch, ts).Error; err != nil {
			t.Fatal(err)
		}
	}
	// Центр 1: заявка раньше групп; названия различаются регистром и пробелами; есть пустые.
	sub(c1, "  Main Branch ", "2026-01-01T10:00:00Z")
	grp(c1, "g1", "main branch", "2026-02-01T10:00:00Z")
	grp(c1, "g2", "MAIN BRANCH  ", "2026-02-02T10:00:00Z")
	grp(c1, "g3", "North", "2026-01-15T10:00:00Z")
	grp(c1, "g4", "   ", "2026-03-01T10:00:00Z")
	shift(c1, st.ID, "north ", "2026-04-01T10:00:00Z")
	shift(c1, st.ID, "", "2026-04-02T10:00:00Z")
	// Центр 2: только группы; главный — филиал самой ранней группы.
	grp(c2, "h1", "Beta", "2026-05-01T10:00:00Z")
	grp(c2, "h2", "Alpha", "2026-03-01T10:00:00Z")
	grp(c2, "h3", "ALPHA", "2026-06-01T10:00:00Z")

	for run := 0; run < 2; run++ {
		if run == 0 {
			if err := migrate.Up(url); err != nil {
				t.Fatal(err)
			}
		} else {
			// Повторное выполнение тела бэкфилла поверх готовых данных.
			body, err := os.ReadFile("../migrate/migrations/0050_branches_backfill.up.sql")
			if err != nil {
				t.Fatal(err)
			}
			if err := db.Exec(string(body)).Error; err != nil {
				t.Fatal(err)
			}
		}
		b1 := branchesOf(t, db, c1)
		if len(b1) != 2 {
			t.Fatalf("run %d: центр 1: want 2 филиала, got %+v", run, b1)
		}
		mains := 0
		for _, b := range b1 {
			if b.IsMain {
				mains++
				if b.Name != "Main Branch" {
					t.Fatalf("главный центра 1: %q", b.Name)
				}
			}
		}
		if mains != 1 {
			t.Fatalf("центр 1: главных %d", mains)
		}
		b2 := branchesOf(t, db, c2)
		if len(b2) != 2 {
			t.Fatalf("run %d: центр 2: want 2 филиала, got %+v", run, b2)
		}
		for _, b := range b2 {
			if b.IsMain != (b.Name == "Alpha") {
				t.Fatalf("центр 2: неверный главный %+v", b2)
			}
		}
		if len(branchesOf(t, db, c3)) != 0 {
			t.Fatal("центр 3 без названий не должен получить филиал")
		}
		if n := countOf(t, db, `SELECT count(*) FROM groups g JOIN branches b ON b.id = g.branch_id
			WHERE g.center_id = b.center_id AND lower(b.name) = lower(btrim(g.branch))`); n != 6 {
			t.Fatalf("группы с корректным branch_id: %d", n)
		}
		if n := countOf(t, db, `SELECT count(*) FROM groups WHERE branch_id IS NULL`); n != 1 {
			t.Fatalf("пустое название — без филиала, got NULL=%d", n)
		}
		if n := countOf(t, db, `SELECT count(*) FROM teacher_shifts WHERE branch_id IS NOT NULL`); n != 1 {
			t.Fatalf("смены с филиалом: %d", n)
		}
		if n := countOf(t, db, `SELECT count(*) FROM branch_submissions WHERE branch_id IS NOT NULL`); n != 1 {
			t.Fatalf("заявки с филиалом: %d", n)
		}
	}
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

	// Смена преподавателя.
	jsvc := journal.NewService(journal.NewRepository(db), audit.New())
	sh, err := jsvc.StartShift(ctx, actor(), center, journal.StartShiftRequest{TeacherID: st.ID, Branch: "Третий филиал"})
	if err != nil {
		t.Fatal(err)
	}
	if n := countOf(t, db, `SELECT count(*) FROM teacher_shifts s JOIN branches b ON b.id = s.branch_id
		WHERE s.id = ? AND b.name = 'Третий филиал'`, sh.ID); n != 1 {
		t.Fatal("смена не привязана к филиалу")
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
	if len(branchesOf(t, db, center)) != 4 {
		t.Fatalf("ожидалось 4 филиала: %+v", branchesOf(t, db, center))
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

// legacyCenter создаёт центр на схеме до миграции 0059 (денежные колонки ещё *_diram со значениями по умолчанию).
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
