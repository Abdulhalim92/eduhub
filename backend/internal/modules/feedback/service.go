package feedback

import (
	"context"
	"log/slog"
	"strconv"
	"strings"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Notifier — доставка уведомлений (модуль notify).
type Notifier interface {
	Notify(ctx context.Context, req notify.Request) (notify.NotificationDTO, error)
}

// Service — оценки.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
	notify    Notifier
}

// NewService создаёт сервис оценок; notifier может быть nil (тревоги не отправляются).
func NewService(repo *Repository, guardians Guardians, notifier Notifier) *Service {
	return &Service{repo: repo, guardians: guardians, notify: notifier}
}

// studentCenter — центр ученика для автора: родителю (auth.RoleParent) — по активной опеке, ученику
// (auth.RoleStudent) — свой центр из токена tenantID.
func (s *Service) studentCenter(ctx context.Context, role string, accountID, tenantID, studentID int64) (int64, error) {
	switch role {
	case auth.RoleParent:
		tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
		if err != nil {
			return 0, err
		}
		if !found {
			return 0, apierr.NotFound("Ребёнок не найден")
		}
		return tenant, nil
	case auth.RoleStudent:
		ok, err := s.repo.StudentInCenter(ctx, tenantID, studentID)
		if err != nil {
			return 0, err
		}
		if !ok {
			return 0, apierr.NotFound("Ученик не найден")
		}
		return tenantID, nil
	default:
		return 0, apierr.New(apierr.CodeForbidden, "Оценивать могут родитель и ученик")
	}
}

// objectTitle проверяет объект и возвращает его название для уведомления (BR-051):
// занятие — проведённое занятие группы ученика; курс — курс группы ученика; центр — центр ученика.
func (s *Service) objectTitle(ctx context.Context, tenant, studentID int64, kind string, id int64) (string, error) {
	groupID, err := s.repo.StudentGroup(ctx, studentID)
	if err != nil {
		return "", err
	}
	switch kind {
	case ObjectLesson:
		row, found, err := s.repo.GroupLesson(ctx, tenant, groupID, id)
		if err != nil {
			return "", err
		}
		if !found || groupID == nil {
			return "", apierr.NotFound("Занятие не найдено")
		}
		if row.Status != "conducted" {
			return "", apierr.Conflict("Оценить можно только проведённое занятие")
		}
		return "занятие группы «" + row.Group + "» " + row.Date.Format("02.01.2006"), nil
	case ObjectCourse:
		title, found, err := s.repo.GroupCourseTitle(ctx, groupID, id)
		if err != nil {
			return "", err
		}
		if !found || groupID == nil {
			return "", apierr.NotFound("Курс не найден")
		}
		return "курс «" + title + "»", nil
	case ObjectCenter:
		if id != tenant {
			return "", apierr.NotFound("Центр не найден")
		}
		return "центр", nil
	default:
		return "", apierr.Field("Оценить можно занятие, курс или центр", "objectKind", "lesson | course | center")
	}
}

// Rate сохраняет оценку один раз на объект (BR-051); повтор — 409 «Вы уже оценили». role — auth.RoleParent
// (за ребёнка по опеке) или auth.RoleStudent (со своим входом, tenantID из токена). Оценка 1–3 после записи
// отправляет тревожное уведомление владельцу центра; ошибка доставки оценку не отменяет.
func (s *Service) Rate(ctx context.Context, role string, accountID, tenantID, studentID int64, req RateRequest) (RatingDTO, error) {
	comment := strings.TrimSpace(req.Comment)
	if req.Stars < 1 || req.Stars > 5 {
		return RatingDTO{}, apierr.Field("Оценка — от 1 до 5 звёзд", "stars", "1..5")
	}
	if len([]rune(comment)) > 1000 {
		return RatingDTO{}, apierr.Field("Комментарий — не длиннее 1000 символов", "comment", "До 1000 символов")
	}
	tenant, err := s.studentCenter(ctx, role, accountID, tenantID, studentID)
	if err != nil {
		return RatingDTO{}, err
	}
	title, err := s.objectTitle(ctx, tenant, studentID, req.ObjectKind, req.ObjectID)
	if err != nil {
		return RatingDTO{}, err
	}
	id, createdAt, inserted, err := s.repo.Insert(ctx, newRating{CenterID: tenant, AccountID: accountID, AuthorRole: role, StudentID: studentID,
		ObjectKind: req.ObjectKind, ObjectID: req.ObjectID, Stars: req.Stars, Comment: comment})
	if err != nil {
		return RatingDTO{}, err
	}
	if !inserted {
		return RatingDTO{}, apierr.Conflict("Вы уже оценили")
	}
	if req.Stars <= lowThreshold {
		s.alertLow(ctx, tenant, id, req.Stars, title, comment)
	}
	return RatingDTO{ID: id, StudentID: studentID, ObjectKind: req.ObjectKind, ObjectID: req.ObjectID, Stars: req.Stars, Comment: comment,
		CreatedAt: createdAt}, nil
}

// alertLow — тревога владельцу центра (CTR-ANL-010) во внутренний канал уведомлений; без текста автора в логах.
func (s *Service) alertLow(ctx context.Context, tenant, ratingID int64, stars int, title, comment string) {
	if s.notify == nil {
		return
	}
	owners, err := s.repo.OwnerAccounts(ctx, tenant)
	if err != nil {
		slog.ErrorContext(ctx, "feedback: owners for low rating", "center_id", tenant, "err", err)
		return
	}
	cid := tenant
	for _, acc := range owners {
		_, err := s.notify.Notify(ctx, notify.Request{
			EventKey: "rating_low:" + strconv.FormatInt(ratingID, 10) + ":" + strconv.FormatInt(acc, 10), AccountID: acc, CenterID: &cid,
			Channel: "log", Template: "rating.low", Data: map[string]string{"stars": strconv.Itoa(stars), "object": title, "comment": comment},
		})
		if err != nil {
			slog.ErrorContext(ctx, "feedback: low rating alert", "center_id", tenant, "rating_id", ratingID, "err", err)
		}
	}
}

// MyRatings — оценки автора по ученику (что уже оценено).
func (s *Service) MyRatings(ctx context.Context, role string, accountID, tenantID, studentID int64) ([]RatingDTO, error) {
	if _, err := s.studentCenter(ctx, role, accountID, tenantID, studentID); err != nil {
		return nil, err
	}
	rows, err := s.repo.AuthorRatings(ctx, accountID, studentID)
	if err != nil {
		return nil, err
	}
	out := make([]RatingDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, ratingToDTO(r))
	}
	return out, nil
}

// CenterRatings — оценки центра для владельца и администратора (администратор — по ученикам своего филиала, BR-038).
func (s *Service) CenterRatings(ctx context.Context, centerID int64, f RatingsQuery, p httpx.Page) (CenterRatingsListResponse, error) {
	total, avg, rows, err := s.repo.CenterRatings(ctx, centerID, access.BranchFilter(ctx), f.ObjectKind, f.LowOnly, p)
	if err != nil {
		return CenterRatingsListResponse{Items: []CenterRatingDTO{}, Page: p.Page, PageSize: p.PageSize}, err
	}
	out := CenterRatingsListResponse{Items: make([]CenterRatingDTO, 0, len(rows)), Total: total, Avg: avg, Page: p.Page, PageSize: p.PageSize}
	for _, r := range rows {
		out.Items = append(out.Items, centerRatingToDTO(r))
	}
	return out, nil
}

// TeacherSummary — средние оценки занятий, которые вёл преподаватель, и курсов его групп.
func (s *Service) TeacherSummary(ctx context.Context, centerID, staffID int64) (TeacherSummaryDTO, error) {
	lessons, err := s.repo.TeacherLessonsAvg(ctx, centerID, staffID)
	if err != nil {
		return TeacherSummaryDTO{Courses: []CourseRatingDTO{}}, err
	}
	courses, err := s.repo.TeacherCoursesAvg(ctx, centerID, staffID)
	if err != nil {
		return TeacherSummaryDTO{Lessons: avgToDTO(lessons), Courses: []CourseRatingDTO{}}, err
	}
	out := TeacherSummaryDTO{Lessons: avgToDTO(lessons), Courses: make([]CourseRatingDTO, 0, len(courses))}
	for _, c := range courses {
		out.Courses = append(out.Courses, courseRatingToDTO(c))
	}
	return out, nil
}
