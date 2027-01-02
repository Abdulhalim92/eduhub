package materials

import "time"

// CourseRef — прикреплённый курс группы.
type CourseRef struct {
	ID    int64  `json:"id"`
	Title string `json:"title"`
}

// GroupMaterialsDTO — вкладка «Занятия»: программа курса группы; course = null — курс не прикреплён.
type GroupMaterialsDTO struct {
	Course  *CourseRef  `json:"course"`
	Modules []ModuleDTO `json:"modules"`
}

// ModuleDTO — раздел программы.
type ModuleDTO struct {
	ID      int64       `json:"id"`
	Title   string      `json:"title"`
	Lessons []LessonDTO `json:"lessons"`
}

// LessonDTO — урок программы с материалами.
type LessonDTO struct {
	ID        int64            `json:"id"`
	Title     string           `json:"title"`
	Materials []MaterialRowDTO `json:"materials"`
}

// MaterialRowDTO — материал во вкладке «Занятия».
type MaterialRowDTO struct {
	ID         int64   `json:"id"`
	Type       string  `json:"type"`
	Name       string  `json:"name"`
	Status     string  `json:"status"`
	OpenAt     *string `json:"openAt"`
	VisibleNow bool    `json:"visibleNow"`
	HasContent bool    `json:"hasContent"`
	Opened     int     `json:"opened"`
	Students   int     `json:"students"`
}

// ContentDTO — содержимое материала; fileUrl — временная ссылка на файл или null.
type ContentDTO struct {
	ID       int64   `json:"id"`
	Type     string  `json:"type"`
	Name     string  `json:"name"`
	URL      string  `json:"url"`
	Body     string  `json:"body"`
	FileName string  `json:"fileName"`
	FileURL  *string `json:"fileUrl"`
}

// GroupMaterialDTO — материал группы для преподавателя.
type GroupMaterialDTO struct {
	ContentDTO
	Lesson     string    `json:"lesson"`
	Status     string    `json:"status"`
	OpenAt     *string   `json:"openAt"`
	VisibleNow bool      `json:"visibleNow"`
	Views      []ViewDTO `json:"views"`
}

// ViewDTO — ученик группы и его первое открытие (null — не открывал).
type ViewDTO struct {
	StudentID int64      `json:"studentId"`
	Name      string     `json:"name"`
	OpenedAt  *time.Time `json:"openedAt"`
}

// VisibilityRequest — видимость материала в группе.
type VisibilityRequest struct {
	Status string  `json:"status"`
	OpenAt *string `json:"openAt"`
}

// RemindDTO — сколько напоминаний отправлено.
type RemindDTO struct {
	Sent int `json:"sent"`
}

// StudentMaterialDTO — материал в программе ученика: без содержимого.
type StudentMaterialDTO struct {
	ID         int64  `json:"id"`
	Type       string `json:"type"`
	Name       string `json:"name"`
	Size       string `json:"size"`
	HasContent bool   `json:"hasContent"`
	Opened     bool   `json:"opened"`
}

// StudentLessonDTO — урок программы ученика.
type StudentLessonDTO struct {
	ID        int64                `json:"id"`
	Title     string               `json:"title"`
	Materials []StudentMaterialDTO `json:"materials"`
}

// StudentModuleDTO — раздел программы ученика.
type StudentModuleDTO struct {
	ID      int64              `json:"id"`
	Title   string             `json:"title"`
	Lessons []StudentLessonDTO `json:"lessons"`
}

// StudentProgramDTO — программа курса группы ученика только с видимыми материалами.
type StudentProgramDTO struct {
	Modules []StudentModuleDTO `json:"modules"`
}
