package stories

import (
	"context"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// LessonAuthorizer — доступ преподавателя к занятию (реализует journal.Service).
type LessonAuthorizer interface {
	AuthorizeTeacherLesson(ctx context.Context, tx *gorm.DB, centerID, staffID, lessonID int64, lock bool) (*journal.Lesson, error)
}

// Service — истории урока.
type Service struct {
	repo    *Repository
	lessons LessonAuthorizer
	clock   func() time.Time
}

// NewService создаёт сервис историй.
func NewService(repo *Repository, lessons LessonAuthorizer) *Service {
	return &Service{repo: repo, lessons: lessons, clock: time.Now}
}

// PutStory публикует или правит историю занятия (одна на занятие). Только преподаватель группы или замены
// и только в окне отметок: с «Начать урок» до часа после «Закончить урок» (BR-046).
func (s *Service) PutStory(ctx context.Context, centerID, staffID, lessonID int64, text string) (StoryDTO, error) {
	text = strings.TrimSpace(text)
	if text == "" || utf8.RuneCountInString(text) > maxTextRunes {
		return StoryDTO{}, apierr.Field("Текст истории — от 1 до 2000 знаков", "text", "От 1 до 2000 знаков")
	}
	var id int64
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		l, err := s.lessons.AuthorizeTeacherLesson(ctx, tx, centerID, staffID, lessonID, true)
		if err != nil {
			return err
		}
		if open, _ := journal.MarksWindow(*l, s.clock()); !open {
			if l.StartedAt == nil {
				return apierr.Conflict("Сначала начните урок")
			}
			return apierr.Conflict("Окно урока закрыто: историю больше нельзя изменить")
		}
		id, err = s.repo.Upsert(ctx, tx, centerID, l.ID, l.GroupID, staffID, text)
		return err
	})
	if err != nil {
		return StoryDTO{}, err
	}
	return s.one(ctx, id, 0)
}

// TeacherStory — история занятия для преподавателя; не опубликована — 404.
func (s *Service) TeacherStory(ctx context.Context, centerID, staffID, lessonID int64) (StoryDTO, error) {
	if _, err := s.lessons.AuthorizeTeacherLesson(ctx, s.repo.DB(), centerID, staffID, lessonID, false); err != nil {
		return StoryDTO{}, err
	}
	id, found, err := s.repo.IDByLesson(ctx, centerID, lessonID)
	if err != nil {
		return StoryDTO{}, err
	}
	if !found {
		return StoryDTO{}, apierr.NotFound("История урока не опубликована")
	}
	return s.one(ctx, id, 0)
}

// List — лента историй группы ученика со своим входом.
func (s *Service) List(ctx context.Context, tenantID, studentID, accountID int64, p httpx.Page) (StoriesListResponse, error) {
	groupID, found, err := s.repo.StudentGroup(ctx, tenantID, studentID)
	if err != nil {
		return StoriesListResponse{}, err
	}
	if !found {
		return StoriesListResponse{}, apierr.NotFound("Ученик не найден")
	}
	return s.groupPage(ctx, tenantID, groupID, accountID, p)
}

// ListForChild — лента историй группы ребёнка для родителя (по активной опеке); чужой ребёнок — 404.
func (s *Service) ListForChild(ctx context.Context, accountID, studentID int64, p httpx.Page) (StoriesListResponse, error) {
	centerID, groupID, found, err := s.repo.ChildGroup(ctx, accountID, studentID)
	if err != nil {
		return StoriesListResponse{}, err
	}
	if !found {
		return StoriesListResponse{}, apierr.NotFound("Ребёнок не найден")
	}
	return s.groupPage(ctx, centerID, groupID, accountID, p)
}

func (s *Service) groupPage(ctx context.Context, centerID int64, groupID *int64, accountID int64, p httpx.Page) (StoriesListResponse, error) {
	out := StoriesListResponse{Items: []StoryDTO{}, Page: p.Page, PageSize: p.PageSize}
	if groupID == nil {
		return out, nil
	}
	ids, total, err := s.repo.GroupPage(ctx, centerID, *groupID, p.Offset(), p.PageSize)
	if err != nil {
		return StoriesListResponse{}, err
	}
	items, err := s.load(ctx, ids, accountID)
	if err != nil {
		return StoriesListResponse{}, err
	}
	out.Items, out.Total = items, total
	return out, nil
}

// React ставит или меняет реакцию (одна на человека, Q-048). role — auth.RoleStudent (ученик со своим входом:
// tenantID и studentID из токена) или auth.RoleParent (по активной опеке над учеником группы).
func (s *Service) React(ctx context.Context, role string, accountID, tenantID, studentID, storyID int64, reaction string) (StoryDTO, error) {
	if !slices.Contains(Reactions, reaction) {
		return StoryDTO{}, apierr.Field("Реакция: like, love, clap, smile или wow", "reaction", "Неизвестная реакция")
	}
	if err := s.authorizeViewer(ctx, role, accountID, tenantID, studentID, storyID); err != nil {
		return StoryDTO{}, err
	}
	if err := s.repo.SetReaction(ctx, storyID, accountID, reaction); err != nil {
		return StoryDTO{}, err
	}
	return s.one(ctx, storyID, accountID)
}

// Unreact снимает реакцию; повторное снятие — не ошибка.
func (s *Service) Unreact(ctx context.Context, role string, accountID, tenantID, studentID, storyID int64) (StoryDTO, error) {
	if err := s.authorizeViewer(ctx, role, accountID, tenantID, studentID, storyID); err != nil {
		return StoryDTO{}, err
	}
	if err := s.repo.DeleteReaction(ctx, storyID, accountID); err != nil {
		return StoryDTO{}, err
	}
	return s.one(ctx, storyID, accountID)
}

// authorizeViewer — история видна ученику её группы и родителю такого ученика; иначе 404 (не раскрываем
// существование чужой истории).
func (s *Service) authorizeViewer(ctx context.Context, role string, accountID, tenantID, studentID, storyID int64) error {
	notFound := apierr.NotFound("История не найдена")
	st, found, err := s.repo.Place(ctx, storyID)
	if err != nil {
		return err
	}
	if !found {
		return notFound
	}
	var ok bool
	switch role {
	case auth.RoleStudent:
		if tenantID != st.CenterID {
			return notFound
		}
		ok, err = s.repo.StudentInGroup(ctx, studentID, st.CenterID, st.GroupID)
	case auth.RoleParent:
		ok, err = s.repo.GuardianOfGroup(ctx, accountID, st.CenterID, st.GroupID)
	}
	if err != nil {
		return err
	}
	if !ok {
		return notFound
	}
	return nil
}

func (s *Service) one(ctx context.Context, id, accountID int64) (StoryDTO, error) {
	items, err := s.load(ctx, []int64{id}, accountID)
	if err != nil {
		return StoryDTO{}, err
	}
	if len(items) == 0 {
		return StoryDTO{}, apierr.NotFound("История не найдена")
	}
	return items[0], nil
}

// load собирает истории с реакциями в порядке ids.
func (s *Service) load(ctx context.Context, ids []int64, accountID int64) ([]StoryDTO, error) {
	if len(ids) == 0 {
		return []StoryDTO{}, nil
	}
	rows, err := s.repo.Stories(ctx, ids)
	if err != nil {
		return nil, err
	}
	counts, err := s.repo.ReactionCounts(ctx, ids)
	if err != nil {
		return nil, err
	}
	mine := map[int64]string{}
	if accountID != 0 {
		if mine, err = s.repo.MyReactions(ctx, ids, accountID); err != nil {
			return nil, err
		}
	}
	byID := make(map[int64]StoryDTO, len(rows))
	for _, r := range rows {
		byID[r.ID] = storyToDTO(r, mine[r.ID])
	}
	for _, c := range counts {
		if d, ok := byID[c.StoryID]; ok {
			d.Reactions[c.Reaction] = c.N
		}
	}
	out := make([]StoryDTO, 0, len(ids))
	for _, id := range ids {
		if d, ok := byID[id]; ok {
			out = append(out, d)
		}
	}
	return out, nil
}
