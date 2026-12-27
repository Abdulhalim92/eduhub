package journal

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// TeacherScheduleItem — занятие в расписании преподавателя (LRN-TCH-010).
type TeacherScheduleItem struct {
	GroupID     int64      `json:"groupId"`
	GroupName   string     `json:"groupName"`
	Date        string     `json:"date"`
	Weekday     int        `json:"weekday"`
	StartTime   string     `json:"startTime"`
	DurationMin int        `json:"durationMin"`
	Status      string     `json:"status"`
	LessonID    *int64     `json:"lessonId"`
	AdHoc       bool       `json:"adHoc"`
	StartedAt   *time.Time `json:"startedAt"`
}

// TeacherStudentDTO — ученик в составе группы преподавателя (без телефонов родителей и долгов, LRN-TCH-040).
type TeacherStudentDTO struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Status string `json:"status"`
}

// TeacherGroupDTO — группа преподавателя.
type TeacherGroupDTO struct {
	ID          int64               `json:"id"`
	Name        string              `json:"name"`
	Course      string              `json:"course"`
	Branch      string              `json:"branch"`
	Status      string              `json:"status"`
	Days        []int               `json:"days"`
	StartTime   string              `json:"startTime"`
	DurationMin int                 `json:"durationMin"`
	Members     int                 `json:"members"`
	Students    []TeacherStudentDTO `json:"students,omitempty"`
}

type teacherGroupRow struct {
	ID          int64  `gorm:"column:id"`
	Name        string `gorm:"column:name"`
	Course      string `gorm:"column:course"`
	Branch      string `gorm:"column:branch"`
	Status      string `gorm:"column:status"`
	Days        string `gorm:"column:days"`
	StartTime   string `gorm:"column:start_time"`
	DurationMin int    `gorm:"column:duration_min"`
	Members     int    `gorm:"column:members"`
}

func (r teacherGroupRow) dto() TeacherGroupDTO {
	days := parseDays(r.Days)
	if days == nil {
		days = []int{}
	}
	return TeacherGroupDTO{ID: r.ID, Name: r.Name, Course: r.Course, Branch: r.Branch, Status: r.Status, Days: days,
		StartTime: r.StartTime, DurationMin: r.DurationMin, Members: r.Members}
}

const teacherGroupSelect = "g.id, g.name, g.course, g.branch, g.status, g.days, g.start_time, g.duration_min, " +
	"(SELECT count(*) FROM students s WHERE s.group_id = g.id) AS members"

// AuthorizeTeacherGroup проверяет, что группа принадлежит преподавателю (groups.teacher_id) в его центре.
// Чужая, чужого центра и несуществующая группа неразличимы: NOT_FOUND.
func (s *Service) AuthorizeTeacherGroup(ctx context.Context, tx *gorm.DB, centerID, staffID, groupID int64) (*GroupRow, error) {
	var g GroupRow
	res := tx.WithContext(ctx).Table("groups").
		Select("id, center_id, name, status, teacher_id, days, start_time, duration_min, starts_at, ends_at").
		Where("id = ? AND center_id = ? AND teacher_id = ?", groupID, centerID, staffID).Scan(&g)
	if res.Error != nil {
		return nil, fmt.Errorf("journal: authorize teacher group: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return nil, apierr.NotFound("Группа не найдена")
	}
	return &g, nil
}

// AuthorizeTeacherLesson возвращает занятие, если группа принадлежит преподавателю или он назначен
// преподавателем занятия (замена). lock — SELECT … FOR UPDATE (проверка и действие в одной транзакции).
func (s *Service) AuthorizeTeacherLesson(ctx context.Context, tx *gorm.DB, centerID, staffID, lessonID int64, lock bool) (*Lesson, error) {
	q := tx.WithContext(ctx).Model(&Lesson{}).Select("lessons.*").
		Joins("JOIN groups g ON g.id = lessons.group_id AND g.center_id = lessons.center_id").
		Where("lessons.id = ? AND lessons.center_id = ? AND (g.teacher_id = ? OR lessons.teacher_id = ?)", lessonID, centerID, staffID, staffID)
	if lock {
		q = q.Clauses(clause.Locking{Strength: "UPDATE", Table: clause.Table{Name: "lessons"}})
	}
	var l Lesson
	if err := q.Take(&l).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, apierr.NotFound("Занятие не найдено")
		}
		return nil, fmt.Errorf("journal: authorize teacher lesson: %w", err)
	}
	return &l, nil
}

// TeacherGroups возвращает группы преподавателя.
func (s *Service) TeacherGroups(ctx context.Context, centerID, staffID int64) ([]TeacherGroupDTO, error) {
	var rows []teacherGroupRow
	err := s.db.WithContext(ctx).Table("groups g").Select(teacherGroupSelect).
		Where("g.center_id = ? AND g.teacher_id = ?", centerID, staffID).Order("g.name, g.id").Scan(&rows).Error
	if err != nil {
		return nil, fmt.Errorf("journal: teacher groups: %w", err)
	}
	out := make([]TeacherGroupDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, r.dto())
	}
	return out, nil
}

// TeacherGroup возвращает свою группу с составом (id, имя, статус ученика).
func (s *Service) TeacherGroup(ctx context.Context, centerID, staffID, groupID int64) (TeacherGroupDTO, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return TeacherGroupDTO{}, err
	}
	var row teacherGroupRow
	if err := s.db.WithContext(ctx).Table("groups g").Select(teacherGroupSelect).Where("g.id = ?", groupID).Scan(&row).Error; err != nil {
		return TeacherGroupDTO{}, fmt.Errorf("journal: teacher group: %w", err)
	}
	roster, err := s.repo.GroupRoster(ctx, groupID)
	if err != nil {
		return TeacherGroupDTO{}, err
	}
	dto := row.dto()
	dto.Students = make([]TeacherStudentDTO, 0, len(roster))
	for _, r := range roster {
		dto.Students = append(dto.Students, TeacherStudentDTO(r))
	}
	return dto, nil
}

// TeacherGroupLessons — слоты занятий своей группы в диапазоне.
func (s *Service) TeacherGroupLessons(ctx context.Context, centerID, staffID, groupID int64, from, to string) (LessonsRangeResponse, error) {
	if _, err := s.AuthorizeTeacherGroup(ctx, s.db, centerID, staffID, groupID); err != nil {
		return LessonsRangeResponse{}, err
	}
	return s.LessonsRange(ctx, centerID, groupID, from, to)
}

// TeacherLesson — занятие с ростером и отметками (только своё).
func (s *Service) TeacherLesson(ctx context.Context, centerID, staffID, lessonID int64) (LessonDetail, error) {
	if _, err := s.AuthorizeTeacherLesson(ctx, s.db, centerID, staffID, lessonID, false); err != nil {
		return LessonDetail{}, err
	}
	return s.GetLesson(ctx, centerID, lessonID)
}

// TeacherSchedule — слоты расписания своих активных групп и сохранённые занятия, где преподаватель назначен
// (включая замены), в диапазоне дат.
func (s *Service) TeacherSchedule(ctx context.Context, centerID, staffID int64, fromStr, toStr string) ([]TeacherScheduleItem, error) {
	from, to, err := parseRange(fromStr, toStr)
	if err != nil {
		return nil, err
	}
	var groups []GroupRow
	err = s.db.WithContext(ctx).Table("groups").
		Select("id, center_id, name, status, teacher_id, days, start_time, duration_min, starts_at, ends_at").
		Where("center_id = ? AND teacher_id = ? AND status = 'active'", centerID, staffID).Scan(&groups).Error
	if err != nil {
		return nil, fmt.Errorf("journal: teacher schedule groups: %w", err)
	}
	type storedRow struct {
		Lesson
		GroupName string `gorm:"column:group_name"`
	}
	var stored []storedRow
	err = s.db.WithContext(ctx).Table("lessons").
		Select("lessons.*, g.name AS group_name").
		Joins("JOIN groups g ON g.id = lessons.group_id AND g.center_id = lessons.center_id").
		Where("lessons.center_id = ? AND lessons.date >= ? AND lessons.date <= ? AND (g.teacher_id = ? OR lessons.teacher_id = ?)",
			centerID, from, to, staffID, staffID).Order("lessons.date, lessons.start_time, lessons.id").Scan(&stored).Error
	if err != nil {
		return nil, fmt.Errorf("journal: teacher schedule lessons: %w", err)
	}
	items := make([]TeacherScheduleItem, 0, len(stored))
	have := map[string]bool{}
	for _, l := range stored {
		id := l.ID
		date := l.Date.Format(dateLayout)
		have[fmt.Sprintf("%d|%s", l.GroupID, date)] = true
		items = append(items, TeacherScheduleItem{GroupID: l.GroupID, GroupName: l.GroupName, Date: date, Weekday: weekdayIndex(int(l.Date.Weekday())),
			StartTime: l.StartTime, DurationMin: l.DurationMin, Status: l.Status, LessonID: &id, AdHoc: l.AdHoc, StartedAt: l.StartedAt})
	}
	for _, g := range groups {
		days := parseDays(g.Days)
		for d := from; !d.After(to); d = d.AddDate(0, 0, 1) {
			if g.StartsAt != nil && d.Before(dayOf(*g.StartsAt)) {
				continue
			}
			if g.EndsAt != nil && d.After(dayOf(*g.EndsAt)) {
				continue
			}
			if !containsInt(days, weekdayIndex(int(d.Weekday()))) {
				continue
			}
			date := d.Format(dateLayout)
			if have[fmt.Sprintf("%d|%s", g.ID, date)] {
				continue
			}
			items = append(items, TeacherScheduleItem{GroupID: g.ID, GroupName: g.Name, Date: date, Weekday: weekdayIndex(int(d.Weekday())),
				StartTime: g.StartTime, DurationMin: g.DurationMin, Status: LessonPlanned})
		}
	}
	sort.SliceStable(items, func(i, j int) bool {
		if items[i].Date != items[j].Date {
			return items[i].Date < items[j].Date
		}
		if items[i].StartTime != items[j].StartTime {
			return items[i].StartTime < items[j].StartTime
		}
		return items[i].GroupID < items[j].GroupID
	})
	return items, nil
}

// StartLesson фиксирует начало занятия (LRN-TCH-010). Повторный вызов время не меняет.
func (s *Service) StartLesson(ctx context.Context, centerID, staffID, lessonID int64) (LessonDTO, error) {
	var out LessonDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "начинать занятия"); err != nil {
			return err
		}
		l, err := s.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, lessonID, true)
		if err != nil {
			return err
		}
		if l.Status == LessonConducted {
			return apierr.Conflict("Занятие уже проведено")
		}
		if l.StartedAt == nil {
			now := s.now()
			l.StartedAt = &now
			if err := s.repo.SaveLesson(ctx, tx, l); err != nil {
				return err
			}
		}
		out = lessonToDTO(*l, s.now())
		return nil
	})
	return out, err
}

// FinishLesson завершает начатое занятие (статус «Проведён», зарплата — через хук). Без «Начать урок» — 409 (Q-042).
func (s *Service) FinishLesson(ctx context.Context, actor audit.Actor, centerID, staffID, lessonID int64) (LessonDTO, error) {
	var out LessonDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		l, err := s.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, lessonID, true)
		if err != nil {
			return err
		}
		if l.Status == LessonConducted {
			out = lessonToDTO(*l, s.now())
			return nil
		}
		if err := writable(center, "проводить занятия"); err != nil {
			return err
		}
		if l.StartedAt == nil {
			return apierr.Conflict("Сначала начните урок")
		}
		out, err = s.conductLocked(ctx, tx, actor, center, l)
		return err
	})
	return out, err
}

// TeacherSetAttendance — отметки на своём занятии (LRN-TCH-020).
func (s *Service) TeacherSetAttendance(ctx context.Context, centerID, staffID, lessonID int64, entries []AttendanceEntry) (LessonDetail, error) {
	return s.setAttendance(ctx, centerID, lessonID, &staffID, entries)
}
