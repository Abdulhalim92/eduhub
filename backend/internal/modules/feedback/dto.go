package feedback

import "time"

// RateRequest — тело оценки.
type RateRequest struct {
	ObjectKind string `json:"objectKind"`
	ObjectID   int64  `json:"objectId"`
	Stars      int    `json:"stars"`
	Comment    string `json:"comment"`
}

// RatingDTO — оценка автора.
type RatingDTO struct {
	ID         int64     `json:"id"`
	StudentID  int64     `json:"studentId"`
	ObjectKind string    `json:"objectKind"`
	ObjectID   int64     `json:"objectId"`
	Stars      int       `json:"stars"`
	Comment    string    `json:"comment"`
	CreatedAt  time.Time `json:"createdAt"`
}

// RatingsQuery — фильтры оценок центра.
type RatingsQuery struct {
	ObjectKind string
	LowOnly    bool
}

// CenterRatingDTO — оценка в кабинете центра (с автором).
type CenterRatingDTO struct {
	ID          int64     `json:"id"`
	ObjectKind  string    `json:"objectKind"`
	ObjectID    int64     `json:"objectId"`
	ObjectTitle string    `json:"objectTitle"`
	Stars       int       `json:"stars"`
	Comment     string    `json:"comment"`
	AuthorRole  string    `json:"authorRole"`
	StudentID   int64     `json:"studentId"`
	StudentName string    `json:"studentName"`
	Low         bool      `json:"low"`
	CreatedAt   time.Time `json:"createdAt"`
}

// CenterRatingsListResponse — страница оценок центра со средним по отфильтрованному набору.
type CenterRatingsListResponse struct {
	Items    []CenterRatingDTO `json:"items"`
	Total    int64             `json:"total"`
	Avg      *float64          `json:"avg"`
	Page     int               `json:"page"`
	PageSize int               `json:"pageSize"`
}

// RatingAvgDTO — среднее и число оценок; Avg — null, если оценок нет.
type RatingAvgDTO struct {
	Avg   *float64 `json:"avg"`
	Count int64    `json:"count"`
}

// CourseRatingDTO — средняя по курсу.
type CourseRatingDTO struct {
	CourseID int64    `json:"courseId"`
	Title    string   `json:"title"`
	Avg      *float64 `json:"avg"`
	Count    int64    `json:"count"`
}

// TeacherSummaryDTO — средние по занятиям и курсам преподавателя, без имён авторов (LRN-PRN-040).
type TeacherSummaryDTO struct {
	Lessons RatingAvgDTO      `json:"lessons"`
	Courses []CourseRatingDTO `json:"courses"`
}

// ratingToDTO — поля строки и DTO совпадают (теги при приведении не учитываются).
func ratingToDTO(r ratingRow) RatingDTO { return RatingDTO(r) }

func centerRatingToDTO(r centerRatingRow) CenterRatingDTO {
	return CenterRatingDTO{ID: r.ID, ObjectKind: r.ObjectKind, ObjectID: r.ObjectID, ObjectTitle: r.ObjectTitle, Stars: r.Stars,
		Comment: r.Comment, AuthorRole: r.AuthorRole, StudentID: r.StudentID, StudentName: r.StudentName, Low: r.Stars <= lowThreshold,
		CreatedAt: r.CreatedAt}
}

func avgToDTO(r avgRow) RatingAvgDTO { return RatingAvgDTO(r) }

func courseRatingToDTO(r courseAvgRow) CourseRatingDTO { return CourseRatingDTO(r) }
