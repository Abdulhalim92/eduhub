package cashier

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// UpsertSchemeRequest — тело схемы зарплаты преподавателя.
type UpsertSchemeRequest struct {
	TeacherID   int64       `json:"teacherId"`
	GroupID     *int64      `json:"groupId"`
	Type        string      `json:"type"`
	Rate        money.Diram `json:"rate"`
	Percent     int         `json:"percent"`
	LessonPrice money.Diram `json:"lessonPrice"`
}

var schemeTypes = map[string]bool{SchemeFixed: true, SchemePerHead: true, SchemeRevShare: true}

// UpsertScheme задаёт схему расчёта зарплаты (по умолчанию или для конкретной группы).
func (s *Service) UpsertScheme(ctx context.Context, actor audit.Actor, centerID int64, req UpsertSchemeRequest) (SchemeDTO, error) {
	if !schemeTypes[req.Type] {
		return SchemeDTO{}, apierr.Field("Выберите тип схемы", "type", "fixed | perhead | revshare")
	}
	if req.Rate < 0 || req.LessonPrice < 0 {
		return SchemeDTO{}, apierr.Field("Суммы не могут быть отрицательными", "rate", "Минимум 0")
	}
	if req.Type == SchemeRevShare && (req.Percent < 1 || req.Percent > 100) {
		return SchemeDTO{}, apierr.Field("Процент revshare — от 1 до 100", "percent", "1..100")
	}
	var out SchemeDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if ok, err := s.repo.TeacherExists(ctx, tx, centerID, req.TeacherID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Преподаватель не найден в этом центре", "teacherId", "Неизвестный преподаватель")
		}
		if req.GroupID != nil {
			if ok, err := s.repo.GroupInCenter(ctx, tx, centerID, *req.GroupID); err != nil {
				return err
			} else if !ok {
				return apierr.Field("Группа не найдена в этом центре", "groupId", "Неизвестная группа")
			}
		}
		now := time.Now().UTC()
		sc := &SalaryScheme{
			CenterID: centerID, TeacherID: req.TeacherID, GroupID: req.GroupID, Type: req.Type,
			RateDiram: req.Rate, Percent: req.Percent, LessonPriceDiram: req.LessonPrice,
			CreatedAt: now, UpdatedAt: now,
		}
		if err := s.repo.UpsertScheme(ctx, tx, sc); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "salary.scheme_updated", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After: map[string]any{"teacher": req.TeacherID, "group": req.GroupID, "type": req.Type,
				"rate": req.Rate.Somoni(), "percent": req.Percent, "lessonPrice": req.LessonPrice.Somoni()},
			Reason: "Схема зарплаты изменена",
		}); err != nil {
			return err
		}
		out = schemeToDTO(sc)
		return nil
	})
	return out, err
}

// ListSchemes возвращает схемы центра (опционально одного преподавателя).
func (s *Service) ListSchemes(ctx context.Context, centerID, teacherID int64) ([]SchemeDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	schemes, err := s.repo.Schemes(ctx, centerID, teacherID)
	if err != nil {
		return nil, err
	}
	out := make([]SchemeDTO, 0, len(schemes))
	for i := range schemes {
		out = append(out, schemeToDTO(&schemes[i]))
	}
	return out, nil
}

// ListAccruals возвращает ведомость начислений (фильтры: преподаватель, период дат ГГГГ-ММ-ДД).
func (s *Service) ListAccruals(ctx context.Context, centerID, teacherID int64, fromStr, toStr string) ([]AccrualDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	var from, to *time.Time
	if fromStr != "" {
		v, err := time.Parse("2006-01-02", fromStr)
		if err != nil {
			return nil, apierr.Field("Некорректная дата from", "from", "Формат ГГГГ-ММ-ДД")
		}
		from = &v
	}
	if toStr != "" {
		v, err := time.Parse("2006-01-02", toStr)
		if err != nil {
			return nil, apierr.Field("Некорректная дата to", "to", "Формат ГГГГ-ММ-ДД")
		}
		end := v.Add(24*time.Hour - time.Nanosecond)
		to = &end
	}
	accruals, err := s.repo.Accruals(ctx, centerID, adminScope(teacherID), from, to)
	if err != nil {
		return nil, err
	}
	out := make([]AccrualDTO, 0, len(accruals))
	for i := range accruals {
		out = append(out, accrualToDTO(&accruals[i]))
	}
	return out, nil
}

// CreateSalaryEntryRequest — тело ручной записи зарплаты. Сумма — в сомони.
type CreateSalaryEntryRequest struct {
	TeacherID int64       `json:"teacherId"`
	Kind      string      `json:"kind"`
	Amount    money.Diram `json:"amount"`
	Period    string      `json:"period"` // YYYY-MM
	Reason    string      `json:"reason"`
}

// CreateSalaryEntry вносит ручную запись зарплаты (аванс/штраф/премия) с обязательной причиной
// (CTR-PAY-030, крит.1). Пишет в журнал центра.
func (s *Service) CreateSalaryEntry(ctx context.Context, actor audit.Actor, centerID int64, req CreateSalaryEntryRequest) (SalaryEntryDTO, error) {
	if !salaryEntryKinds[req.Kind] {
		return SalaryEntryDTO{}, apierr.Field("Выберите вид записи", "kind", "advance | fine | bonus")
	}
	if strings.TrimSpace(req.Reason) == "" {
		return SalaryEntryDTO{}, apierr.Field("Укажите причину записи", "reason", "Причина обязательна")
	}
	if req.Amount < money.FromSomoni(1) {
		return SalaryEntryDTO{}, apierr.Field("Сумма — минимум 1 сомони", "amount", "Минимум 1")
	}
	month, err := parsePeriod(req.Period)
	if err != nil {
		return SalaryEntryDTO{}, err
	}
	var out SalaryEntryDTO
	err = s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if ok, err := s.repo.TeacherExists(ctx, tx, centerID, req.TeacherID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Преподаватель не найден в этом центре", "teacherId", "Неизвестный преподаватель")
		}
		e := &SalaryEntry{
			CenterID: centerID, TeacherID: req.TeacherID, Kind: req.Kind, AmountDiram: req.Amount,
			Reason: strings.TrimSpace(req.Reason), Period: month, CreatedBy: actor.Name, CreatedAt: time.Now().UTC(),
		}
		if err := s.repo.CreateEntry(ctx, tx, e); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "salary.entry_created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"teacher": req.TeacherID, "kind": req.Kind, "amount": req.Amount.Somoni(), "period": req.Period},
			Reason: e.Reason,
		}); err != nil {
			return err
		}
		out = salaryEntryToDTO(e)
		return nil
	})
	return out, err
}

// ListSalaryEntries возвращает ручные записи зарплаты центра (фильтры: преподаватель, месяц ГГГГ-ММ).
func (s *Service) ListSalaryEntries(ctx context.Context, centerID, teacherID int64, period string) ([]SalaryEntryDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	var pp *time.Time
	if period != "" {
		m, err := parsePeriod(period)
		if err != nil {
			return nil, err
		}
		pp = &m
	}
	entries, err := s.repo.Entries(ctx, centerID, adminScope(teacherID), pp)
	if err != nil {
		return nil, err
	}
	out := make([]SalaryEntryDTO, 0, len(entries))
	for i := range entries {
		out = append(out, salaryEntryToDTO(&entries[i]))
	}
	return out, nil
}

// PayoutRequest — тело отметки выплаты зарплаты за период.
type PayoutRequest struct {
	TeacherID int64  `json:"teacherId"`
	Period    string `json:"period"` // YYYY-MM
}

// MarkSalaryPayout отмечает выплату зарплаты преподавателю за период (CTR-PAY-030, крит.2): итог =
// начислено по схемам + премии − авансы − штрафы за месяц. Этот итог входит в зарплатные расходы центра
// (их считает отчёт о прибыли по начислению и ручным записям, CTR-FIN-080) — отдельного расхода выплата
// не создаёт, двойного счёта нет. Идемпотентна: повтор за тот же период отклоняется.
func (s *Service) MarkSalaryPayout(ctx context.Context, actor audit.Actor, centerID int64, req PayoutRequest) (SalaryPayoutDTO, error) {
	month, err := parsePeriod(req.Period)
	if err != nil {
		return SalaryPayoutDTO{}, err
	}
	var out SalaryPayoutDTO
	err = s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if ok, err := s.repo.TeacherExists(ctx, tx, centerID, req.TeacherID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Преподаватель не найден в этом центре", "teacherId", "Неизвестный преподаватель")
		}
		if exists, err := s.repo.PayoutExists(ctx, tx, centerID, req.TeacherID, month); err != nil {
			return err
		} else if exists {
			return apierr.Conflict("Выплата за этот период уже отмечена")
		}
		net, err := s.salaryNet(ctx, centerID, req.TeacherID, month)
		if err != nil {
			return err
		}
		if net <= 0 {
			return apierr.Field("К выплате нет суммы: итог за период не больше нуля", "period", "Нет суммы к выплате")
		}
		p := &SalaryPayout{
			CenterID: centerID, TeacherID: req.TeacherID, Period: month, AmountDiram: net,
			PaidBy: actor.Name, PaidAt: time.Now().UTC(),
		}
		if err := s.repo.CreatePayout(ctx, tx, p); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "salary.paid_out", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"teacher": req.TeacherID, "period": req.Period, "amount": net.Somoni()},
			Reason: "Выплата зарплаты за " + req.Period,
		}); err != nil {
			return err
		}
		out = salaryPayoutToDTO(p)
		return nil
	})
	return out, err
}

// ListSalaryPayouts возвращает отметки выплат центра (фильтры: преподаватель, месяц ГГГГ-ММ).
func (s *Service) ListSalaryPayouts(ctx context.Context, centerID, teacherID int64, period string) ([]SalaryPayoutDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	var pp *time.Time
	if period != "" {
		m, err := parsePeriod(period)
		if err != nil {
			return nil, err
		}
		pp = &m
	}
	payouts, err := s.repo.Payouts(ctx, centerID, adminScope(teacherID), pp)
	if err != nil {
		return nil, err
	}
	out := make([]SalaryPayoutDTO, 0, len(payouts))
	for i := range payouts {
		out = append(out, salaryPayoutToDTO(&payouts[i]))
	}
	return out, nil
}

// salaryMonthBounds возвращает границы месяца для сравнения с salary_accruals.at (TIMESTAMPTZ): начало —
// 1-е число 00:00 по бизнес-календарю Asia/Dushanbe, конец включительно — последняя наносекунда месяца.
// month — первое число месяца из parsePeriod (в DATE-хранение period не затрагивается).
func salaryMonthBounds(month time.Time) (start, endInclusive time.Time) {
	start = time.Date(month.Year(), month.Month(), 1, 0, 0, 0, 0, clock.Dushanbe())
	return start, start.AddDate(0, 1, 0).Add(-time.Nanosecond)
}

// salaryNet считает итог к выплате преподавателю за месяц: начислено по схемам + премии − авансы − штрафы.
func (s *Service) salaryNet(ctx context.Context, centerID, teacherID int64, month time.Time) (money.Diram, error) {
	start, endInclusive := salaryMonthBounds(month)
	accruals, err := s.repo.Accruals(ctx, centerID, OnlyTeacher(teacherID), &start, &endInclusive)
	if err != nil {
		return 0, err
	}
	var net money.Diram
	for i := range accruals {
		net += accruals[i].AmountDiram
	}
	entries, err := s.repo.Entries(ctx, centerID, OnlyTeacher(teacherID), &month)
	if err != nil {
		return 0, err
	}
	for i := range entries {
		switch entries[i].Kind {
		case SalaryBonus:
			net += entries[i].AmountDiram
		case SalaryAdvance, SalaryFine:
			net -= entries[i].AmountDiram
		}
	}
	return net, nil
}

// adminScope переводит необязательный параметр teacherId админских списков: не задан (0) — все преподаватели.
func adminScope(teacherID int64) TeacherScope {
	if teacherID == 0 {
		return AllTeachers()
	}
	return OnlyTeacher(teacherID)
}
