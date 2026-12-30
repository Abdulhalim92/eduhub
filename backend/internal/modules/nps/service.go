package nps

import (
	"context"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// maxComment ограничивает длину комментария к оценке.
const maxComment = 500

// Service реализует оценку качества (LRN-PRN-040) и выдачу оценок директору (CTR-ANL-010).
type Service struct {
	repo  *Repository
	clock func() time.Time
}

// NewService создаёт сервис NPS.
func NewService(repo *Repository) *Service {
	return &Service{repo: repo, clock: func() time.Time { return time.Now().UTC() }}
}

// WithClock подменяет источник времени (нужен тестам границы месяца).
func (s *Service) WithClock(now func() time.Time) *Service {
	s.clock = now
	return s
}

// monthPeriodStart возвращает первое число месяца момента t по бизнес-календарю (Asia/Dushanbe).
func monthPeriodStart(t time.Time) time.Time {
	p, err := time.Parse("2006-01", clock.MonthPeriod(t))
	if err != nil {
		return monthStart(t)
	}
	return p
}

// Status возвращает состояние NPS ученика за текущий месяц.
func (s *Service) Status(ctx context.Context, studentID, tenantID int64) (StatusDTO, error) {
	_, ok, err := s.repo.Student(ctx, studentID, tenantID)
	if err != nil {
		return StatusDTO{}, err
	}
	if !ok {
		return StatusDTO{}, apierr.NotFound("Ученик не найден")
	}
	return s.status(ctx, tenantID, studentID)
}

// ChildStatus возвращает состояние NPS ребёнка для родителя (после проверки связи опеки).
func (s *Service) ChildStatus(ctx context.Context, accountID, studentID int64) (StatusDTO, error) {
	tenantID, ok, err := s.repo.GuardianTenant(ctx, accountID, studentID)
	if err != nil {
		return StatusDTO{}, err
	}
	if !ok {
		return StatusDTO{}, apierr.NotFound("Ребёнок не найден")
	}
	return s.status(ctx, tenantID, studentID)
}

func (s *Service) status(ctx context.Context, tenantID, studentID int64) (StatusDTO, error) {
	exists, err := s.repo.MonthlyExists(ctx, tenantID, studentID, monthPeriodStart(s.clock()))
	if err != nil {
		return StatusDTO{}, err
	}
	return StatusDTO{SubmittedThisMonth: exists}, nil
}

// SubmitSelf принимает оценку от ученика (о себе; studentID/tenantID из токена).
func (s *Service) SubmitSelf(ctx context.Context, studentID, tenantID int64, req SubmitRequest) (ResponseDTO, error) {
	st, ok, err := s.repo.Student(ctx, studentID, tenantID)
	if err != nil {
		return ResponseDTO{}, err
	}
	if !ok {
		return ResponseDTO{}, apierr.NotFound("Ученик не найден")
	}
	if st.Status == "blocked" {
		return ResponseDTO{}, apierr.New(apierr.CodeForbidden, "Доступ закрыт. Обратитесь к центру")
	}
	return s.submit(ctx, tenantID, studentID, st.AccountID, req)
}

// SubmitChild принимает оценку от родителя о ребёнке (после проверки связи опеки).
func (s *Service) SubmitChild(ctx context.Context, accountID, studentID int64, req SubmitRequest) (ResponseDTO, error) {
	tenantID, ok, err := s.repo.GuardianTenant(ctx, accountID, studentID)
	if err != nil {
		return ResponseDTO{}, err
	}
	if !ok {
		return ResponseDTO{}, apierr.NotFound("Ребёнок не найден")
	}
	rater := accountID
	return s.submit(ctx, tenantID, studentID, &rater, req)
}

func (s *Service) submit(ctx context.Context, tenantID, studentID int64, rater *int64, req SubmitRequest) (ResponseDTO, error) {
	kind := strings.TrimSpace(req.Kind)
	if !kinds[kind] {
		return ResponseDTO{}, apierr.Field("Некорректный тип опроса", "kind", "monthly | trial")
	}
	if req.Stars < 1 || req.Stars > 5 {
		return ResponseDTO{}, apierr.Field("Оценка должна быть от 1 до 5 звёзд", "stars", "1..5")
	}
	comment := strings.TrimSpace(req.Comment)
	if utf8.RuneCountInString(comment) > maxComment {
		return ResponseDTO{}, apierr.Field("Комментарий слишком длинный", "comment", "до 500 символов")
	}

	var period *time.Time
	if kind == KindMonthly {
		p := monthPeriodStart(s.clock())
		exists, err := s.repo.MonthlyExists(ctx, tenantID, studentID, p)
		if err != nil {
			return ResponseDTO{}, err
		}
		if exists {
			return ResponseDTO{}, apierr.Conflict("Оценка за этот месяц уже отправлена")
		}
		period = &p
	}

	resp := &Response{
		TenantID:       tenantID,
		StudentID:      studentID,
		RaterAccountID: rater,
		Kind:           kind,
		Period:         period,
		Stars:          req.Stars,
		Comment:        comment,
		Alert:          req.Stars <= alertThreshold,
		CreatedAt:      s.clock(),
	}
	if err := s.repo.Insert(ctx, resp); err != nil {
		return ResponseDTO{}, err
	}
	return toDTO(resp), nil
}

// List возвращает оценки центра и сводку для директора (CTR-ANL-010).
func (s *Service) List(ctx context.Context, centerID int64, kind, period string, alertOnly bool, page, pageSize int) (ListResponse, error) {
	if kind != "" && !kinds[kind] {
		return ListResponse{}, apierr.Field("Некорректный тип опроса", "kind", "monthly | trial")
	}
	periodDate, err := parsePeriod(period)
	if err != nil {
		return ListResponse{}, err
	}

	rows, total, err := s.repo.List(ctx, centerID, access.BranchFilter(ctx), kind, periodDate, alertOnly, pageSize, (page-1)*pageSize)
	if err != nil {
		return ListResponse{}, err
	}
	summary, err := s.summary(ctx, centerID, kind, periodDate)
	if err != nil {
		return ListResponse{}, err
	}

	items := make([]ResponseDTO, 0, len(rows))
	for i := range rows {
		items = append(items, rowToDTO(rows[i]))
	}
	return ListResponse{Items: items, Summary: summary, Total: total}, nil
}

func (s *Service) summary(ctx context.Context, centerID int64, kind string, period *time.Time) (SummaryDTO, error) {
	counts, err := s.repo.StarCounts(ctx, centerID, access.BranchFilter(ctx), kind, period)
	if err != nil {
		return SummaryDTO{}, err
	}
	var sum SummaryDTO
	var starsTotal int64
	for _, c := range counts {
		if c.Stars < 1 || c.Stars > 5 {
			continue
		}
		sum.Distribution[c.Stars-1] = int(c.N)
		sum.Count += int(c.N)
		starsTotal += int64(c.Stars) * c.N
		if c.Stars <= alertThreshold {
			sum.AlertCount += int(c.N)
		}
	}
	if sum.Count > 0 {
		sum.AvgStars = float64(starsTotal) / float64(sum.Count)
	}
	return sum, nil
}

// monthStart — первое число месяца даты (UTC; точный часовой пояс Asia/Dushanbe — уточнение A4/ADR 0018).
func monthStart(t time.Time) time.Time {
	t = t.UTC()
	return time.Date(t.Year(), t.Month(), 1, 0, 0, 0, 0, time.UTC)
}

// parsePeriod переводит фильтр "YYYY-MM" в первое число месяца; пустая строка — без фильтра.
func parsePeriod(period string) (*time.Time, error) {
	period = strings.TrimSpace(period)
	if period == "" {
		return nil, nil
	}
	p, err := time.Parse("2006-01", period)
	if err != nil {
		return nil, apierr.Field("Некорректный период", "period", "YYYY-MM")
	}
	d := monthStart(p)
	return &d, nil
}

func toDTO(r *Response) ResponseDTO {
	dto := ResponseDTO{
		ID: r.ID, StudentID: r.StudentID, Kind: r.Kind, Stars: r.Stars,
		Comment: r.Comment, Alert: r.Alert, CreatedAt: r.CreatedAt,
	}
	if r.Period != nil {
		p := r.Period.Format("2006-01")
		dto.Period = &p
	}
	return dto
}

func rowToDTO(r ResponseRow) ResponseDTO {
	dto := ResponseDTO{
		ID: r.ID, StudentID: r.StudentID, Student: r.Student, Kind: r.Kind,
		Stars: r.Stars, Comment: r.Comment, Alert: r.Alert, CreatedAt: r.CreatedAt,
	}
	if r.Period != nil {
		p := r.Period.Format("2006-01")
		dto.Period = &p
	}
	return dto
}
