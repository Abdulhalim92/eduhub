package journal

import (
	"context"
	"errors"
	"fmt"
	"github.com/line/eduhub-backend/internal/modules/branches"
	"sort"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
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
	MovedFrom   *string    `json:"movedFrom"`
	// Branch и Room — названия филиала и аудитории группы ("" — не заданы, CTR-SCH-020).
	Branch string `json:"branch"`
	Room   string `json:"room"`
	// Substitute — преподаватель ведёт занятие не своей группы; MainTeacher — имя основного преподавателя
	// группы при замене (иначе ""). Причина замены не отдаётся.
	Substitute  bool   `json:"substitute"`
	MainTeacher string `json:"mainTeacher"`
}

// TeacherStudentDTO — ученик в составе группы преподавателя (без телефонов родителей и долгов, LRN-TCH-040)
// с показателями по журналу группы (BR-062): nil — нет отметок или нет оценок.
type TeacherStudentDTO struct {
	ID            int64  `json:"id"`
	Name          string `json:"name"`
	Status        string `json:"status"`
	AttendancePct *int   `json:"attendancePct"`
	AvgGradePct   *int   `json:"avgGradePct"`
	Points        int    `json:"points"`
}

// TeacherGroupDTO — группа преподавателя.
type TeacherGroupDTO struct {
	ID          int64               `json:"id"`
	Name        string              `json:"name"`
	Course      string              `json:"course"`
	CourseID    *int64              `json:"courseId"`    // прикреплённый курс группы (BR-042)
	CourseTitle string              `json:"courseTitle"` // название прикреплённого курса или ""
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
	CourseID    *int64 `gorm:"column:course_id"`
	CourseTitle string `gorm:"column:course_title"`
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
	return TeacherGroupDTO{ID: r.ID, Name: r.Name, Course: r.Course, CourseID: r.CourseID, CourseTitle: r.CourseTitle, Branch: r.Branch, Status: r.Status, Days: days,
		StartTime: r.StartTime, DurationMin: r.DurationMin, Members: r.Members}
}

var teacherGroupSelect = "g.id, g.name, g.course, g.course_id, COALESCE((SELECT c.title FROM courses c WHERE c.id = g.course_id), '') AS course_title, " + branches.NameSQL("g") + " AS branch, g.status, g.days, g.start_time, g.duration_min, " +
	"(SELECT count(*) FROM students s WHERE s.group_id = g.id) AS members"

// AuthorizeTeacherGroup проверяет, что группа принадлежит преподавателю (groups.teacher_id) в его центре.
// Чужая, чужого центра и несуществующая группа неразличимы: NOT_FOUND.
func (s *Service) AuthorizeTeacherGroup(ctx context.Context, tx *gorm.DB, centerID, staffID, groupID int64) (*GroupRow, error) {
	var g GroupRow
	res := tx.WithContext(ctx).Table("groups").
		Select(groupRowCols).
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
	// Группы преподавателя и группы, где он замещает в диапазоне (CTR-SCH-010).
	var groups []GroupRow
	err = s.db.WithContext(ctx).Table("groups").Select(groupRowCols).
		Where(`center_id = ? AND status = 'active' AND (teacher_id = ? OR id IN (SELECT group_id FROM schedule_exceptions
			WHERE kind = 'substitute' AND substitute_teacher_id = ? AND date <= ? AND date_to >= ?))`, centerID, staffID, staffID, to, from).
		Scan(&groups).Error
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
		Where("lessons.center_id = ? AND lessons.date >= ? AND lessons.date <= ? AND COALESCE(lessons.teacher_id, g.teacher_id) = ?",
			centerID, from, to, staffID).Order("lessons.date, lessons.start_time, lessons.id").Scan(&stored).Error
	if err != nil {
		return nil, fmt.Errorf("journal: teacher schedule lessons: %w", err)
	}
	// Сохранённые занятия групп на дату заменяют слот, даже если их ведёт другой преподаватель (замена на занятие).
	groupIDs := make([]int64, 0, len(groups))
	for _, g := range groups {
		groupIDs = append(groupIDs, g.ID)
	}
	have, err := s.repo.StoredLessonKeys(ctx, s.db, centerID, groupIDs, from, to)
	if err != nil {
		return nil, err
	}
	items := make([]TeacherScheduleItem, 0, len(stored))
	for _, l := range stored {
		id := l.ID
		date := l.Date.Format(dateLayout)
		have[lessonKey(l.GroupID, date)] = true
		items = append(items, TeacherScheduleItem{GroupID: l.GroupID, GroupName: l.GroupName, Date: date, Weekday: weekdayIndex(int(l.Date.Weekday())),
			StartTime: l.StartTime, DurationMin: l.DurationMin, Status: l.Status, LessonID: &id, AdHoc: l.AdHoc, StartedAt: l.StartedAt})
	}
	exRows, err := s.repo.ScheduleExceptions(ctx, s.db, centerID, from, to)
	if err != nil {
		return nil, err
	}
	for _, g := range groups {
		for _, p := range exceptionsFor(exRows, g).slots(g, from, to) {
			date := p.Date.Format(dateLayout)
			if p.TeacherID == nil || *p.TeacherID != staffID || have[lessonKey(g.ID, date)] {
				continue
			}
			it := TeacherScheduleItem{GroupID: g.ID, GroupName: g.Name, Date: date, Weekday: weekdayIndex(int(p.Date.Weekday())),
				StartTime: p.StartTime, DurationMin: p.DurationMin, Status: LessonPlanned}
			if p.MovedFrom != nil {
				mf := p.MovedFrom.Format(dateLayout)
				it.MovedFrom = &mf
			}
			items = append(items, it)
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
	ids := make([]int64, 0, len(items))
	seen := map[int64]bool{}
	for _, it := range items {
		if !seen[it.GroupID] {
			seen[it.GroupID] = true
			ids = append(ids, it.GroupID)
		}
	}
	info, err := s.repo.ScheduleGroupInfo(ctx, s.db, centerID, ids)
	if err != nil {
		return nil, err
	}
	withGroupInfo(items, info, staffID)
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

// StartSlot — «Начать урок» по слоту расписания своей группы на сегодня (LRN-TCH-010). Если центр
// не создал занятие на эту дату, оно создаётся по расписанию группы и сразу начинается; если создал —
// начинается существующее. Повтор и параллельные нажатия дают одно занятие (блокировка группы и
// UNIQUE(group_id, date)); время начала не меняется. Дата — только сегодняшняя по Asia/Dushanbe и
// только день расписания группы в её периоде.
func (s *Service) StartSlot(ctx context.Context, centerID, staffID, groupID int64, dateStr string) (LessonDTO, error) {
	date, derr := time.Parse(dateLayout, dateStr)
	if derr != nil {
		return LessonDTO{}, apierr.Field("Укажите дату занятия", "date", "Формат ГГГГ-ММ-ДД")
	}
	date = dayOf(date)
	now := s.now()
	if !date.Equal(dayOf(now.In(clock.Dushanbe()))) {
		return LessonDTO{}, apierr.Field("Начать можно только сегодняшнее занятие", "date", "Только сегодня")
	}
	var out LessonDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "начинать занятия"); err != nil {
			return err
		}
		if err := tx.WithContext(ctx).Exec("SELECT 1 FROM groups WHERE id = ? AND center_id = ? FOR UPDATE", groupID, centerID).Error; err != nil {
			return fmt.Errorf("journal: lock group: %w", err)
		}
		var g GroupRow
		res := tx.WithContext(ctx).Table("groups").Select(groupRowCols).Where("id = ? AND center_id = ?", groupID, centerID).Scan(&g)
		if res.Error != nil {
			return fmt.Errorf("journal: group: %w", res.Error)
		}
		if res.RowsAffected == 0 {
			return apierr.NotFound("Группа не найдена")
		}
		l, err := s.repo.LessonByGroupDate(ctx, tx, groupID, date)
		if err != nil {
			return err
		}
		slot, st, err := s.SlotFor(ctx, tx, g, date)
		if err != nil {
			return err
		}
		own := g.TeacherID != nil && *g.TeacherID == staffID
		mine := func(t *int64) bool { return t != nil && *t == staffID }
		// Доступ: группа преподавателя или замена на эту дату (CTR-SCH-020); чужая группа неотличима от несуществующей.
		substitute := slot != nil && mine(slot.TeacherID)
		assigned := l != nil && mine(l.TeacherID)
		if !own && !substitute && !assigned {
			return apierr.NotFound("Группа не найдена")
		}
		if l == nil {
			switch {
			case st.Holiday:
				return apierr.Conflict("В этот день каникулы или праздник: занятий нет")
			case st.MovedTo != nil:
				return apierr.Field("Занятие перенесено на "+st.MovedTo.Format("02.01.2006"), "date", "Занятие перенесено")
			case slot == nil || g.Status != "active":
				return apierr.Field("Эта дата не по расписанию группы", "date", "Вне расписания")
			case !mine(slot.TeacherID):
				return apierr.Conflict("На эту дату назначена замена: занятие ведёт другой преподаватель")
			}
			l = &Lesson{CenterID: centerID, GroupID: groupID, TeacherID: slot.TeacherID, Date: date, StartTime: slot.StartTime,
				DurationMin: g.DurationMin, Status: LessonPlanned}
			if err := s.repo.CreateLesson(ctx, tx, l); err != nil {
				return err
			}
		} else if l.TeacherID != nil && !mine(l.TeacherID) {
			return apierr.Conflict("Занятие ведёт другой преподаватель")
		}
		if l.Status == LessonConducted {
			return apierr.Conflict("Занятие уже проведено")
		}
		if l.StartedAt == nil {
			started := now
			l.StartedAt = &started
			if err := s.repo.SaveLesson(ctx, tx, l); err != nil {
				return err
			}
		}
		out = lessonToDTO(*l, now)
		return nil
	})
	return out, err
}

// FinishLesson завершает начатое занятие (статус «Проведён», зарплата — через хук). Без «Начать урок» — 409.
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
