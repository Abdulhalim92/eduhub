package cashier

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// AddExpenseRequest — тело разового расхода. Сумма — в сомони, дата — YYYY-MM-DD (по умолчанию сегодня).
type AddExpenseRequest struct {
	Category string       `json:"category"`
	Amount   money.Somoni `json:"amount"`
	Note     string       `json:"note"`
	SpentOn  string       `json:"spentOn"`
}

// AddExpense вносит разовый расход центра (CTR-FIN-080). Пишется в аудит.
func (s *Service) AddExpense(ctx context.Context, actor audit.Actor, centerID int64, req AddExpenseRequest) (ExpenseDTO, error) {
	category := strings.TrimSpace(req.Category)
	if category == "" {
		return ExpenseDTO{}, apierr.Field("Укажите категорию расхода", "category", "Категория обязательна")
	}
	if req.Amount < money.FromSomoni(1) {
		return ExpenseDTO{}, apierr.Field("Сумма расхода — минимум 1 сомони", "amount", "Минимум 1")
	}
	spentOn := time.Now().UTC()
	if req.SpentOn != "" {
		d, err := time.Parse("2006-01-02", req.SpentOn)
		if err != nil {
			return ExpenseDTO{}, apierr.Field("Дата расхода в формате ГГГГ-ММ-ДД", "spentOn", "ГГГГ-ММ-ДД")
		}
		spentOn = d
	}

	var out ExpenseDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "вносить расходы"); err != nil {
			return err
		}
		e := &Expense{
			CenterID: centerID, Category: category, AmountDiram: req.Amount, Note: req.Note,
			SpentOn: spentOn, Status: ExpenseActive, RecordedBy: actorUID(actor), CreatedAt: time.Now().UTC(),
		}
		if sc, ok := access.From(ctx); ok && sc.Restricted() {
			e.BranchID = sc.BranchID // расход администратора принадлежит его филиалу (BR-038)
		}
		if err := s.repo.CreateExpense(ctx, tx, e); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "expense.created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"expense": e.ID, "category": category, "amount": req.Amount},
			Reason: "Добавлен расход",
		}); err != nil {
			return err
		}
		out = expenseToDTO(e)
		return nil
	})
	return out, err
}

// ListExpenses возвращает расходы центра и доступные базовые категории. Необязательные фильтры:
// period (YYYY-MM) и status (active|reversed).
func (s *Service) ListExpenses(ctx context.Context, centerID int64, period, status string) (ExpenseListDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return ExpenseListDTO{}, err
	}
	es, err := s.repo.Expenses(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ExpenseListDTO{}, err
	}
	items := make([]ExpenseDTO, 0, len(es))
	for i := range es {
		if status != "" && es[i].Status != status {
			continue
		}
		if period != "" {
			if es[i].Period == nil || es[i].Period.Format("2006-01") != period {
				continue
			}
		}
		items = append(items, expenseToDTO(&es[i]))
	}
	return ExpenseListDTO{Items: items, Categories: append([]string(nil), baseExpenseCategories...)}, nil
}

// ReverseExpense отменяет расход сторно с причиной (CTR-FIN-080, BR-031): статус reversed, исходная
// запись остаётся. Отмена возможна только из active; повтор — конфликт.
func (s *Service) ReverseExpense(ctx context.Context, actor audit.Actor, centerID, id int64, reason string) (ExpenseDTO, error) {
	if strings.TrimSpace(reason) == "" {
		return ExpenseDTO{}, apierr.Field("Укажите причину отмены расхода", "reason", "Причина обязательна")
	}
	var out ExpenseDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		e, err := s.repo.FindExpense(ctx, tx, centerID, access.BranchFilter(ctx), id)
		if err != nil {
			return err
		}
		if e.Status != ExpenseActive {
			return apierr.Conflict("Расход уже отменён")
		}
		now := time.Now().UTC()
		e.Status = ExpenseReversed
		e.ReversalReason = reason
		e.ReversedAt = &now
		if err := s.repo.SaveExpense(ctx, tx, e); err != nil {
			return err
		}
		// Сигнал крупного сторно (SYS-AUD-040): сумма расхода ≥ порога центра.
		if set, err := s.repo.Settings(ctx, tx, centerID); err != nil {
			return err
		} else if set != nil && set.LargeReversal > 0 && e.AmountDiram >= set.LargeReversal {
			if err := s.raiseAlert(ctx, tx, actor, center, AlertLargeReversal, map[string]any{
				"expense": e.ID, "amount": e.AmountDiram,
			}); err != nil {
				return err
			}
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "expense.reversed", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			Before: map[string]any{"status": ExpenseActive}, After: map[string]any{"expense": e.ID, "amount": e.AmountDiram},
			Reason: reason,
		}); err != nil {
			return err
		}
		out = expenseToDTO(e)
		return nil
	})
	return out, err
}

// CreateRecurringRequest — тело шаблона повторяющегося расхода.
type CreateRecurringRequest struct {
	Category string       `json:"category"`
	Amount   money.Somoni `json:"amount"`
	Note     string       `json:"note"`
}

// CreateRecurring заводит шаблон повторяющегося расхода.
func (s *Service) CreateRecurring(ctx context.Context, actor audit.Actor, centerID int64, req CreateRecurringRequest) (RecurringDTO, error) {
	category := strings.TrimSpace(req.Category)
	if category == "" {
		return RecurringDTO{}, apierr.Field("Укажите категорию расхода", "category", "Категория обязательна")
	}
	if req.Amount < money.FromSomoni(1) {
		return RecurringDTO{}, apierr.Field("Сумма расхода — минимум 1 сомони", "amount", "Минимум 1")
	}
	var out RecurringDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		rec := &RecurringExpense{CenterID: centerID, Category: category, AmountDiram: req.Amount, Note: req.Note, Active: true, CreatedAt: time.Now().UTC()}
		if err := s.repo.CreateRecurring(ctx, tx, rec); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "expense.recurring_created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"recurring": rec.ID, "category": category, "amount": req.Amount},
			Reason: "Добавлен повторяющийся расход",
		}); err != nil {
			return err
		}
		out = recurringToDTO(rec)
		return nil
	})
	return out, err
}

// ListRecurring возвращает шаблоны повторяющихся расходов центра.
func (s *Service) ListRecurring(ctx context.Context, centerID int64) ([]RecurringDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	recs, err := s.repo.ListRecurring(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]RecurringDTO, 0, len(recs))
	for i := range recs {
		out = append(out, recurringToDTO(&recs[i]))
	}
	return out, nil
}

// DisableRecurring выключает шаблон: новые периоды по нему не материализуются.
func (s *Service) DisableRecurring(ctx context.Context, actor audit.Actor, centerID, id int64) (RecurringDTO, error) {
	var out RecurringDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		rec, err := s.repo.FindRecurring(ctx, tx, centerID, id)
		if err != nil {
			return err
		}
		if rec.Active {
			now := time.Now().UTC()
			rec.Active = false
			rec.DisabledAt = &now
			if err := s.repo.SaveRecurring(ctx, tx, rec); err != nil {
				return err
			}
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "expense.recurring_disabled", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				After:  map[string]any{"recurring": rec.ID},
				Reason: "Повторяющийся расход выключен",
			}); err != nil {
				return err
			}
		}
		out = recurringToDTO(rec)
		return nil
	})
	return out, err
}

// MaterializeRecurring создаёт расходы по активным шаблонам за период (YYYY-MM) идемпотентно: повторный
// запуск того же периода не создаёт дублей. Временный триггер вместо планировщика. Возвращает число
// созданных расходов.
func (s *Service) MaterializeRecurring(ctx context.Context, actor audit.Actor, centerID int64, period string) (int, error) {
	month, err := time.Parse("2006-01", period)
	if err != nil {
		return 0, apierr.Field("Период в формате ГГГГ-ММ", "period", "ГГГГ-ММ")
	}
	created := 0
	err = s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		recs, err := s.repo.ActiveRecurring(ctx, tx, centerID)
		if err != nil {
			return err
		}
		for i := range recs {
			rec := recs[i]
			recID := rec.ID
			firstOfMonth := month
			e := &Expense{
				CenterID: centerID, Category: rec.Category, AmountDiram: rec.AmountDiram, Note: rec.Note,
				SpentOn: firstOfMonth, Period: &firstOfMonth, RecurringID: &recID, Status: ExpenseActive,
				RecordedBy: actorUID(actor), CreatedAt: time.Now().UTC(),
			}
			ok, err := s.repo.MaterializeExpense(ctx, tx, e)
			if err != nil {
				return err
			}
			if ok {
				created++
			}
		}
		if created > 0 {
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "expense.recurring_run", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				After:  map[string]any{"period": period, "created": created},
				Reason: "Материализация повторяющихся расходов",
			}); err != nil {
				return err
			}
		}
		return nil
	})
	return created, err
}
