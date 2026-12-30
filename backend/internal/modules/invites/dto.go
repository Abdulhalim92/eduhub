package invites

import "time"

// CreateRequest — приглашение: логин (номер телефона аккаунта), роль, филиал для администратора и кассира.
type CreateRequest struct {
	Phone    string `json:"phone"`
	Role     string `json:"role"`
	BranchID *int64 `json:"branchId"`
}

// InviteDTO — приглашение для центра и для приглашённого.
type InviteDTO struct {
	ID          int64      `json:"id"`
	CenterID    int64      `json:"centerId"`
	CenterName  string     `json:"centerName"`
	Role        string     `json:"role"`
	RoleLabel   string     `json:"roleLabel"`
	BranchID    *int64     `json:"branchId"`
	BranchName  string     `json:"branchName"`
	InviteeName string     `json:"inviteeName"`
	Phone       string     `json:"phone"`
	InvitedBy   string     `json:"invitedBy"`
	InvitedAt   time.Time  `json:"invitedAt"`
	ExpiresAt   time.Time  `json:"expiresAt"`
	RespondedAt *time.Time `json:"respondedAt"`
	Status      string     `json:"status"`
}

func inviteToDTO(r inviteRow) InviteDTO {
	return InviteDTO{ID: r.ID, CenterID: r.CenterID, CenterName: r.CenterName, Role: r.Role, RoleLabel: roleLabels[r.Role],
		BranchID: r.BranchID, BranchName: r.BranchName, InviteeName: r.InviteeName, Phone: r.Phone, InvitedBy: r.InvitedBy,
		InvitedAt: r.InvitedAt, ExpiresAt: r.ExpiresAt, RespondedAt: r.RespondedAt, Status: r.Status}
}
