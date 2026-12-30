package cabinet

import (
	"fmt"
	"strings"
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// StaffDTO — сотрудник для ответа.
type StaffDTO struct {
	ID        int64     `json:"id"`
	Name      string    `json:"name"`
	Role      string    `json:"role"`
	RoleLabel string    `json:"roleLabel"`
	Phone     string    `json:"phone"`
	Status    string    `json:"status"`
	HiredAt   time.Time `json:"hiredAt"`
	HasAccess bool      `json:"hasAccess"`
	// SuspendedReason — причина приостановки (plan_downgrade | plan_change); null, если сотрудник не приостановлен.
	SuspendedReason *string `json:"suspendedReason"`
}

func staffDTO(s Staff, hasAccess bool) StaffDTO {
	return StaffDTO{ID: s.ID, Name: s.Name, Role: s.Role, RoleLabel: staffRoleLabels[s.Role], Phone: s.Phone, Status: s.Status, HiredAt: s.HiredAt, HasAccess: hasAccess, SuspendedReason: s.SuspendedReason}
}

// StudentDTO — ученик для ответа (stuDto).
type StudentDTO struct {
	ID          int64     `json:"id"`
	Name        string    `json:"name"`
	Phone       string    `json:"phone"`
	Status      string    `json:"status"`
	StatusLabel string    `json:"statusLabel"`
	JoinedAt    time.Time `json:"joinedAt"`
	Coin        int       `json:"coin"`
	HasAccess   bool      `json:"hasAccess"`
	GroupID     *int64    `json:"groupId"`
	Group       string    `json:"group"`
	Branch      string    `json:"branch"`
}

func studentStatusLabel(status string) string {
	if status == StudentBlocked {
		return "Заблокирован"
	}
	return "Активен"
}

func studentDTO(s Student, grp *Group, hasAccess bool) StudentDTO {
	dto := StudentDTO{
		ID: s.ID, Name: s.Name, Phone: s.Phone, Status: s.Status, StatusLabel: studentStatusLabel(s.Status),
		JoinedAt: s.JoinedAt, Coin: s.Coin, HasAccess: hasAccess, GroupID: s.GroupID,
	}
	if grp != nil {
		dto.Group = grp.Name
		dto.Branch = grp.Branch
	}
	return dto
}

// GroupDTO — группа для ответа (grpDto).
type GroupDTO struct {
	ID           int64        `json:"id"`
	Name         string       `json:"name"`
	Course       string       `json:"course"`
	CourseID     *int64       `json:"courseId"` // прикреплённый курс группы (BR-042), null — не прикреплён
	Branch       string       `json:"branch"`
	TeacherID    *int64       `json:"teacherId"`
	Teacher      string       `json:"teacher"`
	RoomID       *int64       `json:"roomId"`
	Status       string       `json:"status"`
	StatusLabel  string       `json:"statusLabel"`
	Days         []int        `json:"days"`
	StartTime    string       `json:"startTime"`
	DurationMin  int          `json:"durationMin"`
	EndTime      string       `json:"endTime"`
	Schedule     string       `json:"schedule"`
	HWPoints     int          `json:"hwPoints"`
	VisitPoints  int          `json:"visitPoints"`
	ExamDay      int          `json:"examDay"`
	ExamDayLabel string       `json:"examDayLabel"`
	ExamPoints   int          `json:"examPoints"`
	StartsAt     *time.Time   `json:"startsAt"`
	EndsAt       *time.Time   `json:"endsAt"`
	Capacity     int          `json:"capacity"`
	Price        money.Somoni `json:"price"`
	Members      int          `json:"members"`
	LowFill      bool         `json:"lowFill"`
}

func groupDTO(g Group, members int, teacher string) GroupDTO {
	days := g.DayList()
	labels := make([]string, 0, len(days))
	for _, d := range days {
		labels = append(labels, dayLabel(d))
	}
	status := "Активна"
	if g.Status == GroupArchived {
		status = "В архиве"
	}
	return GroupDTO{
		ID: g.ID, Name: g.Name, Course: g.Course, CourseID: g.CourseID, Branch: g.Branch, TeacherID: g.TeacherID, Teacher: teacher, RoomID: g.RoomID,
		Status: g.Status, StatusLabel: status, Days: days, StartTime: g.StartTime, DurationMin: g.DurationMin,
		EndTime: addMinutes(g.StartTime, g.DurationMin), Schedule: strings.Join(labels, ", "),
		HWPoints: g.HWPoints, VisitPoints: g.VisitPoints, ExamDay: g.ExamDay, ExamDayLabel: dayLabel(g.ExamDay),
		ExamPoints: g.ExamPoints, StartsAt: g.StartsAt, EndsAt: g.EndsAt, Capacity: g.Capacity, Price: g.PriceDiram, Members: members,
		LowFill: g.Status == GroupActive && g.Capacity > 0 && float64(members)/float64(g.Capacity) < 0.5,
	}
}

// UserRow — строка списка учеников центра (CTR-USR). Сотрудники — в отдельном списке (cabinet.staff).
type UserRow struct {
	Key         string `json:"key"`
	ID          int64  `json:"id"`
	Name        string `json:"name"`
	Phone       string `json:"phone"`
	Branch      string `json:"branch"`
	Status      string `json:"status"`
	StatusLabel string `json:"statusLabel"`
	HasAccess   bool   `json:"hasAccess"`
}

func dayLabel(d int) string {
	if d >= 0 && d < len(weekDays) {
		return weekDays[d]
	}
	return "—"
}

func toMinutes(hhmm string) int {
	var h, m int
	if _, err := fmt.Sscanf(hhmm, "%d:%d", &h, &m); err != nil {
		return 0
	}
	return h*60 + m
}

func addMinutes(start string, minutes int) string {
	total := toMinutes(start) + minutes
	return fmt.Sprintf("%02d:%02d", total/60%24, total%60)
}
