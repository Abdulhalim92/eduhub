package schedule

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Service — аудитории и исключения расписания.
type Service struct {
	repo    *Repository
	journal SlotPlanner
	audit   *audit.Recorder
}

// SlotPlanner — слоты занятий групп с учётом исключений расписания (реализует модуль journal). Узкий интерфейс
// у потребителя: schedule проверяет конфликты по слотам, но не строит их сам.
type SlotPlanner interface {
	SlotsOn(ctx context.Context, tx *gorm.DB, centerID int64, date time.Time, excludeGroup int64) ([]journal.PlannedSlot, error)
	SlotFor(ctx context.Context, tx *gorm.DB, g journal.GroupRow, date time.Time) (*journal.PlannedSlot, journal.SlotState, error)
	GroupSlots(ctx context.Context, tx *gorm.DB, g journal.GroupRow, from, to time.Time) ([]journal.PlannedSlot, error)
}

// NewService создаёт сервис; jr строит слоты групп с учётом исключений для проверки конфликтов.
func NewService(repo *Repository, jr SlotPlanner, rec *audit.Recorder) *Service {
	return &Service{repo: repo, journal: jr, audit: rec}
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// allowBranch — филиал центра и доступен роли (администратор — только свой, BR-038).
func (s *Service) allowBranch(ctx context.Context, tx *gorm.DB, centerID, branchID int64) error {
	ok, err := s.repo.BranchInCenter(ctx, tx, centerID, branchID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.Field("Филиал не найден", "branchId", "Выберите филиал центра")
	}
	if sc, ok := access.From(ctx); ok && !sc.AllowsBranch(&branchID) {
		return apierr.Field("Нет доступа к этому филиалу", "branchId", "Выберите свой филиал")
	}
	return nil
}

func roomFields(name string, capacity int, fields map[string]string) {
	if n := len([]rune(name)); n < 1 || n > 60 {
		fields["name"] = "Название — от 1 до 60 символов"
	}
	if capacity < 1 || capacity > 500 {
		fields["capacity"] = "Вместимость — от 1 до 500"
	}
}

// uniqueViolation — нарушение уникального ограничения или индекса constraint (код PostgreSQL 23505).
func uniqueViolation(err error, constraint string) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == constraint
}

// Rooms — аудитории центра (администратор видит свой филиал).
func (s *Service) Rooms(ctx context.Context, centerID int64) ([]RoomDTO, error) {
	rows, err := s.repo.Rooms(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return nil, err
	}
	out := make([]RoomDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, roomToDTO(r))
	}
	return out, nil
}

func (s *Service) room(ctx context.Context, tx *gorm.DB, centerID, id int64) (RoomDTO, error) {
	r, found, err := s.repo.Room(ctx, tx, centerID, id)
	if err != nil {
		return RoomDTO{}, err
	}
	if !found {
		return RoomDTO{}, apierr.NotFound("Аудитория не найдена")
	}
	if sc, ok := access.From(ctx); ok && !sc.AllowsBranch(&r.BranchID) {
		return RoomDTO{}, apierr.NotFound("Аудитория не найдена")
	}
	return roomToDTO(r), nil
}

// CreateRoom добавляет аудиторию филиала; название уникально в филиале без учёта регистра.
func (s *Service) CreateRoom(ctx context.Context, actor audit.Actor, centerID int64, req RoomRequest) (RoomDTO, error) {
	name := strings.TrimSpace(req.Name)
	fields := map[string]string{}
	roomFields(name, req.Capacity, fields)
	if len(fields) > 0 {
		return RoomDTO{}, apierr.Validation("Проверьте данные аудитории", fields)
	}
	var out RoomDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.allowBranch(ctx, tx, centerID, req.BranchID); err != nil {
			return err
		}
		id, err := s.repo.InsertRoom(ctx, tx, centerID, req.BranchID, name, req.Capacity)
		if uniqueViolation(err, "uq_rooms_branch_name") {
			return apierr.Field("Аудитория с таким названием уже есть в филиале", "name", "Название занято")
		}
		if err != nil {
			return err
		}
		if out, err = s.room(ctx, tx, centerID, id); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "room.created", EntityType: "room", EntityID: itoa(id),
			EntityName: name, After: map[string]any{"branch": req.BranchID, "capacity": req.Capacity}, Reason: "Новая аудитория"})
	})
	return out, err
}

// UpdateRoom меняет название, вместимость или статус аудитории. Архивная аудитория не назначается новым группам
// и при изменении групп; уже назначенные группы её сохраняют до смены.
func (s *Service) UpdateRoom(ctx context.Context, actor audit.Actor, centerID, roomID int64, p UpdateRoomRequest) (RoomDTO, error) {
	var out RoomDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.repo.LockRoom(ctx, tx, roomID); err != nil {
			return err
		}
		before, err := s.room(ctx, tx, centerID, roomID)
		if err != nil {
			return err
		}
		next := before
		if p.Name != nil {
			next.Name = strings.TrimSpace(*p.Name)
		}
		if p.Capacity != nil {
			next.Capacity = *p.Capacity
		}
		fields := map[string]string{}
		roomFields(next.Name, next.Capacity, fields)
		if p.Status != nil {
			if *p.Status != "active" && *p.Status != "archived" {
				fields["status"] = "Статус: active или archived"
			}
			next.Status = *p.Status
		}
		if len(fields) > 0 {
			return apierr.Validation("Проверьте данные аудитории", fields)
		}
		err = s.repo.UpdateRoom(ctx, tx, roomID, next.Name, next.Capacity, next.Status)
		if uniqueViolation(err, "uq_rooms_branch_name") {
			return apierr.Field("Аудитория с таким названием уже есть в филиале", "name", "Название занято")
		}
		if err != nil {
			return err
		}
		if out, err = s.room(ctx, tx, centerID, roomID); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "room.updated", EntityType: "room", EntityID: itoa(roomID),
			EntityName: out.Name, Before: map[string]any{"name": before.Name, "capacity": before.Capacity, "status": before.Status},
			After: map[string]any{"name": out.Name, "capacity": out.Capacity, "status": out.Status}, Reason: "Изменение аудитории"})
	})
	return out, err
}

// ── Исключения расписания ──

// visible — исключение в области роли: администратор видит праздники всего центра и своего филиала и исключения
// групп своего филиала.
func visible(ctx context.Context, r exceptionRow) bool {
	sc, ok := access.From(ctx)
	if !ok || !sc.Restricted() {
		return true
	}
	if r.GroupID != nil {
		return sc.AllowsBranch(r.GroupBranchID)
	}
	return r.BranchID == nil || sc.AllowsBranch(r.BranchID)
}

func parseDate(v, field string, fields map[string]string) time.Time {
	d, err := time.Parse(dateLayout, v)
	if err != nil {
		fields[field] = "Укажите дату в формате ГГГГ-ММ-ДД"
	}
	return d
}

// Exceptions — исключения центра, пересекающие период (from, to обязательны).
func (s *Service) Exceptions(ctx context.Context, centerID int64, fromStr, toStr string) ([]ExceptionDTO, error) {
	fields := map[string]string{}
	from := parseDate(fromStr, "from", fields)
	to := parseDate(toStr, "to", fields)
	if len(fields) == 0 && (to.Before(from) || to.Sub(from) > maxPeriod*24*time.Hour) {
		fields["to"] = "Период — до года, конец не раньше начала"
	}
	if len(fields) > 0 {
		return nil, apierr.Validation("Проверьте период", fields)
	}
	rows, err := s.repo.Exceptions(ctx, centerID, from, to)
	if err != nil {
		return nil, err
	}
	out := []ExceptionDTO{}
	for _, r := range rows {
		if visible(ctx, r) {
			out = append(out, exceptionToDTO(r))
		}
	}
	return out, nil
}

// lockGroup блокирует группу центра (переносы и замены группы сериализуются) и проверяет область роли.
func (s *Service) lockGroup(ctx context.Context, tx *gorm.DB, centerID, groupID int64) (journal.GroupRow, error) {
	g, found, err := s.repo.LockGroup(ctx, tx, centerID, groupID)
	if err != nil {
		return g, err
	}
	if !found {
		return g, apierr.Field("Группа не найдена", "groupId", "Выберите группу центра")
	}
	if sc, ok := access.From(ctx); ok && !sc.AllowsBranch(g.BranchID) {
		return g, apierr.Field("Группа не найдена", "groupId", "Выберите группу своего филиала")
	}
	if g.Status != "active" {
		return g, apierr.Field("Группа в архиве", "groupId", "Выберите активную группу")
	}
	return g, nil
}

func toMinutes(hhmm string) int {
	h, _ := strconv.Atoi(hhmm[:2])
	m, _ := strconv.Atoi(hhmm[3:])
	return h*60 + m
}

func endTime(start string, dur int) string {
	t := toMinutes(start) + dur
	return fmt.Sprintf("%02d:%02d", t/60, t%60)
}

// busy — занятие, пересекающееся по времени с [start, start+dur) у преподавателя teacher или в аудитории room
// на дату date (BR-024, CTR-SCH-010); пусто — свободно.
func (s *Service) busy(ctx context.Context, tx *gorm.DB, centerID int64, date time.Time, start string, dur int, teacher, room *int64, exclude int64) (string, error) {
	slots, err := s.journal.SlotsOn(ctx, tx, centerID, date, exclude)
	if err != nil {
		return "", err
	}
	a, b := toMinutes(start), toMinutes(start)+dur
	same := func(x, y *int64) bool { return x != nil && y != nil && *x == *y }
	for _, sl := range slots {
		sa := toMinutes(sl.StartTime)
		if a >= sa+sl.DurationMin || sa >= b {
			continue
		}
		when := fmt.Sprintf("«%s» в это время (%s–%s)", sl.GroupName, sl.StartTime, endTime(sl.StartTime, sl.DurationMin))
		if same(teacher, sl.TeacherID) {
			return "Преподаватель занят: " + when, nil
		}
		if same(room, sl.RoomID) {
			return "Аудитория занята: " + when, nil
		}
	}
	return "", nil
}

// CreateException добавляет исключение расписания.
func (s *Service) CreateException(ctx context.Context, actor audit.Actor, centerID int64, req ExceptionRequest) (ExceptionDTO, error) {
	req.Reason = strings.TrimSpace(req.Reason)
	fields := map[string]string{}
	if len([]rune(req.Reason)) > 200 {
		fields["reason"] = "Причина — до 200 символов"
	}
	from := parseDate(req.Date, "date", fields)
	to := from
	if req.Kind != KindMove && req.DateTo != "" {
		to = parseDate(req.DateTo, "dateTo", fields)
	}
	if _, bad := fields["date"]; !bad && fields["dateTo"] == "" {
		if to.Before(from) {
			fields["dateTo"] = "Конец периода не раньше начала"
		} else if to.Sub(from) > maxPeriod*24*time.Hour {
			fields["dateTo"] = "Период — не больше года"
		}
	}
	switch req.Kind {
	case KindHoliday:
	case KindMove:
		if req.GroupID == nil {
			fields["groupId"] = "Выберите группу"
		}
		if !timeRe.MatchString(req.NewStartTime) {
			fields["newStartTime"] = "Укажите время в формате ЧЧ:ММ"
		}
		parseDate(req.NewDate, "newDate", fields)
	case KindSubstitute:
		if req.GroupID == nil {
			fields["groupId"] = "Выберите группу"
		}
		if req.SubstituteTeacherID == nil {
			fields["substituteTeacherId"] = "Выберите преподавателя замены"
		}
	default:
		fields["kind"] = "Вид: holiday, move или substitute"
	}
	if len(fields) > 0 {
		return ExceptionDTO{}, apierr.Validation("Проверьте данные исключения", fields)
	}
	var id int64
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		switch req.Kind {
		case KindHoliday:
			err = s.checkHoliday(ctx, tx, centerID, req)
		case KindMove:
			err = s.checkMove(ctx, tx, centerID, from, req)
		case KindSubstitute:
			err = s.checkSubstitute(ctx, tx, centerID, from, to, req)
		}
		if err != nil {
			return err
		}
		var newDate *string
		var newStart *string
		var branch *int64
		if req.Kind == KindMove {
			newDate, newStart = &req.NewDate, &req.NewStartTime
		}
		if req.Kind == KindHoliday {
			branch = req.BranchID
		}
		var group, sub *int64
		if req.Kind != KindHoliday {
			group = req.GroupID
		}
		if req.Kind == KindSubstitute {
			sub = req.SubstituteTeacherID
		}
		id, err = s.repo.InsertException(ctx, tx, newException{CenterID: centerID, Kind: req.Kind, BranchID: branch, GroupID: group,
			Date: from, DateTo: to, NewDate: newDate, NewStartTime: newStart, SubstituteID: sub, Reason: req.Reason, CreatedBy: actor.Name})
		if uniqueViolation(err, "uq_schedule_exceptions_move") {
			return apierr.Field("Занятие этого дня уже перенесено", "date", "Уже перенесено")
		}
		if err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "schedule.exception.created", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"exception": id, "kind": req.Kind, "group": group, "branch": branch, "date": req.Date, "dateTo": to.Format(dateLayout),
				"newDate": newDate, "newStartTime": newStart, "substitute": sub}, Reason: req.Reason})
	})
	if err != nil {
		return ExceptionDTO{}, err
	}
	return s.exception(ctx, s.repo.DB(), centerID, id)
}

func (s *Service) exception(ctx context.Context, tx *gorm.DB, centerID, id int64) (ExceptionDTO, error) {
	r, err := s.repo.Exception(ctx, tx, centerID, id)
	if err != nil {
		return ExceptionDTO{}, err
	}
	if r == nil || !visible(ctx, *r) {
		return ExceptionDTO{}, apierr.NotFound("Исключение не найдено")
	}
	return exceptionToDTO(*r), nil
}

// checkHoliday — каникулы всего центра задаёт только владелец; администратор — для своего филиала.
func (s *Service) checkHoliday(ctx context.Context, tx *gorm.DB, centerID int64, req ExceptionRequest) error {
	if req.BranchID != nil {
		return s.allowBranch(ctx, tx, centerID, *req.BranchID)
	}
	if sc, ok := access.From(ctx); ok && sc.Restricted() {
		return apierr.Field("Выберите свой филиал", "branchId", "Каникулы всего центра задаёт владелец")
	}
	return nil
}

// checkMove — исходный день — занятие по расписанию группы без созданного занятия; новый день — не каникулы, без
// занятия группы и без конфликтов преподавателя и аудитории.
func (s *Service) checkMove(ctx context.Context, tx *gorm.DB, centerID int64, from time.Time, req ExceptionRequest) error {
	g, err := s.lockGroup(ctx, tx, centerID, *req.GroupID)
	if err != nil {
		return err
	}
	slot, st, err := s.journal.SlotFor(ctx, tx, g, from)
	if err != nil {
		return err
	}
	switch {
	case st.MovedTo != nil:
		return apierr.Field("Занятие этого дня уже перенесено", "date", "Уже перенесено")
	case slot == nil || slot.MovedFrom != nil:
		return apierr.Field("В этот день у группы нет занятия по расписанию", "date", "Выберите день по расписанию")
	}
	if has, err := s.repo.LessonExists(ctx, tx, g.ID, from); err != nil {
		return err
	} else if has {
		return apierr.Field("Занятие этого дня уже создано в журнале: перенос недоступен", "date", "Занятие уже создано")
	}
	newDate, _ := time.Parse(dateLayout, req.NewDate)
	if toMinutes(req.NewStartTime)+g.DurationMin > 24*60 {
		return apierr.Field("Занятие должно закончиться до полуночи", "newStartTime", "Слишком поздно")
	}
	if !newDate.Equal(from) {
		target, tst, err := s.journal.SlotFor(ctx, tx, g, newDate)
		if err != nil {
			return err
		}
		if tst.Holiday {
			return apierr.Field("В этот день каникулы или праздник", "newDate", "Каникулы")
		}
		if target != nil {
			return apierr.Field("В этот день у группы уже есть занятие", "newDate", "Выберите другой день")
		}
		if has, err := s.repo.LessonExists(ctx, tx, g.ID, newDate); err != nil {
			return err
		} else if has {
			return apierr.Field("В этот день у группы уже есть занятие", "newDate", "Выберите другой день")
		}
	}
	// Ведёт тот же преподаватель, что и в исходный день (с учётом замены).
	msg, err := s.busy(ctx, tx, centerID, newDate, req.NewStartTime, g.DurationMin, slot.TeacherID, g.RoomID, g.ID)
	if err != nil {
		return err
	}
	if msg != "" {
		return apierr.Field("Пересечение в расписании", "newStartTime", msg)
	}
	return nil
}

// checkSubstitute — преподаватель замены активен в центре, не основной преподаватель группы, периоды замен группы
// не пересекаются, в каждом занятии периода замена свободна.
func (s *Service) checkSubstitute(ctx context.Context, tx *gorm.DB, centerID int64, from, to time.Time, req ExceptionRequest) error {
	g, err := s.lockGroup(ctx, tx, centerID, *req.GroupID)
	if err != nil {
		return err
	}
	sub := *req.SubstituteTeacherID
	if g.TeacherID != nil && *g.TeacherID == sub {
		return apierr.Field("Это основной преподаватель группы", "substituteTeacherId", "Выберите другого преподавателя")
	}
	if ok, err := s.repo.ActiveTeacherExists(ctx, tx, centerID, sub); err != nil {
		return err
	} else if !ok {
		return apierr.Field("Выберите активного преподавателя центра", "substituteTeacherId", "Неизвестный преподаватель")
	}
	if overlaps, err := s.repo.SubstituteOverlaps(ctx, tx, g.ID, from, to); err != nil {
		return err
	} else if overlaps {
		return apierr.Conflict("На этот период у группы уже назначена замена")
	}
	slots, err := s.journal.GroupSlots(ctx, tx, g, from, to)
	if err != nil {
		return err
	}
	for _, sl := range slots {
		msg, err := s.busy(ctx, tx, centerID, sl.Date, sl.StartTime, sl.DurationMin, &sub, nil, g.ID)
		if err != nil {
			return err
		}
		if msg != "" {
			return apierr.Field("Преподаватель замены занят", "substituteTeacherId", sl.Date.Format("02.01.2006")+": "+msg)
		}
	}
	return nil
}

// DeleteException удаляет исключение. Перенос, по которому уже создано занятие в новый день, не удаляется;
// уже созданные занятия периода замены сохраняют преподавателя.
func (s *Service) DeleteException(ctx context.Context, actor audit.Actor, centerID, id int64) error {
	return s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.repo.LockException(ctx, tx, centerID, id); err != nil {
			return err
		}
		e, err := s.exception(ctx, tx, centerID, id)
		if err != nil {
			return err
		}
		if e.Kind == KindHoliday {
			if err := s.checkHoliday(ctx, tx, centerID, ExceptionRequest{BranchID: e.BranchID}); err != nil {
				return err
			}
		}
		if e.Kind == KindMove && e.GroupID != nil && e.NewDate != nil {
			nd, _ := time.Parse(dateLayout, *e.NewDate)
			if has, err := s.repo.LessonExists(ctx, tx, *e.GroupID, nd); err != nil {
				return err
			} else if has {
				return apierr.Conflict("По переносу уже создано занятие: отменить перенос нельзя")
			}
		}
		if err := s.repo.DeleteException(ctx, tx, id); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "schedule.exception.deleted", EntityType: "center", EntityID: itoa(centerID),
			Before: map[string]any{"exception": id, "kind": e.Kind, "group": e.GroupID, "date": e.Date, "dateTo": e.DateTo}, Reason: "Исключение расписания удалено"})
	})
}
