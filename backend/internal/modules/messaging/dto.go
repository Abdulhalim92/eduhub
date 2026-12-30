package messaging

import "time"

// OpenDialogRequest — открыть диалог с собеседником.
type OpenDialogRequest struct {
	AccountID int64 `json:"accountId"`
}

// SendRequest — тело сообщения.
type SendRequest struct {
	Text string `json:"text"`
}

// RoleDTO — роль контакта в центре.
type RoleDTO struct {
	Role       string `json:"role"`
	CenterID   int64  `json:"centerId"`
	CenterName string `json:"centerName"`
}

// ContactDTO — возможный собеседник: без телефона (BR-049); фото — только у взрослых (BR-050).
type ContactDTO struct {
	AccountID int64     `json:"accountId"`
	Name      string    `json:"name"`
	AvatarURL *string   `json:"avatarUrl"`
	Roles     []RoleDTO `json:"roles"`
}

// PeerDTO — собеседник в диалоге.
type PeerDTO struct {
	AccountID int64   `json:"accountId"`
	Name      string  `json:"name"`
	AvatarURL *string `json:"avatarUrl"`
}

// MessageDTO — сообщение; Mine — отправлено текущим пользователем.
type MessageDTO struct {
	ID        int64     `json:"id"`
	DialogID  int64     `json:"dialogId"`
	Text      string    `json:"text"`
	Mine      bool      `json:"mine"`
	CreatedAt time.Time `json:"createdAt"`
}

// DialogDTO — диалог со счётчиком непрочитанных и последним сообщением.
type DialogDTO struct {
	ID          int64       `json:"id"`
	Peer        PeerDTO     `json:"peer"`
	LastMessage *MessageDTO `json:"lastMessage"`
	Unread      int64       `json:"unread"`
}

// MessagesQuery — выборка сообщений: Before — старше id, After — новее id, иначе последние; Limit — до 100.
type MessagesQuery struct {
	Before int64
	After  int64
	Limit  int
}

// MessagesListResponse — сообщения по возрастанию id; HasMore — есть ещё в направлении выборки.
type MessagesListResponse struct {
	Items   []MessageDTO `json:"items"`
	HasMore bool         `json:"hasMore"`
}

func messageToDTO(r messageRow, accountID int64) MessageDTO {
	return MessageDTO{ID: r.ID, DialogID: r.DialogID, Text: r.Text, Mine: r.Sender == accountID, CreatedAt: r.CreatedAt}
}
