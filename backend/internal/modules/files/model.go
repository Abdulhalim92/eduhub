package files

import "time"

// Статусы файла.
const (
	StatusPending  = "pending"
	StatusUploaded = "uploaded"
)

// File — метаданные файла центра (ADR 0019). Содержимое — в объектном хранилище по StorageKey.
type File struct {
	ID          int64     `gorm:"column:id;primaryKey"`
	CenterID    int64     `gorm:"column:center_id"`
	Kind        string    `gorm:"column:kind"`
	ContentType string    `gorm:"column:content_type"`
	SizeBytes   int64     `gorm:"column:size_bytes"`
	StorageKey  string    `gorm:"column:storage_key"`
	Status      string    `gorm:"column:status"`
	CreatedAt   time.Time `gorm:"column:created_at"`
	// StudentID — ученик, загрузивший файл для сдачи ДЗ (BR-047); nil — файл загрузил сотрудник центра.
	StudentID *int64 `gorm:"column:student_id"`
	// StaffID — преподаватель, загрузивший файл материала курса (BR-065); nil — не сотрудник-преподаватель.
	StaffID *int64 `gorm:"column:staff_id"`
	// Name — имя файла для показа (sanitizeName); пустое — имя не передано.
	Name string `gorm:"column:name"`
}

// TableName задаёт имя таблицы для GORM.
func (File) TableName() string { return "files" }
