package journal

import (
	"context"
	"time"

	"gorm.io/gorm"
)

// Исключения расписания (CTR-SCH-010): каникулы и праздники центра или филиала, перенос занятия группы на
// другой день и время, замена преподавателя группы на период. Слоты занятий строятся только здесь, чтобы
// журнал, расписание преподавателя, «Начать урок» и проверка конфликтов видели одно и то же.

// ExceptionRow — строка schedule_exceptions.
type ExceptionRow struct {
	ID                  int64      `gorm:"column:id"`
	Kind                string     `gorm:"column:kind"`
	BranchID            *int64     `gorm:"column:branch_id"`
	GroupID             *int64     `gorm:"column:group_id"`
	Date                time.Time  `gorm:"column:date"`
	DateTo              time.Time  `gorm:"column:date_to"`
	NewDate             *time.Time `gorm:"column:new_date"`
	NewStartTime        *string    `gorm:"column:new_start_time"`
	SubstituteTeacherID *int64     `gorm:"column:substitute_teacher_id"`
}

type move struct {
	from, to time.Time
	start    string
}

// groupExceptions — исключения, действующие на одну группу.
type groupExceptions struct {
	holidays map[time.Time]bool
	out      map[time.Time]move // исходный день → перенос
	in       map[time.Time]move // новый день → перенос
	subs     []ExceptionRow
}

// PlannedSlot — занятие по расписанию группы на дату с учётом исключений.
type PlannedSlot struct {
	GroupID     int64
	GroupName   string
	Date        time.Time
	StartTime   string
	DurationMin int
	TeacherID   *int64
	RoomID      *int64
	MovedFrom   *time.Time
}

// SlotState — почему на дату нет слота по расписанию.
type SlotState struct {
	Holiday  bool
	MovedTo  *time.Time
	Disabled bool // вне периода или не день расписания
}

func exceptionsFor(rows []ExceptionRow, g GroupRow) groupExceptions {
	ex := groupExceptions{holidays: map[time.Time]bool{}, out: map[time.Time]move{}, in: map[time.Time]move{}}
	for _, r := range rows {
		switch {
		case r.Kind == "holiday" && (r.BranchID == nil || (g.BranchID != nil && *g.BranchID == *r.BranchID)):
			for d := dayOf(r.Date); !d.After(dayOf(r.DateTo)); d = d.AddDate(0, 0, 1) {
				ex.holidays[d] = true
			}
		case r.GroupID == nil || *r.GroupID != g.ID:
		case r.Kind == "move" && r.NewDate != nil && r.NewStartTime != nil:
			m := move{from: dayOf(r.Date), to: dayOf(*r.NewDate), start: *r.NewStartTime}
			ex.out[m.from], ex.in[m.to] = m, m
		case r.Kind == "substitute":
			ex.subs = append(ex.subs, r)
		}
	}
	return ex
}

func (ex groupExceptions) teacherOn(g GroupRow, d time.Time) *int64 {
	for _, s := range ex.subs {
		if !d.Before(dayOf(s.Date)) && !d.After(dayOf(s.DateTo)) {
			return s.SubstituteTeacherID
		}
	}
	return g.TeacherID
}

// regularDay — день расписания группы в её периоде (без учёта исключений).
func regularDay(g GroupRow, d time.Time) bool {
	if g.StartsAt != nil && d.Before(dayOf(*g.StartsAt)) {
		return false
	}
	if g.EndsAt != nil && d.After(dayOf(*g.EndsAt)) {
		return false
	}
	return containsInt(parseDays(g.Days), weekdayIndex(int(d.Weekday())))
}

// slotOn — слот группы на дату или причина его отсутствия.
func (ex groupExceptions) slotOn(g GroupRow, d time.Time) (*PlannedSlot, SlotState) {
	d = dayOf(d)
	if ex.holidays[d] {
		return nil, SlotState{Holiday: true}
	}
	base := PlannedSlot{GroupID: g.ID, GroupName: g.Name, Date: d, StartTime: g.StartTime, DurationMin: g.DurationMin,
		TeacherID: ex.teacherOn(g, d), RoomID: g.RoomID}
	if m, ok := ex.in[d]; ok {
		from := m.from
		base.StartTime, base.MovedFrom = m.start, &from
		return &base, SlotState{}
	}
	if m, ok := ex.out[d]; ok {
		to := m.to
		return nil, SlotState{MovedTo: &to}
	}
	if !regularDay(g, d) {
		return nil, SlotState{Disabled: true}
	}
	return &base, SlotState{}
}

func (ex groupExceptions) slots(g GroupRow, from, to time.Time) []PlannedSlot {
	var out []PlannedSlot
	for d := from; !d.After(to); d = d.AddDate(0, 0, 1) {
		if s, _ := ex.slotOn(g, d); s != nil {
			out = append(out, *s)
		}
	}
	return out
}

// SlotFor — слот группы на дату с учётом исключений.
func (s *Service) SlotFor(ctx context.Context, tx *gorm.DB, g GroupRow, date time.Time) (*PlannedSlot, SlotState, error) {
	date = dayOf(date)
	rows, err := s.repo.ScheduleExceptions(ctx, tx, g.CenterID, date, date)
	if err != nil {
		return nil, SlotState{}, err
	}
	slot, st := exceptionsFor(rows, g).slotOn(g, date)
	return slot, st, nil
}

// SlotsOn — слоты всех активных групп центра на дату (проверка конфликтов переносов и замен, BR-024).
// excludeGroup — группа, которую не учитывать (0 — все).
func (s *Service) SlotsOn(ctx context.Context, tx *gorm.DB, centerID int64, date time.Time, excludeGroup int64) ([]PlannedSlot, error) {
	date = dayOf(date)
	groups, err := s.repo.ActiveGroups(ctx, tx, centerID, excludeGroup)
	if err != nil {
		return nil, err
	}
	rows, err := s.repo.ScheduleExceptions(ctx, tx, centerID, date, date)
	if err != nil {
		return nil, err
	}
	var out []PlannedSlot
	for _, g := range groups {
		if slot, _ := exceptionsFor(rows, g).slotOn(g, date); slot != nil {
			out = append(out, *slot)
		}
	}
	return out, nil
}

// GroupSlots — слоты группы в диапазоне дат с учётом исключений.
func (s *Service) GroupSlots(ctx context.Context, tx *gorm.DB, g GroupRow, from, to time.Time) ([]PlannedSlot, error) {
	rows, err := s.repo.ScheduleExceptions(ctx, tx, g.CenterID, dayOf(from), dayOf(to))
	if err != nil {
		return nil, err
	}
	return exceptionsFor(rows, g).slots(g, dayOf(from), dayOf(to)), nil
}
