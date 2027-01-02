package materials

import (
	"context"
	"log/slog"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Статусы видимости материала в группе (BR-065).
const (
	StatusPublished = "published"
	StatusDraft     = "draft"
	dateLayout      = "2006-01-02"
)

// Files выдаёт временную ссылку на файл хранилища центра.
type Files interface {
	DownloadURL(ctx context.Context, centerID, fileID int64) (string, error)
}

// Notifier отправляет уведомление во «Входящие».
type Notifier interface {
	Notify(ctx context.Context, req notify.Request) (notify.NotificationDTO, error)
}

// Service — вкладка «Занятия» преподавателя и доступ ученика к материалам.
type Service struct {
	repo     *Repository
	files    Files
	notifier Notifier
	now      func() time.Time
}

// NewService создаёт сервис материалов группы.
func NewService(repo *Repository, files Files, notifier Notifier) *Service {
	return &Service{repo: repo, files: files, notifier: notifier, now: time.Now}
}

// today — текущая дата в Asia/Dushanbe (полночь UTC той же календарной даты).
func (s *Service) today() time.Time {
	d := s.now().In(clock.Dushanbe())
	return time.Date(d.Year(), d.Month(), d.Day(), 0, 0, 0, 0, time.UTC)
}

// visibleNow — ученики видят материал: опубликован и дата открытия не задана или наступила.
func visibleNow(v visibility, ok bool, today time.Time) bool {
	if !ok {
		return true
	}
	if v.Status != StatusPublished {
		return false
	}
	return v.OpenAt == nil || !dateOnly(*v.OpenAt).After(today)
}

func dateOnly(t time.Time) time.Time {
	return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC)
}

func statusOf(v visibility, ok bool) (string, *string) {
	if !ok {
		return StatusPublished, nil
	}
	if v.OpenAt == nil {
		return v.Status, nil
	}
	d := v.OpenAt.Format(dateLayout)
	return v.Status, &d
}

// locate ищет материал в программе: материал и название урока.
func locate(p marketplace.Program, id int64) (*marketplace.Material, string) {
	for _, m := range p.Modules {
		for _, l := range m.Lessons {
			for i := range l.Materials {
				if l.Materials[i].ID == id {
					return &l.Materials[i], l.Title
				}
			}
		}
	}
	return nil, ""
}

// teacherCourse — группа преподавателя с прикреплённым курсом и его программой.
type teacherCourse struct {
	group    *groupCourse
	courseID int64
	program  marketplace.Program
}

func (s *Service) teacherCourse(ctx context.Context, centerID, staffID, groupID int64, needCourse bool) (*teacherCourse, error) {
	g, err := s.repo.TeacherGroup(ctx, centerID, staffID, groupID)
	if err != nil {
		return nil, err
	}
	if g == nil {
		return nil, apierr.NotFound("Группа не найдена")
	}
	out := &teacherCourse{group: g}
	if g.CourseID == nil {
		if needCourse {
			return nil, apierr.NotFound("Материал не найден")
		}
		return out, nil
	}
	p, found, err := s.repo.Program(ctx, *g.CourseID)
	if err != nil {
		return nil, err
	}
	if !found && needCourse {
		return nil, apierr.NotFound("Материал не найден")
	}
	out.courseID, out.program = *g.CourseID, p
	return out, nil
}

// GroupMaterials — вкладка «Занятия»: программа курса группы с видимостью и числом открывших.
func (s *Service) GroupMaterials(ctx context.Context, centerID, staffID, groupID int64) (GroupMaterialsDTO, error) {
	tc, err := s.teacherCourse(ctx, centerID, staffID, groupID, false)
	if err != nil {
		return GroupMaterialsDTO{}, err
	}
	out := GroupMaterialsDTO{Modules: []ModuleDTO{}}
	if tc.courseID == 0 {
		return out, nil
	}
	out.Course = &CourseRef{ID: tc.courseID, Title: tc.group.CourseTitle}
	vis, err := s.repo.Visibility(ctx, groupID, tc.courseID)
	if err != nil {
		return GroupMaterialsDTO{}, err
	}
	studs, err := s.repo.ActiveStudents(ctx, centerID, groupID)
	if err != nil {
		return GroupMaterialsDTO{}, err
	}
	views, err := s.repo.Views(ctx, tc.courseID, studentIDs(studs))
	if err != nil {
		return GroupMaterialsDTO{}, err
	}
	opened := map[int64]int{}
	for _, v := range views {
		opened[v.MaterialID]++
	}
	today := s.today()
	for _, m := range tc.program.Modules {
		md := ModuleDTO{ID: m.ID, Title: m.Title, Lessons: []LessonDTO{}}
		for _, l := range m.Lessons {
			ld := LessonDTO{ID: l.ID, Title: l.Title, Materials: []MaterialRowDTO{}}
			for _, mat := range l.Materials {
				v, ok := vis[mat.ID]
				st, at := statusOf(v, ok)
				ld.Materials = append(ld.Materials, MaterialRowDTO{ID: mat.ID, Type: mat.Type, Name: mat.Name, Status: st, OpenAt: at,
					VisibleNow: visibleNow(v, ok, today), HasContent: mat.HasContent(), Opened: opened[mat.ID], Students: len(studs)})
			}
			md.Lessons = append(md.Lessons, ld)
		}
		out.Modules = append(out.Modules, md)
	}
	return out, nil
}

// GroupMaterial — материал группы: содержимое, видимость и «Кто открыл».
func (s *Service) GroupMaterial(ctx context.Context, centerID, staffID, groupID, materialID int64) (GroupMaterialDTO, error) {
	tc, err := s.teacherCourse(ctx, centerID, staffID, groupID, true)
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	mat, lesson := locate(tc.program, materialID)
	if mat == nil {
		return GroupMaterialDTO{}, apierr.NotFound("Материал не найден")
	}
	vis, err := s.repo.Visibility(ctx, groupID, tc.courseID)
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	v, ok := vis[materialID]
	st, at := statusOf(v, ok)
	content, err := s.content(ctx, centerID, *mat)
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	out := GroupMaterialDTO{ContentDTO: content, Lesson: lesson, Status: st, OpenAt: at, VisibleNow: visibleNow(v, ok, s.today()), Views: []ViewDTO{}}
	studs, err := s.repo.ActiveStudents(ctx, centerID, groupID)
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	views, err := s.repo.Views(ctx, tc.courseID, studentIDs(studs))
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	openedAt := map[int64]time.Time{}
	for _, vw := range views {
		if vw.MaterialID == materialID {
			openedAt[vw.StudentID] = vw.OpenedAt
		}
	}
	for _, st := range studs {
		row := ViewDTO{StudentID: st.ID, Name: st.Name}
		if t, ok := openedAt[st.ID]; ok {
			t := t.UTC()
			row.OpenedAt = &t
		}
		out.Views = append(out.Views, row)
	}
	return out, nil
}

// SetVisibility задаёт видимость материала курса в группе преподавателя (BR-065).
func (s *Service) SetVisibility(ctx context.Context, centerID, staffID, groupID, materialID int64, req VisibilityRequest) (GroupMaterialDTO, error) {
	if req.Status != StatusPublished && req.Status != StatusDraft {
		return GroupMaterialDTO{}, apierr.Field("Неверный статус", "status", "published или draft")
	}
	var openAt *time.Time
	if req.OpenAt != nil && *req.OpenAt != "" {
		d, err := time.Parse(dateLayout, *req.OpenAt)
		if err != nil {
			return GroupMaterialDTO{}, apierr.Field("Неверная дата открытия", "openAt", "YYYY-MM-DD")
		}
		openAt = &d
	}
	tc, err := s.teacherCourse(ctx, centerID, staffID, groupID, true)
	if err != nil {
		return GroupMaterialDTO{}, err
	}
	if mat, _ := locate(tc.program, materialID); mat == nil {
		return GroupMaterialDTO{}, apierr.NotFound("Материал не найден")
	}
	if err := s.repo.SaveVisibility(ctx, centerID, groupID, tc.courseID, materialID, staffID, req.Status, openAt); err != nil {
		return GroupMaterialDTO{}, err
	}
	return s.GroupMaterial(ctx, centerID, staffID, groupID, materialID)
}

// Remind отправляет напоминание активным ученикам группы со своим входом, не открывшим видимый материал;
// по материалу группы — не чаще раза в сутки (BR-065).
func (s *Service) Remind(ctx context.Context, centerID, staffID, groupID, materialID int64) (RemindDTO, error) {
	tc, err := s.teacherCourse(ctx, centerID, staffID, groupID, true)
	if err != nil {
		return RemindDTO{}, err
	}
	mat, _ := locate(tc.program, materialID)
	if mat == nil {
		return RemindDTO{}, apierr.NotFound("Материал не найден")
	}
	vis, err := s.repo.Visibility(ctx, groupID, tc.courseID)
	if err != nil {
		return RemindDTO{}, err
	}
	today := s.today()
	if v, ok := vis[materialID]; !visibleNow(v, ok, today) {
		return RemindDTO{}, apierr.Conflict("Материал скрыт от учеников: напоминание не отправлено")
	}
	studs, err := s.repo.ActiveStudents(ctx, centerID, groupID)
	if err != nil {
		return RemindDTO{}, err
	}
	views, err := s.repo.Views(ctx, tc.courseID, studentIDs(studs))
	if err != nil {
		return RemindDTO{}, err
	}
	seen := map[int64]bool{}
	for _, v := range views {
		if v.MaterialID == materialID {
			seen[v.StudentID] = true
		}
	}
	var accounts []int64
	for _, st := range studs {
		if st.AccountID != nil && !seen[st.ID] {
			accounts = append(accounts, *st.AccountID)
		}
	}
	claimed, err := s.repo.ClaimReminder(ctx, centerID, groupID, tc.courseID, materialID, staffID, today, len(accounts))
	if err != nil {
		return RemindDTO{}, err
	}
	if !claimed {
		return RemindDTO{}, apierr.Conflict("Напоминание по этому материалу сегодня уже отправлено")
	}
	sent := 0
	cid := centerID
	key := "material_reminder:" + strconv.FormatInt(groupID, 10) + ":" + strconv.FormatInt(tc.courseID, 10) + ":" +
		strconv.FormatInt(materialID, 10) + ":" + today.Format(dateLayout) + ":"
	for _, acc := range accounts {
		if s.notifier == nil {
			break
		}
		_, err := s.notifier.Notify(ctx, notify.Request{EventKey: key + strconv.FormatInt(acc, 10), AccountID: acc, CenterID: &cid,
			Channel: "log", Template: "material.reminder", Data: map[string]string{"material": mat.Name, "group": tc.group.GroupName}})
		if err != nil {
			slog.ErrorContext(ctx, "materials: reminder", "center_id", centerID, "group_id", groupID, "err", err)
			continue
		}
		sent++
	}
	if sent != len(accounts) {
		if err := s.repo.UpdateReminderSent(ctx, groupID, tc.courseID, materialID, today, sent); err != nil {
			return RemindDTO{}, err
		}
	}
	return RemindDTO{Sent: sent}, nil
}

// content — содержимое материала с временной ссылкой на файл.
func (s *Service) content(ctx context.Context, centerID int64, m marketplace.Material) (ContentDTO, error) {
	out := ContentDTO{ID: m.ID, Type: m.Type, Name: m.Name, URL: m.URL, Body: m.Body, FileName: m.FileName}
	if m.FileID != 0 && s.files != nil {
		u, err := s.files.DownloadURL(ctx, centerID, m.FileID)
		if err != nil {
			return ContentDTO{}, err
		}
		out.FileURL = &u
	}
	return out, nil
}

func studentIDs(studs []student) []int64 {
	out := make([]int64, 0, len(studs))
	for _, s := range studs {
		out = append(out, s.ID)
	}
	return out
}
