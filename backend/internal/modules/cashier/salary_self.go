package cashier

import (
	"context"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// TeacherSalaryDTO — доходы преподавателя за месяц: начисления, ручные записи и итог к выплате.
type TeacherSalaryDTO struct {
	Period   string           `json:"period"` // YYYY-MM
	Accruals []AccrualDTO     `json:"accruals"`
	Entries  []SalaryEntryDTO `json:"entries"`
	Net      money.Somoni     `json:"net"`
}

// TeacherSalary возвращает начисления, записи и итог преподавателя за месяц (только свои, CTR-PAY-010/030).
// Пустой period — текущий месяц по бизнес-календарю. Итог считает та же salaryNet, что и выплата.
func (s *Service) TeacherSalary(ctx context.Context, centerID, teacherID int64, period string) (TeacherSalaryDTO, error) {
	if centerID == 0 || teacherID == 0 {
		return TeacherSalaryDTO{}, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя")
	}
	if period == "" {
		period = time.Now().In(clock.Dushanbe()).Format("2006-01")
	}
	month, err := parsePeriod(period)
	if err != nil {
		return TeacherSalaryDTO{}, err
	}
	start, end := salaryMonthBounds(month)
	accruals, err := s.repo.Accruals(ctx, centerID, OnlyTeacher(teacherID), &start, &end)
	if err != nil {
		return TeacherSalaryDTO{}, err
	}
	entries, err := s.repo.Entries(ctx, centerID, OnlyTeacher(teacherID), &month)
	if err != nil {
		return TeacherSalaryDTO{}, err
	}
	net, err := s.salaryNet(ctx, centerID, teacherID, month)
	if err != nil {
		return TeacherSalaryDTO{}, err
	}
	out := TeacherSalaryDTO{
		Period: period, Net: net,
		Accruals: make([]AccrualDTO, 0, len(accruals)),
		Entries:  make([]SalaryEntryDTO, 0, len(entries)),
	}
	for i := range accruals {
		out.Accruals = append(out.Accruals, accrualToDTO(&accruals[i]))
	}
	for i := range entries {
		out.Entries = append(out.Entries, salaryEntryToDTO(&entries[i]))
	}
	return out, nil
}

// TeacherPayouts возвращает выплаты преподавателя за все периоды по убыванию периода.
func (s *Service) TeacherPayouts(ctx context.Context, centerID, teacherID int64) ([]SalaryPayoutDTO, error) {
	if centerID == 0 || teacherID == 0 {
		return nil, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя")
	}
	payouts, err := s.repo.Payouts(ctx, centerID, OnlyTeacher(teacherID), nil)
	if err != nil {
		return nil, err
	}
	sort.SliceStable(payouts, func(i, j int) bool {
		if !payouts[i].Period.Equal(payouts[j].Period) {
			return payouts[i].Period.After(payouts[j].Period)
		}
		return payouts[i].ID > payouts[j].ID
	})
	out := make([]SalaryPayoutDTO, 0, len(payouts))
	for i := range payouts {
		out = append(out, salaryPayoutToDTO(&payouts[i]))
	}
	return out, nil
}
