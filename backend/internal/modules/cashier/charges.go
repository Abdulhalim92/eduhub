package cashier

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// chargeOverdue сообщает, просрочено ли начисление: есть непогашенный остаток и наступило 1-е число
// месяца, следующего за периодом начисления (по бизнес-календарю Asia/Dushanbe, BR-029).
func chargeOverdue(period time.Time, outstanding money.Somoni) bool {
	if outstanding <= 0 {
		return false
	}
	tz := clock.Dushanbe()
	dueStart := time.Date(period.Year(), period.Month(), 1, 0, 0, 0, 0, tz).AddDate(0, 1, 0)
	return !time.Now().In(tz).Before(dueStart)
}

func chargeDTO(c *Charge) ChargeDTO {
	return chargeToDTO(c, chargeOverdue(c.Period, c.TotalDiram-c.PaidDiram))
}

// parsePeriod разбирает месяц YYYY-MM в первое число месяца (UTC-полночь — для хранения в DATE).
func parsePeriod(s string) (time.Time, error) {
	m, err := time.Parse("2006-01", s)
	if err != nil {
		return time.Time{}, apierr.Field("Период в формате ГГГГ-ММ", "period", "ГГГГ-ММ")
	}
	return m, nil
}

// GenerateMonthlyCharges создаёт начисления за период по активным ученикам с группой и ценой (>0)
// идемпотентно (повтор периода не дублирует). Временный триггер вместо планировщика. Возвращает число
// созданных начислений. Цена берётся текущая — у прошлых начислений сумма уже зафиксирована.
func (s *Service) GenerateMonthlyCharges(ctx context.Context, actor audit.Actor, centerID int64, period string) (int, error) {
	month, err := parsePeriod(period)
	if err != nil {
		return 0, err
	}
	created := 0
	err = s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		rows, err := s.repo.ActiveStudentsWithGroup(ctx, tx, centerID, access.BranchFilter(ctx))
		if err != nil {
			return err
		}
		for _, r := range rows {
			// Ручные скидки ученика снимают часть начисления отдельной строкой (CTR-FIN-100): база
			// сохраняется, к оплате — база минус скидки. Значение фиксируется в начислении (снимок).
			disc, err := s.computeDiscount(ctx, tx, centerID, r.StudentID, month, r.PriceDiram)
			if err != nil {
				return err
			}
			c := &Charge{
				CenterID: centerID, StudentID: r.StudentID, GroupID: r.GroupID, Period: month,
				BaseDiram: r.PriceDiram, DiscountDiram: disc, TotalDiram: r.PriceDiram - disc,
				Source: ChargeMonthly, CreatedAt: time.Now().UTC(),
			}
			ok, err := s.repo.MaterializeCharge(ctx, tx, c)
			if err != nil {
				return err
			}
			if ok {
				created++
			}
		}
		if created > 0 {
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "charge.monthly_run", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				After:  map[string]any{"period": period, "created": created},
				Reason: "Начисления за месяц",
			}); err != nil {
				return err
			}
		}
		return nil
	})
	return created, err
}

// CreateChargeRequest — тело ручного начисления. Сумма — в сомони.
type CreateChargeRequest struct {
	StudentID int64        `json:"studentId"`
	GroupID   int64        `json:"groupId"`
	Period    string       `json:"period"`
	Amount    money.Somoni `json:"amount"`
	Note      string       `json:"note"`
}

// CreateCharge вносит ручное начисление с заданной суммой (вступление в середине месяца и т.п.).
func (s *Service) CreateCharge(ctx context.Context, actor audit.Actor, centerID int64, req CreateChargeRequest) (ChargeDTO, error) {
	month, err := parsePeriod(req.Period)
	if err != nil {
		return ChargeDTO{}, err
	}
	if req.Amount < money.FromSomoni(1) {
		return ChargeDTO{}, apierr.Field("Сумма начисления — минимум 1 сомони", "amount", "Минимум 1")
	}
	var out ChargeDTO
	err = s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, access.BranchFilter(ctx), req.StudentID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		if ok, err := s.repo.GroupInCenter(ctx, tx, centerID, access.BranchFilter(ctx), req.GroupID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Группа не найдена в этом центре", "groupId", "Неизвестная группа")
		}
		c := &Charge{
			CenterID: centerID, StudentID: req.StudentID, GroupID: req.GroupID, Period: month,
			BaseDiram: req.Amount, TotalDiram: req.Amount, Source: ChargeManual, Note: req.Note, CreatedAt: time.Now().UTC(),
		}
		if err := s.repo.CreateCharge(ctx, tx, c); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "charge.created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After:  map[string]any{"charge": c.ID, "student": req.StudentID, "amount": req.Amount},
			Reason: "Создано начисление",
		}); err != nil {
			return err
		}
		out = chargeDTO(c)
		return nil
	})
	return out, err
}

// CorrectCharge меняет сумму начисления с обязательной причиной; пишет «было → стало» в аудит (BR-032).
func (s *Service) CorrectCharge(ctx context.Context, actor audit.Actor, centerID, chargeID int64, amount money.Somoni, reason string) (ChargeDTO, error) {
	if strings.TrimSpace(reason) == "" {
		return ChargeDTO{}, apierr.Field("Укажите причину корректировки", "reason", "Причина обязательна")
	}
	if amount < 0 {
		return ChargeDTO{}, apierr.Field("Сумма не может быть отрицательной", "amount", "Минимум 0")
	}
	var out ChargeDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		c, err := s.repo.FindCharge(ctx, tx, centerID, access.BranchFilter(ctx), chargeID)
		if err != nil {
			return err
		}
		was := c.TotalDiram
		c.TotalDiram = amount
		if err := s.repo.SaveCharge(ctx, tx, c); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "charge.corrected", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			Before: map[string]any{"total": was}, After: map[string]any{"charge": c.ID, "total": amount},
			Reason: reason,
		}); err != nil {
			return err
		}
		out = chargeDTO(c)
		return nil
	})
	return out, err
}

// TransferDebt переносит остаток долга ученика из группы fromGroupID в toGroupID (CTR-STU-010, BR-028):
// по каждому открытому месяцу остаток добавляется в связку новой группы (корректировкой «перевод»), у
// старого начисления остаток обнуляется (запись сохраняется). Закрытые месяцы не трогаются. Одна
// транзакция. Возвращает число перенесённых месяцев.
func (s *Service) TransferDebt(ctx context.Context, actor audit.Actor, centerID, studentID, fromGroupID, toGroupID int64) (int, error) {
	if fromGroupID == toGroupID {
		return 0, apierr.Field("Группы перевода должны отличаться", "toGroupId", "Другая группа")
	}
	transferred := 0
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if err := writable(center, "переносить долг"); err != nil {
			return err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, access.BranchFilter(ctx), studentID); err != nil {
			return err
		} else if !ok {
			return apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		for _, gid := range []int64{fromGroupID, toGroupID} {
			if ok, err := s.repo.GroupInCenter(ctx, tx, centerID, access.BranchFilter(ctx), gid); err != nil {
				return err
			} else if !ok {
				return apierr.Field("Группа не найдена в этом центре", "groupId", "Неизвестная группа")
			}
		}

		charges, err := s.repo.ChargesForStudentGroup(ctx, tx, centerID, studentID, fromGroupID)
		if err != nil {
			return err
		}
		for i := range charges {
			period := charges[i].Period
			from, _, err := s.repo.FindChargeForUpdate(ctx, tx, centerID, studentID, fromGroupID, period)
			if err != nil {
				return err
			}
			outstanding := from.TotalDiram - from.PaidDiram
			if outstanding <= 0 {
				continue // закрытый месяц не переносим
			}
			// В новую связку: к существующему начислению прибавляем остаток, иначе создаём.
			to, ok, err := s.repo.FindChargeForUpdate(ctx, tx, centerID, studentID, toGroupID, period)
			if err != nil {
				return err
			}
			if ok {
				to.TotalDiram += outstanding
				if err := s.repo.SaveCharge(ctx, tx, to); err != nil {
					return err
				}
			} else {
				to = &Charge{
					CenterID: centerID, StudentID: studentID, GroupID: toGroupID, Period: period,
					BaseDiram: outstanding, TotalDiram: outstanding, Source: ChargeManual,
					Note: "перевод из группы " + itoa(fromGroupID), CreatedAt: time.Now().UTC(),
				}
				if err := s.repo.CreateCharge(ctx, tx, to); err != nil {
					return err
				}
			}
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "charge.transferred_in", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				After:  map[string]any{"charge": to.ID, "student": studentID, "group": toGroupID, "amount": outstanding},
				Reason: "Перенос долга из группы " + itoa(fromGroupID),
			}); err != nil {
				return err
			}
			// У старого начисления остаток обнуляем (запись сохраняется).
			wasTotal := from.TotalDiram
			from.TotalDiram = from.PaidDiram
			if err := s.repo.SaveCharge(ctx, tx, from); err != nil {
				return err
			}
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "charge.transferred_out", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				Before: map[string]any{"total": wasTotal}, After: map[string]any{"charge": from.ID, "total": from.TotalDiram},
				Reason: "Перенос долга в группу " + itoa(toGroupID),
			}); err != nil {
				return err
			}
			transferred++
		}
		return nil
	})
	return transferred, err
}

// ListCharges возвращает начисления центра с опциональными фильтрами по ученику и месяцу.
func (s *Service) ListCharges(ctx context.Context, centerID, studentID int64, period string) ([]ChargeDTO, error) {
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
	charges, err := s.repo.Charges(ctx, centerID, access.BranchFilter(ctx), studentID, pp)
	if err != nil {
		return nil, err
	}
	sNames, err := s.repo.StudentNames(ctx, centerID)
	if err != nil {
		return nil, err
	}
	gNames, err := s.repo.GroupNames(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]ChargeDTO, 0, len(charges))
	for i := range charges {
		d := chargeDTO(&charges[i])
		d.StudentName = sNames[d.StudentID]
		d.GroupName = gNames[d.GroupID]
		out = append(out, d)
	}
	return out, nil
}

// ListStudentCharges — начисления ученика для самообслуживания: к каждому добавлены coinRate центра и
// maxPoints (сколько баллов можно применить сейчас, та же формула, что в PayWithPoints).
func (s *Service) ListStudentCharges(ctx context.Context, centerID, studentID int64) ([]ChargeDTO, error) {
	out, err := s.ListCharges(ctx, centerID, studentID, "")
	if err != nil {
		return nil, err
	}
	set, err := s.repo.Settings(ctx, s.db, centerID)
	if err != nil {
		return nil, err
	}
	if set == nil {
		set = defaultSettings(centerID)
	}
	balance, err := s.repo.ActivePointsBalance(ctx, s.db, centerID, studentID, time.Now().UTC())
	if err != nil {
		return nil, err
	}
	for i := range out {
		already, err := s.repo.PointsPaidForCharge(ctx, s.db, out[i].ID)
		if err != nil {
			return nil, err
		}
		mp := maxPointsFor(balance, set.CoinRate, out[i].Total, out[i].Paid, already)
		out[i].CoinRate = set.CoinRate
		out[i].MaxPoints = &mp
	}
	return out, nil
}
