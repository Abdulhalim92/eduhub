package cabinet

import (
	"context"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/modules/centers"
)

var branchStatusLabel = map[string]string{"published": "Активен", "pending": "На модерации", "returned": "Возвращён", "rejected": "Отклонён"}

// DashboardKPI — ключевые показатели кабинета.
type DashboardKPI struct {
	Students        int `json:"students"`
	StudentsBlocked int `json:"studentsBlocked"`
	Teachers        int `json:"teachers"`
	GroupsActive    int `json:"groupsActive"`
	GroupsTotal     int `json:"groupsTotal"`
	Branches        int `json:"branches"`
	BranchesActive  int `json:"branchesActive"`
}

// DashboardBranch — филиал на дашборде.
type DashboardBranch struct {
	Name        string `json:"name"`
	Address     string `json:"address"`
	Status      string `json:"status"`
	StatusLabel string `json:"statusLabel"`
}

// WeekPoint — посещаемость по дню недели (доля present+late от всех отметок занятий центра).
type WeekPoint struct {
	Day     string `json:"day"`
	Percent int    `json:"percent"`
}

// DashboardResponse — ответ cabinet.dashboard (CTR-DSH-010).
type DashboardResponse struct {
	Center   centers.DTO       `json:"center"`
	KPIs     DashboardKPI      `json:"kpis"`
	Branches []DashboardBranch `json:"branches"`
	LowFill  []GroupDTO        `json:"lowFill"`
	Upcoming []UpcomingLesson  `json:"upcoming"`
	Week     []WeekPoint       `json:"week"`
}

// Dashboard возвращает показатели центра, филиалы и группы с низкой заполненностью (CTR-DSH-010).
func (s *Service) Dashboard(ctx context.Context, centerID int64) (DashboardResponse, error) {
	centerDTO, err := s.centers.DTOByID(ctx, centerID)
	if err != nil {
		return DashboardResponse{}, err
	}
	students, err := s.repo.StudentsByCenter(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return DashboardResponse{}, err
	}
	groups, err := s.repo.GroupsByCenter(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return DashboardResponse{}, err
	}
	teachers, err := s.repo.Teachers(ctx, centerID)
	if err != nil {
		return DashboardResponse{}, err
	}
	counts, err := s.repo.MemberCounts(ctx, centerID)
	if err != nil {
		return DashboardResponse{}, err
	}
	names, err := s.teacherNames(ctx, centerID)
	if err != nil {
		return DashboardResponse{}, err
	}
	branchRows, err := s.repo.BranchRows(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return DashboardResponse{}, err
	}

	kpi := DashboardKPI{Teachers: len(teachers)}
	for _, st := range students {
		kpi.Students++
		if st.Status == StudentBlocked {
			kpi.StudentsBlocked++
		}
	}
	lowFill := []GroupDTO{}
	for _, g := range groups {
		kpi.GroupsTotal++
		if g.Status == GroupActive {
			kpi.GroupsActive++
			dto := groupDTO(g, counts[g.ID], teacherNameFor(names, g.TeacherID))
			if dto.LowFill {
				lowFill = append(lowFill, dto)
			}
		}
	}
	sort.SliceStable(lowFill, func(a, b int) bool {
		return fillRatio(lowFill[a]) < fillRatio(lowFill[b])
	})
	if len(lowFill) > 3 {
		lowFill = lowFill[:3]
	}

	branches := make([]DashboardBranch, 0, len(branchRows))
	for _, b := range branchRows {
		label := branchStatusLabel[b.Status]
		if label == "" {
			label = "—"
		}
		branches = append(branches, DashboardBranch{Name: b.Branch, Address: b.Address, Status: b.Status, StatusLabel: label})
		if b.Status == "published" {
			kpi.BranchesActive++
		}
	}
	kpi.Branches = len(branches)

	now := time.Now().UTC()
	from := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC).AddDate(0, 0, -6)
	attRows, err := s.repo.WeeklyAttendance(ctx, centerID, from)
	if err != nil {
		return DashboardResponse{}, err
	}
	byDay := make(map[int]WeekdayAttendanceRow, len(attRows))
	for _, a := range attRows {
		byDay[a.ISODoW] = a
	}
	week := make([]WeekPoint, len(weekDays))
	for i, d := range weekDays {
		percent := 0                                // нет отметок за день — 0, а не выдуманное значение
		if a, ok := byDay[i+1]; ok && a.Total > 0 { // weekDays[0]=Пн ↔ ISODOW 1
			percent = int(float64(a.Present)/float64(a.Total)*100 + 0.5)
		}
		week[i] = WeekPoint{Day: d, Percent: percent}
	}
	upcomingLessons := upcoming(now, groups, names, 3)
	return DashboardResponse{Center: centerDTO, KPIs: kpi, Branches: branches, LowFill: lowFill, Upcoming: upcomingLessons, Week: week}, nil
}

func fillRatio(g GroupDTO) float64 {
	if g.Capacity == 0 {
		return 0
	}
	return float64(g.Members) / float64(g.Capacity)
}
