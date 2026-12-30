package transfers

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// CreateRequest — тело заявки родителя.
type CreateRequest struct {
	GroupID          int64        `json:"groupId"`
	Period           string       `json:"period"` // ГГГГ-ММ
	Amount           money.Somoni `json:"amount"`
	TxNo             string       `json:"txNo"`
	CardLast4        string       `json:"cardLast4"`
	TransferredOn    string       `json:"transferredOn"` // ГГГГ-ММ-ДД
	ScreenshotFileID *int64       `json:"screenshotFileId"`
}

// RejectRequest — тело отклонения заявки.
type RejectRequest struct {
	Reason string `json:"reason"`
}

// TransferRequestDTO — заявка в ответах.
type TransferRequestDTO struct {
	ID               int64        `json:"id"`
	StudentID        int64        `json:"studentId"`
	StudentName      string       `json:"studentName,omitempty"`
	GroupID          int64        `json:"groupId"`
	GroupName        string       `json:"groupName,omitempty"`
	Period           string       `json:"period"`
	Amount           money.Somoni `json:"amount"`
	TxNo             string       `json:"txNo"`
	CardLast4        string       `json:"cardLast4"`
	TransferredOn    string       `json:"transferredOn"`
	ScreenshotFileID *int64       `json:"screenshotFileId"`
	Status           string       `json:"status"`
	Reason           string       `json:"reason"`
	PaymentID        *int64       `json:"paymentId"`
	DecidedAt        *time.Time   `json:"decidedAt"`
	CreatedAt        time.Time    `json:"createdAt"`
}

// TransferRequestsListResponse — страница заявок.
type TransferRequestsListResponse struct {
	Items    []TransferRequestDTO `json:"items"`
	Total    int64                `json:"total"`
	Page     int                  `json:"page"`
	PageSize int                  `json:"pageSize"`
}

func transferRequestToDTO(r TransferRequest, student, group string) TransferRequestDTO {
	return TransferRequestDTO{ID: r.ID, StudentID: r.StudentID, StudentName: student, GroupID: r.GroupID, GroupName: group,
		Period: r.Period.Format("2006-01"), Amount: r.Amount, TxNo: r.TxNo, CardLast4: r.CardLast4,
		TransferredOn: r.TransferredOn.Format("2006-01-02"), ScreenshotFileID: r.ScreenshotFileID, Status: r.Status,
		Reason: r.Reason, PaymentID: r.PaymentID, DecidedAt: r.DecidedAt, CreatedAt: r.CreatedAt}
}
