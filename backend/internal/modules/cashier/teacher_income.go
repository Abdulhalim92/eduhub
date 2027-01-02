package cashier

import (
	"context"
	"fmt"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// ScheduleSource — расписание преподавателя для прогноза (реализует journal.Service).
type ScheduleSource interface {
	TeacherSchedule(ctx context.Context, centerID, staffID int64, fromStr, toStr string) ([]journal.TeacherScheduleItem, error)
}

// SetSchedule подключает расписание преподавателя для прогноза дохода (BR-064).
func (s *Service) SetSchedule(src ScheduleSource) { s.schedule = src }

// SetClock подменяет текущее время (тесты прогноза).
func (s *Service) SetClock(now func() time.Time) { s.now = now }

// TeacherSchemeDTO — своя схема выплат преподавателя (только просмотр, CTR-PAY-010).
type TeacherSchemeDTO struct {
	ID          int64        `json:"id"`
	GroupID     *int64       `json:"groupId"`
	GroupName   string       `json:"groupName"`
	Type        string       `json:"type"`
	Rate        money.Somoni `json:"rate"`
	Percent     int          `json:"percent"`
	LessonPrice money.Somoni `json:"lessonPrice"`
}

// TeacherSchemes возвращает свои схемы преподавателя в центре: по умолчанию, затем по названию группы.
func (s *Service) TeacherSchemes(ctx context.Context, centerID, teacherID int64) ([]TeacherSchemeDTO, error) {
	if centerID == 0 || teacherID == 0 {
		return nil, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя")
	}
	schemes, err := s.repo.Schemes(ctx, centerID, teacherID)
	if err != nil {
		return nil, err
	}
	names, err := s.repo.GroupNames(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]TeacherSchemeDTO, 0, len(schemes))
	for i := range schemes {
		sc := &schemes[i]
		d := TeacherSchemeDTO{ID: sc.ID, GroupID: sc.GroupID, Type: sc.Type, Rate: sc.RateDiram, Percent: sc.Percent, LessonPrice: sc.LessonPriceDiram}
		if sc.GroupID != nil {
			d.GroupName = names[*sc.GroupID]
		}
		out = append(out, d)
	}
	sort.SliceStable(out, func(i, j int) bool {
		if (out[i].GroupID == nil) != (out[j].GroupID == nil) {
			return out[i].GroupID == nil
		}
		return out[i].GroupName < out[j].GroupName
	})
	return out, nil
}

// ForecastDTO — прогноз дохода за текущий месяц (BR-064): оценка, не гарантия.
type ForecastDTO struct {
	Period           string       `json:"period"`
	Accrued          money.Somoni `json:"accrued"`
	ConductedLessons int          `json:"conductedLessons"`
	PlannedLessons   int          `json:"plannedLessons"`
	Planned          money.Somoni `json:"planned"`
	UnpricedLessons  int          `json:"unpricedLessons"`
	AttendancePct    int          `json:"attendancePct"`
	Total            money.Somoni `json:"total"`
}

// TeacherForecast считает прогноз дохода преподавателя за текущий месяц по Asia/Dushanbe (BR-064).
// Прогноз не попадает в ведомость, выплаты и справки: он только читается.
func (s *Service) TeacherForecast(ctx context.Context, centerID, teacherID int64) (ForecastDTO, error) {
	if centerID == 0 || teacherID == 0 {
		return ForecastDTO{}, apierr.New(apierr.CodeForbidden, "Доступ только для преподавателя")
	}
	if s.schedule == nil {
		return ForecastDTO{}, fmt.Errorf("cashier: forecast: schedule source not set")
	}
	today := s.now().In(clock.Dushanbe())
	month := time.Date(today.Year(), today.Month(), 1, 0, 0, 0, 0, clock.Dushanbe())
	start, end := salaryMonthBounds(month)
	out := ForecastDTO{Period: month.Format("2006-01"), AttendancePct: forecastAttendancePct}

	accruals, err := s.repo.Accruals(ctx, centerID, OnlyTeacher(teacherID), &start, &end)
	if err != nil {
		return ForecastDTO{}, err
	}
	for i := range accruals {
		out.Accrued += accruals[i].AmountDiram
	}
	out.ConductedLessons = len(accruals)

	slots, err := s.schedule.TeacherSchedule(ctx, centerID, teacherID, today.Format("2006-01-02"), end.Format("2006-01-02"))
	if err != nil {
		return ForecastDTO{}, err
	}
	var planned []journal.TeacherScheduleItem
	groupIDs := []int64{}
	seen := map[int64]bool{}
	for _, sl := range slots {
		if sl.Status == journal.LessonConducted {
			continue
		}
		planned = append(planned, sl)
		if !seen[sl.GroupID] {
			seen[sl.GroupID] = true
			groupIDs = append(groupIDs, sl.GroupID)
		}
	}
	active, err := s.repo.ActiveStudents(ctx, centerID, groupIDs)
	if err != nil {
		return ForecastDTO{}, err
	}
	schemes := make(map[int64]*SalaryScheme, len(groupIDs))
	for _, gid := range groupIDs {
		groupID := gid
		sc, err := s.repo.SchemeFor(ctx, s.db, teacherID, &groupID)
		if err != nil {
			return ForecastDTO{}, err
		}
		schemes[gid] = sc
	}
	for _, sl := range planned {
		sc := schemes[sl.GroupID]
		if sc == nil {
			out.UnpricedLessons++
			continue
		}
		amount, _, ok := lessonAmount(sc, expectedHeads(active[sl.GroupID]))
		if !ok {
			out.UnpricedLessons++
			continue
		}
		out.PlannedLessons++
		out.Planned += amount
	}
	out.Total = out.Accrued + out.Planned
	return out, nil
}

// accrualDTOs переводит начисления в DTO с данными занятия: группа, курс, филиал, дата, замена (CTR-PAY-010).
func (s *Service) accrualDTOs(ctx context.Context, centerID int64, accruals []SalaryAccrual) ([]AccrualDTO, error) {
	ids := make([]int64, 0, len(accruals))
	for i := range accruals {
		ids = append(ids, accruals[i].LessonID)
	}
	lessons, err := s.repo.AccrualLessons(ctx, centerID, ids)
	if err != nil {
		return nil, err
	}
	out := make([]AccrualDTO, 0, len(accruals))
	for i := range accruals {
		d := accrualToDTO(&accruals[i])
		if l, ok := lessons[accruals[i].LessonID]; ok {
			d.GroupID, d.GroupName, d.Course, d.Branch = l.GroupID, l.GroupName, l.Course, l.Branch
			d.LessonDate, d.Substitution = l.LessonDate, l.Substitution
		}
		out = append(out, d)
	}
	return out, nil
}
