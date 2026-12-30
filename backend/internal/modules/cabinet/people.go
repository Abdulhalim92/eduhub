package cabinet

import (
	"context"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/modules/centers"
)

// PeopleGroup — группа в составе центра (без персональных данных).
type PeopleGroup struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Course   string `json:"course"`
	Branch   string `json:"branch"`
	Teacher  string `json:"teacher"`
	Status   string `json:"status"`
	Members  int    `json:"members"`
	Capacity int    `json:"capacity"`
}

// PeopleStudent — ученик в составе центра. Телефон виден SuperAdmin (PLT-CTR-060).
type PeopleStudent struct {
	ID      int64  `json:"id"`
	Name    string `json:"name"`
	Phone   string `json:"phone"`
	Status  string `json:"status"`
	GroupID *int64 `json:"groupId"`
}

// PeopleStaff — сотрудник в составе центра. Телефон виден SuperAdmin (PLT-CTR-060).
type PeopleStaff struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Phone  string `json:"phone"`
	Role   string `json:"role"`
	Status string `json:"status"`
}

// PeopleResponse — состав центра для SuperAdmin: группы, ученики, сотрудники с телефонами; касса,
// платежи и зарплаты не показываются (PLT-CTR-060, BR-022).
type PeopleResponse struct {
	Center   centers.DTO     `json:"center"`
	Groups   []PeopleGroup   `json:"groups"`
	Students []PeopleStudent `json:"students"`
	Staff    []PeopleStaff   `json:"staff"`
}

// People возвращает состав центра с телефонами учеников и сотрудников; касса и финансы скрыты
// (PLT-CTR-060, BR-022).
func (s *Service) People(ctx context.Context, centerID int64) (PeopleResponse, error) {
	centerDTO, err := s.centers.DTOByID(ctx, centerID)
	if err != nil {
		return PeopleResponse{}, err
	}
	groups, err := s.repo.GroupsByCenter(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return PeopleResponse{}, err
	}
	counts, err := s.repo.MemberCounts(ctx, centerID)
	if err != nil {
		return PeopleResponse{}, err
	}
	names, err := s.teacherNames(ctx, centerID)
	if err != nil {
		return PeopleResponse{}, err
	}
	students, err := s.repo.StudentsByCenter(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return PeopleResponse{}, err
	}
	staff, err := s.repo.ActiveStaff(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return PeopleResponse{}, err
	}

	out := PeopleResponse{
		Center:   centerDTO,
		Groups:   make([]PeopleGroup, 0, len(groups)),
		Students: make([]PeopleStudent, 0, len(students)),
		Staff:    make([]PeopleStaff, 0, len(staff)),
	}
	for _, g := range groups {
		out.Groups = append(out.Groups, PeopleGroup{
			ID: g.ID, Name: g.Name, Course: g.Course, Branch: g.Branch,
			Teacher: teacherNameFor(names, g.TeacherID), Status: g.Status,
			Members: counts[g.ID], Capacity: g.Capacity,
		})
	}
	for _, st := range students {
		out.Students = append(out.Students, PeopleStudent{ID: st.ID, Name: st.Name, Phone: st.Phone, Status: st.Status, GroupID: st.GroupID})
	}
	for _, m := range staff {
		out.Staff = append(out.Staff, PeopleStaff{ID: m.ID, Name: m.Name, Phone: m.Phone, Role: m.Role, Status: m.Status})
	}
	return out, nil
}
