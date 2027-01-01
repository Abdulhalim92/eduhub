package rewards

import "time"

// CancelOrderRequest — тело отмены заказа.
type CancelOrderRequest struct {
	Reason string `json:"reason"`
}

// OrderDTO — заказ в ответах.
type OrderDTO struct {
	ID           int64      `json:"id"`
	RewardID     int64      `json:"rewardId"`
	RewardName   string     `json:"rewardName"`
	StudentID    int64      `json:"studentId"`
	StudentName  string     `json:"studentName,omitempty"`
	Points       int        `json:"points"`
	Status       string     `json:"status"`
	CancelReason string     `json:"cancelReason"`
	IssuedAt     *time.Time `json:"issuedAt"`
	CancelledAt  *time.Time `json:"cancelledAt"`
	CreatedAt    time.Time  `json:"createdAt"`
}

// OrdersListResponse — очередь заказов центра.
type OrdersListResponse struct {
	Items    []OrderDTO `json:"items"`
	Total    int64      `json:"total"`
	Page     int        `json:"page"`
	PageSize int        `json:"pageSize"`
}

// CatalogItemDTO — награда в каталоге ученика.
type CatalogItemDTO struct {
	ID          int64  `json:"id"`
	Name        string `json:"name"`
	Category    string `json:"category"`
	Description string `json:"description"`
	ImageFileID *int64 `json:"imageFileId"`
	// ImageURL — предподписанная ссылка на картинку (ADR 0019, 15 минут); null — картинки нет.
	ImageURL   *string `json:"imageUrl"`
	Price      int     `json:"price"`
	Remaining  *int    `json:"remaining"` // null — без ограничения
	Affordable bool    `json:"affordable"`
}

// CatalogDTO — активные награды центра ученика с остатком и баланс его баллов.
type CatalogDTO struct {
	Balance int              `json:"balance"`
	Items   []CatalogItemDTO `json:"items"`
}

func orderToDTO(o Order, rewardName, studentName string) OrderDTO {
	return OrderDTO{ID: o.ID, RewardID: o.RewardID, RewardName: rewardName, StudentID: o.StudentID, StudentName: studentName,
		Points: o.Points, Status: o.Status, CancelReason: o.CancelReason, IssuedAt: o.IssuedAt, CancelledAt: o.CancelledAt, CreatedAt: o.CreatedAt}
}
