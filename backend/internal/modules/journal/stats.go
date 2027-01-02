package journal

import (
	"context"
	"fmt"

	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Статистика ученика и группы для преподавателя (LRN-TCH-070, BR-062): только по журналу своей группы,
// без телефонов, долгов, платежей, баланса баллов и фото.

// lastLessonsLimit — сколько последних проведённых занятий показывает карточка ученика.
const lastLessonsLimit = 5

// attendancePct — доля посещённых (present, late) среди отметок без excused, целый процент с округлением
// половины вверх; nil — отметок нет (BR-062).
func attendancePct(attended, marked int) *int {
	if marked <= 0 {
		return nil
	}
	v := (attended*200 + marked) / (2 * marked)
	return &v
}

// studentMarks — агрегаты отметок ученика в проведённых занятиях группы.
type studentMarks struct {
	StudentID   int64 `gorm:"column:student_id"`
	Marked      int   `gorm:"column:marked"`
	Attended    int   `gorm:"column:attended"`
	Absences    int   `gorm:"column:absences"`
	AvgGradePct *int  `gorm:"column:avg_grade_pct"`
}

// TeacherGroupDetailDTO — своя группа с составом и посещаемостью группы (в списке групп посещаемость не считается).
type TeacherGroupDetailDTO struct {
	TeacherGroupDTO
	AttendancePct *int `json:"attendancePct"`
}

// StudentLessonDTO — отметка ученика в проведённом занятии для карточки.
type StudentLessonDTO struct {
	LessonID   int64  `json:"lessonId" gorm:"column:lesson_id"`
	Date       string `json:"date" gorm:"column:date"`
	StartTime  string `json:"startTime" gorm:"column:start_time"`
	Status     string `json:"status" gorm:"column:status"`
	LateMin    int    `json:"lateMin" gorm:"column:late_min"`
	Grade      *int   `json:"grade" gorm:"column:grade"`
	GradeScale *int   `json:"gradeScale" gorm:"column:grade_scale"`
	Tags       string `json:"tags" gorm:"column:tags"`
	Comment    string `json:"comment" gorm:"column:comment"`
}

// StudentParentDTO — родитель ученика для «Написать родителю» (BR-049): без телефона.
type StudentParentDTO struct {
	AccountID int64  `json:"accountId" gorm:"column:account_id"`
	Name      string `json:"name" gorm:"column:name"`
	Relation  string `json:"relation" gorm:"column:relation"`
}

// TeacherStudentCardDTO — карточка ученика своей группы.
type TeacherStudentCardDTO struct {
	ID            int64              `json:"id"`
	Name          string             `json:"name"`
	Status        string             `json:"status"`
	GroupID       int64              `json:"groupId"`
	AttendancePct *int               `json:"attendancePct"`
	Absences      int                `json:"absences"`
	AvgGradePct   *int               `json:"avgGradePct"`
	Points        int                `json:"points"`
	LastLessons   []StudentLessonDTO `json:"lastLessons"`
	Parents       []StudentParentDTO `json:"parents"`
}

// PointGrantDTO — начисление баллов в истории бюджета группы.
type PointGrantDTO struct {
	ID          int64  `json:"id" gorm:"column:id"`
	StudentID   int64  `json:"studentId" gorm:"column:student_id"`
	StudentName string `json:"studentName" gorm:"column:student_name"`
	Amount      int    `json:"amount" gorm:"column:amount"`
	Reason      string `json:"reason" gorm:"column:reason"`
	LessonID    *int64 `json:"lessonId" gorm:"column:lesson_id"`
	At          string `json:"at" gorm:"column:at"`
}

// PointGrantsPage — страница истории бюджета.
type PointGrantsPage struct {
	Items    []PointGrantDTO `json:"items"`
	Total    int             `json:"total"`
	Page     int             `json:"page"`
	PageSize int             `json:"pageSize"`
}

// TeacherGroup возвращает свою группу с составом и статистикой по журналу группы (BR-062).
func (s *Service) TeacherGroup(ctx context.Context, centerID, staffID, groupID int64) (TeacherGroupDetailDTO, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return TeacherGroupDetailDTO{}, err
	}
	var row teacherGroupRow
	if err := s.db.WithContext(ctx).Table("groups g").Select(teacherGroupSelect).Where("g.id = ?", groupID).Scan(&row).Error; err != nil {
		return TeacherGroupDetailDTO{}, fmt.Errorf("journal: teacher group: %w", err)
	}
	roster, err := s.repo.GroupRoster(ctx, groupID)
	if err != nil {
		return TeacherGroupDetailDTO{}, err
	}
	marks, err := s.repo.GroupMarks(ctx, centerID, groupID, 0)
	if err != nil {
		return TeacherGroupDetailDTO{}, err
	}
	points, err := s.repo.GroupPointsByStudent(ctx, centerID, groupID)
	if err != nil {
		return TeacherGroupDetailDTO{}, err
	}
	byStudent := make(map[int64]studentMarks, len(marks))
	var attended, marked int
	for _, m := range marks {
		byStudent[m.StudentID] = m
		attended += m.Attended
		marked += m.Marked
	}
	out := TeacherGroupDetailDTO{TeacherGroupDTO: row.dto(), AttendancePct: attendancePct(attended, marked)}
	out.Students = make([]TeacherStudentDTO, 0, len(roster))
	for _, r := range roster {
		m := byStudent[r.ID]
		out.Students = append(out.Students, TeacherStudentDTO{
			ID: r.ID, Name: r.Name, Status: r.Status,
			AttendancePct: attendancePct(m.Attended, m.Marked), AvgGradePct: m.AvgGradePct, Points: points[r.ID],
		})
	}
	return out, nil
}

// TeacherStudentCard — карточка ученика своей группы; ученик не из этой группы — 404 (BR-062).
func (s *Service) TeacherStudentCard(ctx context.Context, centerID, staffID, groupID, studentID int64) (TeacherStudentCardDTO, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return TeacherStudentCardDTO{}, err
	}
	st, found, err := s.repo.GroupStudent(ctx, centerID, groupID, studentID)
	if err != nil {
		return TeacherStudentCardDTO{}, err
	}
	if !found {
		return TeacherStudentCardDTO{}, apierr.NotFound("Ученик не найден в группе")
	}
	marks, err := s.repo.GroupMarks(ctx, centerID, groupID, studentID)
	if err != nil {
		return TeacherStudentCardDTO{}, err
	}
	points, err := s.repo.GroupPointsByStudent(ctx, centerID, groupID)
	if err != nil {
		return TeacherStudentCardDTO{}, err
	}
	lessons, err := s.repo.StudentLastLessons(ctx, centerID, groupID, studentID, lastLessonsLimit)
	if err != nil {
		return TeacherStudentCardDTO{}, err
	}
	parents, err := s.repo.StudentParents(ctx, centerID, studentID)
	if err != nil {
		return TeacherStudentCardDTO{}, err
	}
	var m studentMarks
	if len(marks) > 0 {
		m = marks[0]
	}
	return TeacherStudentCardDTO{
		ID: st.ID, Name: st.Name, Status: st.Status, GroupID: groupID,
		AttendancePct: attendancePct(m.Attended, m.Marked), Absences: m.Absences, AvgGradePct: m.AvgGradePct,
		Points: points[studentID], LastLessons: lessons, Parents: parents,
	}, nil
}

// TeacherPointGrants — история бюджета баллов своей группы, новые первыми (LRN-TCH-070).
func (s *Service) TeacherPointGrants(ctx context.Context, centerID, staffID, groupID int64, page httpx.Page) (PointGrantsPage, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return PointGrantsPage{}, err
	}
	items, total, err := s.repo.GroupPointGrants(ctx, centerID, groupID, page)
	if err != nil {
		return PointGrantsPage{}, err
	}
	return PointGrantsPage{Items: items, Total: total, Page: page.Page, PageSize: page.PageSize}, nil
}
