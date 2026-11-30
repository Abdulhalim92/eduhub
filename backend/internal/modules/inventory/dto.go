package inventory

import "time"

// CreateAssetRequest — тело создания актива.
type CreateAssetRequest struct {
	Name     string `json:"name"`
	Category string `json:"category"`
}

// AssetDTO — актив для ответа.
type AssetDTO struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Category string `json:"category"`
	Status   string `json:"status"`
}

func assetToDTO(a *Asset) AssetDTO {
	return AssetDTO{ID: a.ID, Name: a.Name, Category: a.Category, Status: a.Status}
}

// IssueRequest — тело выдачи актива.
type IssueRequest struct {
	HolderKind string `json:"holderKind"`
	HolderID   int64  `json:"holderId"`
	Note       string `json:"note"`
}

// IssueDTO — выдача для ответа.
type IssueDTO struct {
	ID         int64      `json:"id"`
	AssetID    int64      `json:"assetId"`
	HolderKind string     `json:"holderKind"`
	HolderID   int64      `json:"holderId"`
	Note       string     `json:"note"`
	Status     string     `json:"status"`
	IssuedAt   time.Time  `json:"issuedAt"`
	ReturnedAt *time.Time `json:"returnedAt,omitempty"`
}

func issueToDTO(i *AssetIssue) IssueDTO {
	return IssueDTO{
		ID: i.ID, AssetID: i.AssetID, HolderKind: i.HolderKind, HolderID: i.HolderID, Note: i.Note,
		Status: i.Status, IssuedAt: i.IssuedAt, ReturnedAt: i.ReturnedAt,
	}
}
