// Package profile — профиль пользователя (SYS-ACC-050): отображаемое имя, язык, аватар; профиль ребёнка у родителя
// (имя и фото). Личные файлы лежат в account_files и не расходуют квоту центра. Фото ребёнка видят только ребёнок
// и его родители (BR-050): ни один DTO центра, журнала, чата и историй его не читает.
package profile

const (
	maxPhotoBytes = 5 << 20 // 5 МБ (Q-052)
	maxNameRunes  = 100
	kindAvatar    = "avatar"
	kindChild     = "child_photo"
)

// allowedPhotoTypes — изображения для аватара и фото ребёнка (Q-052).
var allowedPhotoTypes = map[string]bool{"image/jpeg": true, "image/png": true, "image/webp": true}

var languages = map[string]bool{"ru": true, "tg": true}

// accountRow — поля профиля аккаунта.
type accountRow struct {
	Phone        string `gorm:"column:phone"`
	DisplayName  string `gorm:"column:display_name"`
	Locale       string `gorm:"column:locale"`
	AvatarFileID *int64 `gorm:"column:avatar_file_id"`
}

// childRow — поля профиля ребёнка.
type childRow struct {
	Name        string `gorm:"column:name"`
	ProfileName string `gorm:"column:profile_name"`
	PhotoFileID *int64 `gorm:"column:photo_file_id"`
}

// newFile — личный файл для записи.
type newFile struct {
	AccountID   int64
	Kind        string
	StudentID   *int64
	ContentType string
	SizeBytes   int64
	StorageKey  string
}
