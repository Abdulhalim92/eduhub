package schedule

import "time"

// RoomRequest — новая аудитория.
type RoomRequest struct {
	BranchID int64  `json:"branchId"`
	Name     string `json:"name"`
	Capacity int    `json:"capacity"`
}

// UpdateRoomRequest — изменение аудитории; nil — не менять.
type UpdateRoomRequest struct {
	Name     *string `json:"name"`
	Capacity *int    `json:"capacity"`
	Status   *string `json:"status"`
}

// RoomDTO — аудитория.
type RoomDTO struct {
	ID         int64  `json:"id"`
	BranchID   int64  `json:"branchId"`
	BranchName string `json:"branchName"`
	Name       string `json:"name"`
	Capacity   int    `json:"capacity"`
	Status     string `json:"status"`
	Groups     int    `json:"groups"` // активных групп в аудитории
}

// ExceptionRequest — новое исключение. holiday: date..dateTo, branchId (nil — весь центр); move: groupId, date
// (день по расписанию), newDate, newStartTime; substitute: groupId, date..dateTo, substituteTeacherId.
type ExceptionRequest struct {
	Kind                string `json:"kind"`
	BranchID            *int64 `json:"branchId"`
	GroupID             *int64 `json:"groupId"`
	Date                string `json:"date"`
	DateTo              string `json:"dateTo"`
	NewDate             string `json:"newDate"`
	NewStartTime        string `json:"newStartTime"`
	SubstituteTeacherID *int64 `json:"substituteTeacherId"`
	Reason              string `json:"reason"`
}

// ExceptionDTO — исключение расписания.
type ExceptionDTO struct {
	ID                  int64     `json:"id"`
	Kind                string    `json:"kind"`
	BranchID            *int64    `json:"branchId"`
	BranchName          string    `json:"branchName"`
	GroupID             *int64    `json:"groupId"`
	GroupName           string    `json:"groupName"`
	Date                string    `json:"date"`
	DateTo              string    `json:"dateTo"`
	NewDate             *string   `json:"newDate"`
	NewStartTime        *string   `json:"newStartTime"`
	SubstituteTeacherID *int64    `json:"substituteTeacherId"`
	SubstituteTeacher   string    `json:"substituteTeacher"`
	Reason              string    `json:"reason"`
	CreatedBy           string    `json:"createdBy"`
	CreatedAt           time.Time `json:"createdAt"`
}

func exceptionToDTO(r exceptionRow) ExceptionDTO {
	d := ExceptionDTO{ID: r.ID, Kind: r.Kind, BranchID: r.BranchID, BranchName: r.BranchName, GroupID: r.GroupID, GroupName: r.GroupName,
		Date: r.Date.Format(dateLayout), DateTo: r.DateTo.Format(dateLayout), NewStartTime: r.NewStartTime,
		SubstituteTeacherID: r.SubstituteTeacherID, SubstituteTeacher: r.SubstituteTeacher, Reason: r.Reason, CreatedBy: r.CreatedBy, CreatedAt: r.CreatedAt}
	if r.NewDate != nil {
		nd := r.NewDate.Format(dateLayout)
		d.NewDate = &nd
	}
	return d
}

// roomToDTO — поля строки и DTO совпадают (теги при приведении не учитываются).
func roomToDTO(r roomRow) RoomDTO { return RoomDTO(r) }
