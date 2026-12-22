package integration_test

import (
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// Выборки зарплаты: фильтр по преподавателю явный, случайный ноль не означает «все».
func TestSalaryRepoTeacherScope(t *testing.T) {
	e := newTeacherEnv(t)
	repo := cashier.NewRepository(e.db)
	cash := newCashier(e.db)
	ctx := t.Context()

	l2, err := newJournal(e.db).OpenLesson(ctx, e.center, e.gid, journal.OpenLessonRequest{Date: "2026-01-12"})
	if err != nil {
		t.Fatal(err)
	}
	acc := func(teacher, lesson int64) {
		if err := e.db.Exec(`INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, amount_diram, scheme_type, at)
			VALUES (?, ?, ?, ?, 'fixed', now())`, e.center, teacher, lesson, int64(money.FromSomoni(100))).Error; err != nil {
			t.Fatal(err)
		}
	}
	acc(e.tid, e.lesson)
	acc(e.other, l2.ID)
	for _, tid := range []int64{e.tid, e.other} {
		if _, err := cash.CreateSalaryEntry(ctx, actor(), e.center, cashier.CreateSalaryEntryRequest{
			TeacherID: tid, Kind: cashier.SalaryBonus, Amount: money.FromSomoni(10), Period: "2026-03", Reason: "тест"}); err != nil {
			t.Fatal(err)
		}
		if err := e.db.Exec(`INSERT INTO salary_payouts (center_id, teacher_id, period, amount_diram, paid_by, paid_at)
			VALUES (?, ?, '2026-03-01', 1, 'тест', now())`, e.center, tid).Error; err != nil {
			t.Fatal(err)
		}
	}
	foreign := makeCenter(t, e.db, "pro", 0, 0, 1)
	var none *time.Time

	type fetch func(centerID int64, s cashier.TeacherScope) (int, error)
	fetchers := map[string]fetch{
		"accruals": func(c int64, s cashier.TeacherScope) (int, error) {
			r, err := repo.Accruals(ctx, c, s, none, none)
			return len(r), err
		},
		"entries": func(c int64, s cashier.TeacherScope) (int, error) {
			r, err := repo.Entries(ctx, c, s, none)
			return len(r), err
		},
		"payouts": func(c int64, s cashier.TeacherScope) (int, error) {
			r, err := repo.Payouts(ctx, c, s, none)
			return len(r), err
		},
	}
	for name, f := range fetchers {
		t.Run(name, func(t *testing.T) {
			if n, err := f(e.center, cashier.AllTeachers()); err != nil || n != 2 {
				t.Fatalf("AllTeachers: n=%d err=%v, want 2", n, err)
			}
			if n, err := f(e.center, cashier.OnlyTeacher(e.tid)); err != nil || n != 1 {
				t.Fatalf("OnlyTeacher: n=%d err=%v, want 1", n, err)
			}
			if n, err := f(e.center, cashier.OnlyTeacher(0)); err == nil || n != 0 {
				t.Fatalf("OnlyTeacher(0): n=%d err=%v, want error", n, err)
			}
			if n, err := f(e.center, cashier.TeacherScope{}); err == nil || n != 0 {
				t.Fatalf("zero scope: n=%d err=%v, want error", n, err)
			}
			if n, err := f(0, cashier.AllTeachers()); err == nil || n != 0 {
				t.Fatalf("center 0: n=%d err=%v, want error", n, err)
			}
			if n, err := f(foreign, cashier.AllTeachers()); err != nil || n != 0 {
				t.Fatalf("чужой центр: n=%d err=%v, want 0", n, err)
			}
		})
	}
}
