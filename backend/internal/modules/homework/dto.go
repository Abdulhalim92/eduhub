package homework

import "time"

// CreateRequest — тело создания задания.
type CreateRequest struct {
	Title    string     `json:"title"`
	Body     string     `json:"body"`
	Mode     string     `json:"mode"`
	Deadline *time.Time `json:"deadline"`
	LessonID *int64     `json:"lessonId"`
	// AcceptLate — принимать сдачу после срока с пометкой; null — да (по умолчанию).
	AcceptLate *bool `json:"acceptLate"`
}

// SubmitRequest — тело сдачи (онлайн-сдача): текст и до 3 своих загруженных файлов (POST /me/files).
type SubmitRequest struct {
	Text    string  `json:"text"`
	FileIDs []int64 `json:"fileIds"`
}

// ReviewRequest — проверка: оценка (онлайн-сдача) или «Сдал/Не сдал» (отметка преподавателя).
type ReviewRequest struct {
	Grade   *int   `json:"grade"`
	Passed  *bool  `json:"passed"`
	Comment string `json:"comment"`
}

// HomeworkDTO — задание в ответах; My — сдача ученика (кабинеты ученика и родителя), иначе null.
type HomeworkDTO struct {
	ID         int64      `json:"id"`
	GroupID    int64      `json:"groupId"`
	LessonID   *int64     `json:"lessonId"`
	Title      string     `json:"title"`
	Body       string     `json:"body"`
	Mode       string     `json:"mode"`
	Deadline   *time.Time `json:"deadline"`
	AcceptLate bool       `json:"acceptLate"`
	FromCourse bool       `json:"fromCourse"`
	// SourceMaterialID — материал курса, из которого создано задание (задание урока, LRN-TCH-030); nil — своё.
	SourceMaterialID *int64         `json:"sourceMaterialId"`
	CreatedAt        time.Time      `json:"createdAt"`
	My               *SubmissionDTO `json:"my"`
}

// SubmissionDTO — сдача ученика; Status — not_submitted, если строки нет.
type SubmissionDTO struct {
	StudentID   int64      `json:"studentId"`
	StudentName string     `json:"studentName,omitempty"`
	Status      string     `json:"status"`
	Text        string     `json:"text"`
	FileIDs     []int64    `json:"fileIds"`
	SubmittedAt *time.Time `json:"submittedAt"`
	Grade       *int       `json:"grade"`
	GradeScale  *int       `json:"gradeScale"` // шкала оценки (5 или 100, BR-057); null — оценки нет
	Passed      *bool      `json:"passed"`
	Comment     string     `json:"comment"`
	ReviewedAt  *time.Time `json:"reviewedAt"`
	// Files — файлы сдачи по порядку: имя (может быть пустым), тип и размер; ссылку выдаёт отдельный маршрут.
	Files []SubmissionFileDTO `json:"files"`
}

// SubmissionFileDTO — файл сдачи.
type SubmissionFileDTO struct {
	ID          int64  `json:"id"`
	Name        string `json:"name"`
	ContentType string `json:"contentType"`
	SizeBytes   int64  `json:"sizeBytes"`
}

// HomeworkCounts — число заданий ученика по группам фильтра (все, сделать, на проверке, проверено).
type HomeworkCounts struct {
	All    int64 `json:"all" gorm:"column:all_count"`
	Todo   int64 `json:"todo" gorm:"column:todo"`
	Review int64 `json:"review" gorm:"column:review"`
	Done   int64 `json:"done" gorm:"column:done"`
}

// HomeworkListResponse — страница заданий.
type HomeworkListResponse struct {
	Items    []HomeworkDTO `json:"items"`
	Total    int64         `json:"total"`
	Page     int           `json:"page"`
	PageSize int           `json:"pageSize"`
	// Counts — счётчики фильтра; только в списках ученика и ребёнка, у преподавателя — нет.
	Counts *HomeworkCounts `json:"counts,omitempty"`
}

func homeworkToDTO(h Homework) HomeworkDTO {
	return HomeworkDTO{ID: h.ID, GroupID: h.GroupID, LessonID: h.LessonID, Title: h.Title, Body: h.Body, Mode: h.Mode,
		Deadline: h.Deadline, AcceptLate: h.AcceptLate, FromCourse: h.SourceCourseID != nil,
		SourceMaterialID: h.SourceMaterialID, CreatedAt: h.CreatedAt}
}

func submissionToDTO(studentID int64, name string, sub *Submission) SubmissionDTO {
	if sub == nil {
		return SubmissionDTO{StudentID: studentID, StudentName: name, Status: StatusNotSubmitted, FileIDs: []int64{}, Files: []SubmissionFileDTO{}}
	}
	fileIDs := sub.FileIDs
	if fileIDs == nil {
		fileIDs = []int64{}
	}
	files := make([]SubmissionFileDTO, 0, len(sub.Files))
	for _, f := range sub.Files {
		files = append(files, SubmissionFileDTO(f))
	}
	return SubmissionDTO{StudentID: studentID, StudentName: name, Status: sub.Status, Text: sub.Text, FileIDs: fileIDs, Files: files,
		SubmittedAt: sub.SubmittedAt, Grade: sub.Grade, GradeScale: sub.GradeScale, Passed: sub.Passed, Comment: sub.Comment, ReviewedAt: sub.ReviewedAt}
}
