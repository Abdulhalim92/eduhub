package marketplace

import (
	"context"
	"fmt"
	"strconv"
	"strings"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Личные курсы преподавателя, разрешения на курсы каталога центра и курс группы (LRN-TCH-030, BR-042, BR-043).

// validateCourseFields — общая проверка полей курса; titleExists — уникальность в нужной области.
func validateCourseFields(title, direction, description string, titleExists func(string) (bool, error)) (string, error) {
	title = strings.TrimSpace(title)
	fields := map[string]string{}
	if n := len([]rune(title)); n < 3 || n > 80 {
		fields["title"] = "Название — от 3 до 80 символов"
	} else if exists, err := titleExists(title); err != nil {
		return "", err
	} else if exists {
		fields["title"] = "У вас уже есть курс с таким названием"
	}
	if !contains(courseDirections, direction) {
		fields["direction"] = "Выберите направление"
	}
	if len([]rune(description)) > 600 {
		fields["description"] = "Описание — не длиннее 600 символов"
	}
	if len(fields) > 0 {
		return "", apierr.Validation("Проверьте данные курса", fields)
	}
	return title, nil
}

// CreateTeacherCourse создаёт личный курс преподавателя в «Моих курсах».
func (s *Service) CreateTeacherCourse(ctx context.Context, actor audit.Actor, centerID, staffID int64, title, direction, description string) (CourseDTO, error) {
	title, err := validateCourseFields(title, direction, description, func(t string) (bool, error) {
		return s.repo.TeacherTitleExists(ctx, staffID, t, 0)
	})
	if err != nil {
		return CourseDTO{}, err
	}
	center, staff := centerID, staffID
	c := Course{Title: title, Direction: direction, Description: strings.TrimSpace(description), Status: StatusPrivate,
		Note: "Личный курс преподавателя", OwnerCenterID: &center, OwnerStaffID: &staff, Content: Program{Modules: []Module{}}, ContentSeq: 1}
	err = s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.repo.CreateCourse(ctx, tx, &c); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "course.created", EntityType: "course",
			EntityID: strconv.FormatInt(c.ID, 10), EntityName: c.Title})
	})
	if err != nil {
		return CourseDTO{}, err
	}
	return s.courseDTO(ctx, c)
}

// ListTeacherCourses — «Мои курсы» преподавателя в центре.
func (s *Service) ListTeacherCourses(ctx context.Context, centerID, staffID int64) ([]CourseDTO, error) {
	rows, err := s.repo.TeacherCourses(ctx, centerID, staffID)
	if err != nil {
		return nil, err
	}
	return s.courseDTOs(ctx, rows)
}

// TeacherCatalog — «Каталог центра» для преподавателя: только курсы с разрешением (BR-043), только просмотр.
func (s *Service) TeacherCatalog(ctx context.Context, centerID, staffID int64) ([]CourseDTO, error) {
	rows, err := s.repo.PermittedCourses(ctx, centerID, staffID)
	if err != nil {
		return nil, err
	}
	return s.courseDTOs(ctx, rows)
}

// CenterOwnCourses — курсы каталога центра (собственные и переданные преподавателями), без личных курсов.
func (s *Service) CenterOwnCourses(ctx context.Context, centerID int64) ([]CourseDTO, error) {
	rows, err := s.repo.OwnCourses(ctx, centerID)
	if err != nil {
		return nil, err
	}
	return s.courseDTOs(ctx, rows)
}

func (s *Service) courseDTOs(ctx context.Context, rows []Course) ([]CourseDTO, error) {
	out := make([]CourseDTO, 0, len(rows))
	for _, c := range rows {
		dto, err := s.courseDTO(ctx, c)
		if err != nil {
			return nil, err
		}
		out = append(out, dto)
	}
	return out, nil
}

// TransferTeacherCourse передаёт личный курс в каталог центра копией: у центра появляется собственный курс с той
// же программой, у преподавателя остаётся оригинал. Допущение (Q-043): передача — копия, а не смена владельца.
func (s *Service) TransferTeacherCourse(ctx context.Context, actor audit.Actor, centerID, staffID, courseID int64) (CourseDTO, error) {
	var copyCourse Course
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		src, err := s.repo.CourseTx(ctx, tx, courseID, true)
		if err != nil {
			return err
		}
		caller := Caller{CenterID: &centerID, StaffID: &staffID}
		if !caller.ownsPersonal(src) {
			return apierr.NotFound("Курс не найден")
		}
		exists, err := s.repo.CenterTitleExists(ctx, centerID, src.Title, 0)
		if err != nil {
			return err
		}
		if exists {
			return apierr.Field("В каталоге центра уже есть курс с таким названием", "title", "Переименуйте курс перед передачей")
		}
		center := centerID
		copyCourse = Course{Title: src.Title, Direction: src.Direction, Description: src.Description, Status: StatusPrivate,
			Note: "Передан преподавателем", OwnerCenterID: &center, Lessons: src.Lessons, Tests: src.Tests,
			Content: src.Content, ContentSeq: src.ContentSeq}
		if err := s.repo.CreateCourse(ctx, tx, &copyCourse); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "course.transferred", EntityType: "course",
			EntityID: strconv.FormatInt(copyCourse.ID, 10), EntityName: copyCourse.Title,
			Reason: "из личного курса №" + strconv.FormatInt(src.ID, 10)})
	})
	if err != nil {
		return CourseDTO{}, err
	}
	return s.courseDTO(ctx, copyCourse)
}

// centerCourseTx — курс каталога центра для изменения разрешений; иначе 404.
func (s *Service) centerCourseTx(ctx context.Context, tx *gorm.DB, centerID, courseID int64) (*Course, error) {
	c, err := s.repo.CourseTx(ctx, tx, courseID, false)
	if err != nil {
		return nil, err
	}
	if !c.IsCenterCourse(centerID) {
		return nil, apierr.NotFound("Курс не найден")
	}
	return c, nil
}

// teacherInCenter — активный преподаватель центра; иначе ошибка поля staffId.
func (s *Service) teacherInCenter(ctx context.Context, tx *gorm.DB, centerID, staffID int64) error {
	ok, err := s.repo.ActiveTeacherExists(ctx, tx, centerID, staffID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.Field("Выберите преподавателя центра", "staffId", "Неизвестный преподаватель")
	}
	return nil
}

// GrantCoursePermission открывает преподавателю курс каталога центра (BR-043). Повтор — не ошибка.
func (s *Service) GrantCoursePermission(ctx context.Context, actor audit.Actor, centerID, courseID, staffID int64) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		c, err := s.centerCourseTx(ctx, tx, centerID, courseID)
		if err != nil {
			return err
		}
		if err := s.teacherInCenter(ctx, tx, centerID, staffID); err != nil {
			return err
		}
		granted, err := s.repo.GrantPermission(ctx, tx, centerID, courseID, staffID, actor.UID)
		if err != nil {
			return err
		}
		if !granted {
			return nil
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "course.permission.granted", EntityType: "course",
			EntityID: strconv.FormatInt(c.ID, 10), EntityName: c.Title,
			Reason: "преподаватель №" + strconv.FormatInt(staffID, 10)})
	})
}

// RevokeCoursePermission отзывает разрешение. Уже прикреплённый курс у групп преподавателя остаётся до замены
// (допущение Q-043: отзыв разрешения не открепляет курс автоматически).
func (s *Service) RevokeCoursePermission(ctx context.Context, actor audit.Actor, centerID, courseID, staffID int64) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		c, err := s.centerCourseTx(ctx, tx, centerID, courseID)
		if err != nil {
			return err
		}
		revoked, err := s.repo.RevokePermission(ctx, tx, centerID, courseID, staffID)
		if err != nil {
			return err
		}
		if !revoked {
			return nil
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "course.permission.revoked", EntityType: "course",
			EntityID: strconv.FormatInt(c.ID, 10), EntityName: c.Title,
			Reason: "преподаватель №" + strconv.FormatInt(staffID, 10)})
	})
}

// CoursePermissions — преподаватели с разрешением на курс каталога центра.
func (s *Service) CoursePermissions(ctx context.Context, centerID, courseID int64) ([]int64, error) {
	if _, err := s.centerCourseTx(ctx, s.db, centerID, courseID); err != nil {
		return nil, err
	}
	return s.repo.PermittedStaff(ctx, centerID, courseID)
}

// lockGroupForCourse — группа центра под блокировкой; администратор — только своего филиала (BR-038),
// преподаватель — только своя группа. Иначе 404.
func (s *Service) lockGroupForCourse(ctx context.Context, tx *gorm.DB, caller Caller, groupID int64) (*groupRow, error) {
	if caller.CenterID == nil {
		return nil, apierr.NotFound("Группа не найдена")
	}
	g, err := s.repo.LockGroupForCourse(ctx, tx, *caller.CenterID, access.BranchFilter(ctx), groupID, caller.StaffID)
	if err != nil {
		return nil, err
	}
	if g == nil {
		return nil, apierr.NotFound("Группа не найдена")
	}
	return g, nil
}

// HomeworkCopier копирует домашние задания курса в группу (реализует модуль homework). Узкий интерфейс
// у потребителя: маркетплейс не пишет в чужие таблицы.
type HomeworkCopier interface {
	CopyCourseHomework(ctx context.Context, tx *gorm.DB, centerID, groupID, courseID int64, createdBy *int64, materialIDs []int64, titles []string) error
}

// SetHomeworkCopier подключает копирование ДЗ курса (вызывается при сборке сервера).
func (s *Service) SetHomeworkCopier(c HomeworkCopier) { s.homework = c }

// courseHomework — материалы типа «домашнее задание» в программе курса.
func courseHomework(p Program) ([]int64, []string) {
	ids, titles := []int64{}, []string{}
	for _, m := range p.Modules {
		for _, l := range m.Lessons {
			for _, mat := range l.Materials {
				if mat.Type == "homework" {
					ids, titles = append(ids, mat.ID), append(titles, mat.Name)
				}
			}
		}
	}
	return ids, titles
}

// AttachGroupCourse прикрепляет курс к группе или заменяет прикреплённый одним действием (BR-042):
//   - личный курс преподавателя этой группы (без передачи в центр);
//   - курс каталога центра группы: администратору и владельцу — любой, преподавателю — с разрешением (BR-043).
//
// Курс другого центра — 404; курс центра без разрешения — 409 с пояснением.
// copyHomework — по явному выбору ДЗ курса копируются в группу (BR-042); тесты курса — вместе с тестами (этап B4).
func (s *Service) AttachGroupCourse(ctx context.Context, actor audit.Actor, caller Caller, groupID, courseID int64, copyHomework bool) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		g, err := s.lockGroupForCourse(ctx, tx, caller, groupID)
		if err != nil {
			return err
		}
		course, err := s.repo.CourseTx(ctx, tx, courseID, false)
		if err != nil {
			return err
		}
		center := *caller.CenterID
		switch {
		case course.OwnerCenterID == nil || *course.OwnerCenterID != center:
			return apierr.NotFound("Курс не найден")
		case course.IsPersonal():
			if g.TeacherID == nil || *course.OwnerStaffID != *g.TeacherID {
				return apierr.Conflict("Личный курс прикрепляется только к группам его автора")
			}
		case caller.StaffID != nil:
			ok, err := s.repo.HasPermission(ctx, tx, center, course.ID, *caller.StaffID)
			if err != nil {
				return err
			}
			if !ok {
				return apierr.Conflict("Центр не дал разрешения на этот курс")
			}
		}
		if copyHomework {
			if s.homework == nil {
				return fmt.Errorf("marketplace: homework copier not configured")
			}
			ids, titles := courseHomework(course.Content)
			if err := s.homework.CopyCourseHomework(ctx, tx, center, g.ID, course.ID, caller.StaffID, ids, titles); err != nil {
				return err
			}
		}
		if g.CourseID != nil && *g.CourseID == course.ID {
			return nil
		}
		if err := s.repo.SetGroupCourse(ctx, tx, g.ID, &course.ID); err != nil {
			return err
		}
		action := "course.attached"
		if g.CourseID != nil {
			action = "course.replaced"
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: action, EntityType: "group",
			EntityID: strconv.FormatInt(g.ID, 10), EntityName: g.Name,
			Reason: "курс «" + course.Title + "»"})
	})
}

// DetachGroupCourse открепляет курс от группы (BR-042): материалы курса скрываются от группы, ничего не удаляется.
// Повтор у группы без курса — не ошибка.
func (s *Service) DetachGroupCourse(ctx context.Context, actor audit.Actor, caller Caller, groupID int64) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		g, err := s.lockGroupForCourse(ctx, tx, caller, groupID)
		if err != nil {
			return err
		}
		if g.CourseID == nil {
			return nil
		}
		if err := s.repo.SetGroupCourse(ctx, tx, g.ID, nil); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "course.detached", EntityType: "group",
			EntityID: strconv.FormatInt(g.ID, 10), EntityName: g.Name})
	})
}
