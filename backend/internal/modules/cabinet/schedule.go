package cabinet

import (
	"context"
	"fmt"
	"math"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/modules/centers"
)

// tjZone — деловой пояс Таджикистана (UTC+5), единый источник — пакет clock (ADR 0018). Расписание —
// настенное время центра, поэтому «сегодня/завтра/через N мин» считаются в этом поясе.
var tjZone = clock.Dushanbe()

// UpcomingLesson — ближайшее занятие для дашборда (CTR-DSH-010).
type UpcomingLesson struct {
	GroupID int64     `json:"groupId"`
	Group   string    `json:"group"`
	Teacher string    `json:"teacher"`
	Start   string    `json:"start"`
	End     string    `json:"end"`
	When    string    `json:"when"`
	at      time.Time // для сортировки, в ответ не выводится
}

// mondayIndex переводит день недели Go (Вс=0..Сб=6) в индекс недели с понедельника (Пн=0..Вс=6).
func mondayIndex(wd time.Weekday) int { return (int(wd) + 6) % 7 }

// dayDiff — разница в календарных днях между датами a и b в поясе tjZone.
func dayDiff(a, b time.Time) int {
	ay, am, ad := a.In(tjZone).Date()
	by, bm, bd := b.In(tjZone).Date()
	da := time.Date(ay, am, ad, 0, 0, 0, 0, tjZone)
	dbt := time.Date(by, bm, bd, 0, 0, 0, 0, tjZone)
	return int(math.Round(dbt.Sub(da).Hours() / 24))
}

// whenLabel — человекочитаемая подпись времени занятия относительно now (CTR-DSH-010, крит.3).
func whenLabel(now, at time.Time) string {
	now, at = now.In(tjZone), at.In(tjZone)
	if diff := at.Sub(now); diff >= 0 && diff < time.Hour {
		m := int(math.Round(diff.Minutes()))
		if m < 1 {
			m = 1
		}
		return fmt.Sprintf("через %d мин", m)
	}
	hm := at.Format("15:04")
	switch dayDiff(now, at) {
	case 0:
		return "сегодня, " + hm
	case 1:
		return "завтра, " + hm
	default:
		return weekDays[mondayIndex(at.Weekday())] + ", " + hm
	}
}

// upcoming собирает ближайшие занятия активных групп в окне их дат (StartsAt/EndsAt), max штук.
func upcoming(now time.Time, groups []Group, names map[int64]string, max int) []UpcomingLesson {
	out := []UpcomingLesson{}
	for _, g := range groups {
		if g.Status != GroupActive {
			continue
		}
		mins := toMinutes(g.StartTime)
		days := g.DayList()
		for d := 0; d <= 13; d++ {
			date := now.In(tjZone).AddDate(0, 0, d)
			if !containsInt(days, mondayIndex(date.Weekday())) {
				continue
			}
			at := time.Date(date.Year(), date.Month(), date.Day(), mins/60, mins%60, 0, 0, tjZone)
			if !at.After(now) {
				continue
			}
			if g.StartsAt != nil && at.Before(*g.StartsAt) {
				continue
			}
			if g.EndsAt != nil && at.After(*g.EndsAt) {
				continue
			}
			out = append(out, UpcomingLesson{
				GroupID: g.ID, Group: g.Name, Teacher: teacherNameFor(names, g.TeacherID),
				Start: g.StartTime, End: addMinutes(g.StartTime, g.DurationMin), When: whenLabel(now, at), at: at,
			})
		}
	}
	sort.SliceStable(out, func(a, b int) bool { return out[a].at.Before(out[b].at) })
	if len(out) > max {
		out = out[:max]
	}
	return out
}

// ScheduleLesson — занятие в недельной сетке.
type ScheduleLesson struct {
	GroupID   int64  `json:"groupId"`
	Group     string `json:"group"`
	Course    string `json:"course"`
	Branch    string `json:"branch"`
	TeacherID *int64 `json:"teacherId"`
	Teacher   string `json:"teacher"`
	Start     string `json:"start"`
	End       string `json:"end"`
	Members   int    `json:"members"`
	Capacity  int    `json:"capacity"`
}

// ScheduleDay — один день недели с занятиями.
type ScheduleDay struct {
	Day     string           `json:"day"`
	Index   int              `json:"index"`
	Lessons []ScheduleLesson `json:"lessons"`
}

// ScheduleResponse — ответ cabinet.schedule (CTR-SCH-010).
type ScheduleResponse struct {
	Center  centers.DTO   `json:"center"`
	Days    []ScheduleDay `json:"days"`
	Totals  ScheduleTotal `json:"totals"`
	Options struct {
		Branches []string   `json:"branches"`
		Teachers []GroupRef `json:"teachers"`
	} `json:"options"`
}

// ScheduleTotal — итоги расписания.
type ScheduleTotal struct {
	Groups  int `json:"groups"`
	Lessons int `json:"lessons"`
}

// Schedule возвращает недельную сетку занятий активных групп центра (CTR-SCH-010).
func (s *Service) Schedule(ctx context.Context, centerID int64, branch string, teacherID *int64) (ScheduleResponse, error) {
	centerDTO, err := s.centers.DTOByID(ctx, centerID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	groups, err := s.repo.ActiveGroups(ctx, centerID, access.BranchFilter(ctx), branch, teacherID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	counts, err := s.repo.MemberCounts(ctx, centerID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	names, err := s.teacherNames(ctx, centerID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	days := make([]ScheduleDay, len(weekDays))
	lessonsTotal := 0
	for i, label := range weekDays {
		day := ScheduleDay{Day: label, Index: i, Lessons: []ScheduleLesson{}}
		for _, g := range groups {
			if !containsInt(g.DayList(), i) {
				continue
			}
			day.Lessons = append(day.Lessons, ScheduleLesson{
				GroupID: g.ID, Group: g.Name, Course: g.Course, Branch: g.Branch, TeacherID: g.TeacherID,
				Teacher: teacherNameFor(names, g.TeacherID), Start: g.StartTime, End: addMinutes(g.StartTime, g.DurationMin),
				Members: counts[g.ID], Capacity: g.Capacity,
			})
		}
		sort.SliceStable(day.Lessons, func(a, b int) bool { return day.Lessons[a].Start < day.Lessons[b].Start })
		lessonsTotal += len(day.Lessons)
		days[i] = day
	}
	teachers, err := s.repo.Teachers(ctx, centerID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	branches, err := s.repo.Branches(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ScheduleResponse{}, err
	}
	res := ScheduleResponse{Center: centerDTO, Days: days, Totals: ScheduleTotal{Groups: len(groups), Lessons: lessonsTotal}}
	res.Options.Branches = branches
	for _, t := range teachers {
		res.Options.Teachers = append(res.Options.Teachers, GroupRef{ID: t.ID, Name: t.Name})
	}
	return res, nil
}

func containsInt(xs []int, v int) bool {
	for _, x := range xs {
		if x == v {
			return true
		}
	}
	return false
}
