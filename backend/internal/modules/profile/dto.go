package profile

// ProfileDTO — свой профиль. StudentPhotoURL — фото ученика, которое загрузил родитель (только для ученика).
type ProfileDTO struct {
	AccountID       int64   `json:"accountId"`
	Phone           string  `json:"phone"`
	DisplayName     string  `json:"displayName"`
	Language        string  `json:"language"`
	AvatarURL       *string `json:"avatarUrl"`
	StudentPhotoURL *string `json:"studentPhotoUrl,omitempty"`
}

// UpdateProfileRequest — изменяемые поля профиля; nil — не менять.
type UpdateProfileRequest struct {
	DisplayName *string `json:"displayName"`
	Language    *string `json:"language"`
}

// UploadRequest — заявка на загрузку фото: тип и размер (сервер выдаёт предподписанную ссылку, ADR 0019).
type UploadRequest struct {
	ContentType string `json:"contentType"`
	SizeBytes   int64  `json:"sizeBytes"`
}

// UploadDTO — ссылка на загрузку файла.
type UploadDTO struct {
	FileID    int64  `json:"fileId"`
	UploadURL string `json:"uploadUrl"`
}

// ChildProfileDTO — профиль ребёнка для родителя: ФИО ведёт центр, имя и фото — семья.
type ChildProfileDTO struct {
	StudentID   int64   `json:"studentId"`
	Name        string  `json:"name"`
	DisplayName string  `json:"displayName"`
	PhotoURL    *string `json:"photoUrl"`
}

// UpdateChildRequest — имя ребёнка в профиле семьи; nil — не менять.
type UpdateChildRequest struct {
	DisplayName *string `json:"displayName"`
}

// ChangePasswordRequest — смена своего пароля сотрудником.
type ChangePasswordRequest struct {
	CurrentPassword string `json:"currentPassword"`
	NewPassword     string `json:"newPassword"`
}

// ChangePhoneRequest — запрос смены номера телефона.
type ChangePhoneRequest struct {
	NewPhone string `json:"newPhone"`
}

// ConfirmPhoneRequest — код подтверждения нового номера.
type ConfirmPhoneRequest struct {
	Code string `json:"code"`
}
