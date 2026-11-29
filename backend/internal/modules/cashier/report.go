package cashier

import (
	"context"
	"time"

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

	rep := ProfitReportDTO{Period: period, ByMethod: map[string]money.Diram{}, Reversals: []ReversalLineDTO{}}

	payments, err := s.repo.Payments(ctx, centerID)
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

	expenses, err := s.repo.Expenses(ctx, centerID)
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

	endInclusive := end.Add(-time.Nanosecond)
	accruals, err := s.repo.Accruals(ctx, centerID, 0, &start, &endInclusive)
	if err != nil {
		return ProfitReportDTO{}, err
	}
	for i := range accruals {
		rep.Salary += accruals[i].AmountDiram
	}

	rep.ExpensesTotal = rep.ExpensesDirect + rep.Salary
	rep.Profit = rep.MoneyReceived - rep.ExpensesTotal
	return rep, nil
}

// inPeriod проверяет, что момент t попадает в полуинтервал [start, end).
func inPeriod(t, start, end time.Time) bool {
	return !t.Before(start) && t.Before(end)
}
