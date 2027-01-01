package files

import "time"

// UploadRequest — тело запроса на загрузку файла.
type UploadRequest struct {
	// Name — имя выбранного файла (необязательно): сервер убирает путь и управляющие символы, обрезает до 200 знаков.
	Name        string `json:"name"`
	Kind        string `json:"kind"`
	ContentType string `json:"contentType"`
	SizeBytes   int64  `json:"sizeBytes"`
}

// UploadDTO — ответ на запрос загрузки: id файла и предподписанная ссылка на загрузку.
type UploadDTO struct {
	FileID    int64  `json:"fileId"`
	UploadURL string `json:"uploadUrl"`
}

// FileDTO — метаданные файла.
type FileDTO struct {
	ID          int64     `json:"id"`
	Kind        string    `json:"kind"`
	ContentType string    `json:"contentType"`
	SizeBytes   int64     `json:"sizeBytes"`
	Status      string    `json:"status"`
	CreatedAt   time.Time `json:"createdAt"`
}

func fileToDTO(f *File) FileDTO {
	return FileDTO{
		ID: f.ID, Kind: f.Kind, ContentType: f.ContentType, SizeBytes: f.SizeBytes,
		Status: f.Status, CreatedAt: f.CreatedAt,
	}
}

// ListDTO — список файлов центра с использованием и лимитом хранилища.
type ListDTO struct {
	Items     []FileDTO `json:"items"`
	UsedBytes int64     `json:"usedBytes"`
	LimitGB   int       `json:"limitGb"`
}
