package student

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// Schedule — расписание группы (реализуется journal.Service), чтобы не дублировать гибридную логику слотов.
type Schedule interface {
	LessonsRange(ctx context.Context, centerID, groupID int64, from, to string) (journal.LessonsRangeResponse, error)
}

// TestGrader — сдача и автооценка теста (реализуется journal.Service), единый источник грейда.
type TestGrader interface {
	SubmitTest(ctx context.Context, centerID, testID int64, req journal.SubmitRequest) (journal.SubmitResult, error)
}

// Billing — долг и оплата месяца баллами (реализуется cashier.Service). Самообслуживание ученика/
// родителя (этап 4.4): касса — единый источник правил оплаты баллами (CTR-FIN-030).
type Billing interface {
	ListStudentCharges(ctx context.Context, centerID, studentID int64) ([]cashier.ChargeDTO, error)
	PayWithPoints(ctx context.Context, actor audit.Actor, centerID int64, req cashier.PayPointsRequest, idemKey string) (cashier.PaymentDTO, error)
}

// Service реализует кабинет ученика.
type Service struct {
	repo     *Repository
	schedule Schedule
	grader   TestGrader
	billing  Billing
}

// NewService создаёт сервис кабинета ученика.
func NewService(repo *Repository, schedule Schedule, grader TestGrader, billing Billing) *Service {
	return &Service{repo: repo, schedule: schedule, grader: grader, billing: billing}
}

// PayPointsRequest — тело самостоятельной оплаты месяца баллами (ученик/родитель).
type PayPointsRequest struct {
	GroupID int64  `json:"groupId"`
	Period  string `json:"period"`
	Points  int    `json:"points"`
}

// ChargesFor возвращает начисления ученика (долг по месяцам) — для самообслуживания (этап 4.4).
func (s *Service) ChargesFor(ctx context.Context, studentID, tenantID int64) ([]cashier.ChargeDTO, error) {
	if _, err := s.ctxStudent(ctx, studentID, tenantID); err != nil {
		return nil, err
	}
	return s.billing.ListStudentCharges(ctx, tenantID, studentID)
}

// PayWithPoints оплачивает месяц ученика его баллами от имени actor (сам ученик или родитель, этап
// 4.4). studentID задаётся сервером из токена/связи опеки — тело запроса его не несёт (защита от
// оплаты чужого месяца). Правила оплаты баллами — в кассе (CTR-FIN-030).
func (s *Service) PayWithPoints(ctx context.Context, actor audit.Actor, studentID, tenantID int64, req PayPointsRequest, idemKey string) (cashier.PaymentDTO, error) {
	if _, err := s.ctxStudent(ctx, studentID, tenantID); err != nil {
		return cashier.PaymentDTO{}, err
	}
	return s.billing.PayWithPoints(ctx, actor, tenantID, cashier.PayPointsRequest{
		StudentID: studentID, GroupID: req.GroupID, Period: req.Period, Points: req.Points,
	}, idemKey)
}

// ctxStudent читает ученика и проверяет доступ (активен, принадлежит центру токена).
func (s *Service) ctxStudent(ctx context.Context, studentID, tenantID int64) (*StudentContext, error) {
	st, ok, err := s.repo.Student(ctx, studentID, tenantID)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, apierr.NotFound("Ученик не найден")
	}
	if st.Status == "blocked" {
		return nil, apierr.New(apierr.CodeForbidden, "Доступ закрыт. Обратитесь к центру")
	}
	return st, nil
}

// ScheduleFor возвращает расписание ученика за период.
func (s *Service) ScheduleFor(ctx context.Context, studentID, tenantID int64, from, to string) (ScheduleResponse, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return ScheduleResponse{}, err
	}
	var resp ScheduleResponse
	if st.GroupID == nil {
		return resp, nil // ученик не прикреплён к группе
	}
	if g, ok, err := s.repo.Group(ctx, *st.GroupID); err != nil {
		return ScheduleResponse{}, err
	} else if ok {
		resp.Group = &GroupSummary{
			ID: g.ID, Name: g.Name, Course: g.Course, CourseID: g.CourseID, CourseTitle: g.CourseTitle, Branch: g.Branch, Schedule: g.Days,
			StartTime: g.StartTime, DurationMin: g.DurationMin, Teacher: g.Teacher,
		}
	}
	lessons, err := s.schedule.LessonsRange(ctx, tenantID, *st.GroupID, from, to)
	if err != nil {
		return ScheduleResponse{}, err
	}
	var ids []int64
	for _, sl := range lessons.Slots {
		if sl.LessonID != nil {
			ids = append(ids, *sl.LessonID)
		}
	}
	marks, err := s.repo.AttendanceStatuses(ctx, studentID, ids)
	if err != nil {
		return ScheduleResponse{}, err
	}
	topics, err := s.repo.StartedLessonTopics(ctx, ids)
	if err != nil {
		return ScheduleResponse{}, err
	}
	today := time.Now().In(clock.Dushanbe()).Format("2006-01-02")
	resp.Lessons = LessonsRange{GroupID: lessons.GroupID, From: lessons.From, To: lessons.To, Slots: make([]ScheduleSlot, 0, len(lessons.Slots))}
	for _, sl := range lessons.Slots {
		item := ScheduleSlot{LessonSlot: sl}
		if sl.LessonID != nil {
			if t, ok := topics[*sl.LessonID]; ok {
				item.Topic = &t
			}
		}
		if sl.LessonID != nil && sl.Date <= today {
			if status, ok := marks[*sl.LessonID]; ok {
				item.Attendance = &status
			}
		}
		resp.Lessons.Slots = append(resp.Lessons.Slots, item)
	}
	return resp, nil
}

// Materials возвращает программу курса группы ученика (без скачивания файлов).
func (s *Service) Materials(ctx context.Context, studentID, tenantID int64) (MaterialsResponse, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return MaterialsResponse{}, err
	}
	if st.GroupID == nil {
		return MaterialsResponse{Program: emptyProgram()}, nil
	}
	g, ok, err := s.repo.Group(ctx, *st.GroupID)
	if err != nil {
		return MaterialsResponse{}, err
	}
	if !ok {
		return MaterialsResponse{Program: emptyProgram()}, nil
	}
	if g.CourseID != nil { // прикреплённый курс группы (BR-042)
		content, found, err := s.repo.CourseContentByID(ctx, tenantID, *g.CourseID)
		if err != nil {
			return MaterialsResponse{}, err
		}
		if found {
			return MaterialsResponse{Course: g.CourseTitle, Program: content}, nil
		}
		return MaterialsResponse{Course: g.CourseTitle, Program: emptyProgram()}, nil
	}
	// Группа без прикреплённого курса: прежнее сопоставление по названию (до выбора курса).
	content, found, err := s.repo.CourseContent(ctx, tenantID, g.Course)
	if err != nil {
		return MaterialsResponse{}, err
	}
	if !found {
		return MaterialsResponse{Course: g.Course, Program: emptyProgram()}, nil
	}
	return MaterialsResponse{Course: g.Course, Program: content}, nil
}

// Points возвращает баланс баллов и историю достижений.
func (s *Service) Points(ctx context.Context, studentID, tenantID int64) (PointsResponse, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return PointsResponse{}, err
	}
	rows, err := s.repo.Achievements(ctx, studentID)
	if err != nil {
		return PointsResponse{}, err
	}
	out := PointsResponse{Balance: st.Coin, Achievements: make([]AchievementDTO, 0, len(rows))}
	for _, a := range rows {
		out.Achievements = append(out.Achievements, AchievementDTO(a))
	}
	return out, nil
}

// Finance возвращает остаток оплаченных уроков, баллы и архив чеков ученика.
func (s *Service) Finance(ctx context.Context, studentID, tenantID int64) (FinanceResponse, error) {
	st, err := s.ctxStudent(ctx, studentID, tenantID)
	if err != nil {
		return FinanceResponse{}, err
	}
	paid, err := s.repo.LessonsPaid(ctx, studentID, st.GroupID)
	if err != nil {
		return FinanceResponse{}, err
	}
	rows, err := s.repo.Receipts(ctx, studentID)
	if err != nil {
		return FinanceResponse{}, err
	}
	out := FinanceResponse{Coin: st.Coin, LessonsPaid: paid, Receipts: make([]ReceiptDTO, 0, len(rows))}
	for i := range rows {
		r := rows[i]
		out.Receipts = append(out.Receipts, ReceiptDTO{
			ID: r.ID, ReceiptNo: r.ReceiptNo, Purpose: r.Purpose,
			Amount: money.Somoni(r.AmountDiram), Discount: money.Somoni(r.DiscountDiram), Final: money.Somoni(r.FinalDiram),
			Method: r.Method, Lessons: r.Lessons, Status: r.Status, CreatedAt: r.CreatedAt, RefundedAt: r.RefundedAt,
		})
	}
	return out, nil
}

func emptyProgram() []byte { return []byte(`{"modules":[]}`) }
