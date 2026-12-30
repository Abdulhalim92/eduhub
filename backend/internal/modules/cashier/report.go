package cashier

import (
	"context"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// ProfitReport собирает отчёт о прибыли владельцу за период YYYY-MM (CTR-FIN-080 крит.1, CTR-FIN-070):
// поступления (деньги и баллы раздельно) по способам, несверенные, самосверки и сторно, расходы и
// зарплата, прибыль по деньгам. Отчёт считается от текущего состояния (point-in-time оговорка):
// платёж, сторнированный позже, в прошлом периоде уже не числится поступлением.
func (s *Service) ProfitReport(ctx context.Context, centerID int64, period string) (ProfitReportDTO, error) {
	month, err := time.Parse("2006-01", period)
	if err != nil {
		return ProfitReportDTO{}, apierr.Field("Период в формате ГГГГ-ММ", "period", "ГГГГ-ММ")
	}
	start := month
	end := month.AddDate(0, 1, 0)
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return ProfitReportDTO{}, err
	}

	rep := ProfitReportDTO{Period: period, ByMethod: map[string]money.Somoni{}, Reversals: []ReversalLineDTO{}}

	payments, err := s.repo.Payments(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range payments {
		p := &payments[i]
		switch p.Status {
		case PayPaid:
			if !inPeriod(p.CreatedAt, start, end) {
				continue
			}
			if p.Method == MethodPoints {
				// Оплата баллами — отдельная строка, не деньги (CTR-FIN-030).
				rep.PointsPaid += p.FinalDiram
				continue
			}
			rep.MoneyReceived += p.FinalDiram
			rep.PointsUsed += p.DiscountDiram
			rep.ByMethod[p.Method] += p.FinalDiram
			if p.ReconciledAt == nil {
				rep.Unreconciled += p.FinalDiram
			}
			if p.SelfReconciled {
				rep.SelfReconciled += p.FinalDiram
			}
		case PayRefunded:
			if p.RefundedAt == nil || !inPeriod(*p.RefundedAt, start, end) {
				continue
			}
			rep.Reversals = append(rep.Reversals, ReversalLineDTO{
				PaymentID: p.ID, ReceiptNo: p.ReceiptNo, Amount: p.FinalDiram, Reason: p.RefundReason, ReversedAt: p.RefundedAt,
			})
		}
	}

	expenses, err := s.repo.Expenses(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range expenses {
		e := &expenses[i]
		if e.Status != ExpenseActive || !inPeriod(e.SpentOn, start, end) {
			continue
		}
		rep.ExpensesDirect += e.AmountDiram
	}

	// Ручные скидки начислений периода — отдельной строкой (CTR-FIN-100), информативно.
	charges, err := s.repo.Charges(ctx, centerID, access.BranchFilter(ctx), 0, &start)
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range charges {
		rep.Discounts += charges[i].DiscountDiram
	}

	salaryStart, salaryEnd := salaryMonthBounds(month)
	accruals, err := s.repo.Accruals(ctx, centerID, AllTeachers(), &salaryStart, &salaryEnd)
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range accruals {
		rep.Salary += accruals[i].AmountDiram
	}
	// Ручные записи зарплаты за месяц входят в зарплатные расходы (CTR-PAY-030): премии увеличивают,
	// авансы и штрафы уменьшают. Отметка выплаты отдельного расхода не создаёт — двойного счёта нет.
	entries, err := s.repo.EntriesForMonth(ctx, centerID, start)
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range entries {
		switch entries[i].Kind {
		case SalaryBonus:
			rep.Salary += entries[i].AmountDiram
		case SalaryAdvance, SalaryFine:
			rep.Salary -= entries[i].AmountDiram
		}
	}

	rep.ExpensesTotal = rep.ExpensesDirect + rep.Salary
	rep.Profit = rep.MoneyReceived - rep.ExpensesTotal
	return rep, nil
}

// DebtorsSummary — свод должников центра (CTR-ANL-010): по каждому ученику суммарный остаток долга и
// просроченная часть (по начислениям с остатком). Ученики без долга исключены; сортировка по убыванию.
func (s *Service) DebtorsSummary(ctx context.Context, centerID int64) ([]DebtorDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	charges, err := s.repo.Charges(ctx, centerID, access.BranchFilter(ctx), 0, nil)
	if err != nil {
		return nil, err
	}
	type agg struct {
		outstanding, overdue money.Somoni
		count                int
	}
	byStudent := map[int64]*agg{}
	for i := range charges {
		c := &charges[i]
		out := c.TotalDiram - c.PaidDiram
		if out <= 0 {
			continue
		}
		a := byStudent[c.StudentID]
		if a == nil {
			a = &agg{}
			byStudent[c.StudentID] = a
		}
		a.outstanding += out
		a.count++
		if chargeOverdue(c.Period, out) {
			a.overdue += out
		}
	}
	names, err := s.repo.StudentNames(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]DebtorDTO, 0, len(byStudent))
	for sid, a := range byStudent {
		out = append(out, DebtorDTO{
			StudentID: sid, StudentName: names[sid],
			Outstanding: a.outstanding, Overdue: a.overdue, Charges: a.count,
		})
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Outstanding != out[j].Outstanding {
			return out[i].Outstanding > out[j].Outstanding
		}
		return out[i].StudentID < out[j].StudentID
	})
	return out, nil
}

// inPeriod проверяет, что момент t попадает в полуинтервал [start, end).
func inPeriod(t, start, end time.Time) bool {
	return !t.Before(start) && t.Before(end)
}
