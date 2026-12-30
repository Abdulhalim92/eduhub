package achievements

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Service считает и отдаёт достижения.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
}

// NewService создаёт сервис достижений.
func NewService(repo *Repository, guardians Guardians) *Service {
	return &Service{repo: repo, guardians: guardians}
}

// monthBounds — границы месяца по Asia/Dushanbe: [начало месяца, начало следующего).
func monthBounds(period string) (time.Time, time.Time, error) {
	start, err := time.ParseInLocation("2006-01", period, clock.Dushanbe())
	if err != nil {
		return time.Time{}, time.Time{}, apierr.Field("Период — ГГГГ-ММ", "period", "ГГГГ-ММ")
	}
	return start, start.AddDate(0, 1, 0), nil
}

// PreviousPeriod — прошлый месяц относительно now по Asia/Dushanbe.
func PreviousPeriod(now time.Time) string {
	t := now.In(clock.Dushanbe())
	return time.Date(t.Year(), t.Month(), 1, 0, 0, 0, 0, clock.Dushanbe()).AddDate(0, -1, 0).Format("2006-01")
}

// ComputeCenter считает достижения всех групп центра за период; возвращает число новых достижений.
// Повторный расчёт ничего не дублирует.
func (s *Service) ComputeCenter(ctx context.Context, centerID int64, period string) (int, error) {
	from, to, err := monthBounds(period)
	if err != nil {
		return 0, err
	}
	groups, err := s.repo.GroupIDs(ctx, centerID)
	if err != nil {
		return 0, err
	}
	total := 0
	for _, gid := range groups {
		if err := ctx.Err(); err != nil {
			return total, err
		}
		n, err := s.computeGroup(ctx, centerID, gid, period, from, to)
		if err != nil {
			return total, err
		}
		total += n
	}
	return total, nil
}

// ComputeMonthlyAchievements — плановая задача: прошлый месяц для центра (вызывает воркер на каждом прогоне).
func (s *Service) ComputeMonthlyAchievements(ctx context.Context, centerID int64, now time.Time) (int, error) {
	return s.ComputeCenter(ctx, centerID, PreviousPeriod(now))
}

func (s *Service) computeGroup(ctx context.Context, centerID, gid int64, period string, from, to time.Time) (int, error) {
	created := 0
	for _, k := range kinds {
		rows, err := s.repo.Scores(ctx, k.kind, gid, from, to)
		if err != nil {
			return created, err
		}
		for _, r := range winners(rows, k.best, k.kind == KindBestHomework) {
			n, err := s.repo.Insert(ctx, centerID, gid, r.StudentID, k.kind, period, r.Value)
			if err != nil {
				return created, err
			}
			created += n
		}
	}
	return created, nil
}

// winners — все с лучшим значением (best) или все строки; requirePositive — лучший результат должен быть > 0.
func winners(rows []scoreRow, best, requirePositive bool) []scoreRow {
	if len(rows) == 0 || !best {
		return rows
	}
	top := rows[0].Value
	for _, r := range rows[1:] {
		top = max(top, r.Value)
	}
	if requirePositive && top <= 0 {
		return nil
	}
	out := []scoreRow{}
	for _, r := range rows {
		if r.Value == top {
			out = append(out, r)
		}
	}
	return out
}

func achievementsToDTO(rows []achievementRow, err error) ([]AchievementDTO, error) {
	if err != nil {
		return nil, err
	}
	out := make([]AchievementDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, achievementToDTO(r))
	}
	return out, nil
}

// StudentAchievements — достижения ученика центра.
func (s *Service) StudentAchievements(ctx context.Context, tenantID, studentID int64) ([]AchievementDTO, error) {
	return achievementsToDTO(s.repo.StudentAchievements(ctx, tenantID, studentID))
}

// ChildAchievements — достижения ребёнка для родителя с активной опекой; чужой ребёнок — 404.
func (s *Service) ChildAchievements(ctx context.Context, accountID, studentID int64) ([]AchievementDTO, error) {
	tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
	if err != nil {
		return nil, err
	}
	if !found {
		return nil, apierr.NotFound("Ребёнок не найден")
	}
	return s.StudentAchievements(ctx, tenant, studentID)
}

// GroupAchievements — достижения группы преподавателя за период (пустой период — все); чужая группа — 404.
func (s *Service) GroupAchievements(ctx context.Context, centerID, staffID, groupID int64, period string) ([]AchievementDTO, error) {
	ok, err := s.repo.TeacherGroupExists(ctx, centerID, staffID, groupID)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, apierr.NotFound("Группа не найдена")
	}
	if period != "" {
		if _, _, err := monthBounds(period); err != nil {
			return nil, err
		}
	}
	return achievementsToDTO(s.repo.GroupAchievements(ctx, groupID, period))
}
