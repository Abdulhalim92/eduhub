package cashier

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"github.com/line/eduhub-backend/pkg/secretbox"
	"gorm.io/gorm"
)

// mask — последние 4 значащих знака реквизитов (цифры и буквы).
func mask(s string) string {
	var r []rune
	for _, c := range s {
		if (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') {
			r = append(r, c)
		}
	}
	if len(r) <= 4 {
		return string(r)
	}
	return string(r[len(r)-4:])
}

// SetPayoutMethod сохраняет способ получения зарплаты преподавателя в центре (CTR-PAY-040). Реквизиты шифруются,
// снаружи только маска; в аудит попадает маска, а не номер (BR-054).
func (s *Service) SetPayoutMethod(ctx context.Context, actor audit.Actor, centerID, staffID int64, req PayoutMethodRequest) (PayoutMethodDTO, error) {
	req.Requisites = strings.TrimSpace(req.Requisites)
	if !payoutMethods[req.Method] {
		return PayoutMethodDTO{}, apierr.Field("Способ: карта, кошелёк, банковский перевод или наличные", "method", "card | wallet | bank | cash")
	}
	m := PayoutMethod{CenterID: centerID, StaffID: staffID, Method: req.Method, UpdatedAt: time.Now().UTC()}
	if req.Method != PayoutCash {
		if n := len([]rune(mask(req.Requisites))); n < 4 || len(req.Requisites) > 64 {
			return PayoutMethodDTO{}, apierr.Field("Укажите реквизиты: номер карты, кошелька или счёта", "requisites", "Не короче 4 знаков")
		}
		if len(s.secretKey) != 32 {
			return PayoutMethodDTO{}, apierr.New(apierr.CodeInternal, "Хранилище реквизитов недоступно")
		}
		enc, err := secretbox.Seal(s.secretKey, []byte(req.Requisites))
		if err != nil {
			return PayoutMethodDTO{}, apierr.New(apierr.CodeInternal, "Не удалось сохранить реквизиты")
		}
		m.RequisitesEnc, m.RequisitesMask = enc, mask(req.Requisites)
	}
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.repo.SavePayoutMethod(ctx, tx, &m); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "salary.payout_method.changed", EntityType: "center",
			EntityID: itoa(centerID), After: map[string]any{"staff": staffID, "method": m.Method, "mask": m.RequisitesMask}})
	})
	if err != nil {
		return PayoutMethodDTO{}, err
	}
	t := m.UpdatedAt
	return PayoutMethodDTO{Method: m.Method, Mask: m.RequisitesMask, UpdatedAt: &t}, nil
}

// MyPayoutMethod — способ получения преподавателя (маска); не указан — пустой способ.
func (s *Service) MyPayoutMethod(ctx context.Context, centerID, staffID int64) (PayoutMethodDTO, error) {
	m, err := s.repo.PayoutMethod(ctx, s.db, centerID, staffID)
	if err != nil || m == nil {
		return PayoutMethodDTO{}, err
	}
	t := m.UpdatedAt
	return PayoutMethodDTO{Method: m.Method, Mask: m.RequisitesMask, UpdatedAt: &t}, nil
}

// OwnerPayoutRequisites — полные реквизиты для владельца центра при выплате (BR-054); просмотр пишется в аудит
// без самих реквизитов.
func (s *Service) OwnerPayoutRequisites(ctx context.Context, actor audit.Actor, centerID, staffID int64) (PayoutRequisitesDTO, error) {
	if ok, err := s.repo.TeacherExists(ctx, s.db, centerID, staffID); err != nil {
		return PayoutRequisitesDTO{}, err
	} else if !ok {
		return PayoutRequisitesDTO{}, apierr.NotFound("Преподаватель не найден")
	}
	m, err := s.repo.PayoutMethod(ctx, s.db, centerID, staffID)
	if err != nil {
		return PayoutRequisitesDTO{}, err
	}
	if m == nil {
		return PayoutRequisitesDTO{}, nil
	}
	out := PayoutRequisitesDTO{Method: m.Method, Mask: m.RequisitesMask}
	if len(m.RequisitesEnc) > 0 {
		plain, err := secretbox.Open(s.secretKey, m.RequisitesEnc)
		if err != nil {
			return PayoutRequisitesDTO{}, apierr.New(apierr.CodeInternal, "Реквизиты недоступны")
		}
		out.Requisites = string(plain)
	}
	if err := s.audit.Log(ctx, s.db, audit.Event{Actor: actor, Action: "salary.requisites_viewed", EntityType: "center",
		EntityID: itoa(centerID), After: map[string]any{"staff": staffID, "mask": m.RequisitesMask}}); err != nil {
		return PayoutRequisitesDTO{}, err
	}
	return out, nil
}

// MarkSalaryPayout отмечает выплату зарплаты за месяц (CTR-PAY-030, CTR-PAY-040, BR-054): итог = начислено +
// премии − авансы − штрафы; выплат может быть несколько (Q-054), их сумма не больше итога. Безналичная выплата
// требует номера транзакции, наличная — расписки. Выплаты одного преподавателя сериализуются блокировкой строки
// штата; повтор с тем же Idempotency-Key возвращает прежнюю выплату. Отдельного расхода не создаётся — итог уже
// входит в зарплатные расходы отчёта о прибыли (CTR-FIN-080).
func (s *Service) MarkSalaryPayout(ctx context.Context, actor audit.Actor, centerID int64, req PayoutRequest, idemKey string) (SalaryPayoutDTO, error) {
	month, err := parsePeriod(req.Period)
	if err != nil {
		return SalaryPayoutDTO{}, err
	}
	fields := map[string]string{}
	if !payoutMethods[req.Method] {
		fields["method"] = "Способ: карта, кошелёк, банковский перевод или наличные"
	}
	req.TxNo, req.ReceiptNote = strings.TrimSpace(req.TxNo), strings.TrimSpace(req.ReceiptNote)
	if req.Method != PayoutCash && payoutMethods[req.Method] && req.TxNo == "" {
		fields["txNo"] = "Укажите номер транзакции выплаты"
	}
	if req.Method == PayoutCash && req.ReceiptNote == "" {
		fields["receiptNote"] = "Укажите расписку о получении наличных"
	}
	if req.Amount != nil && *req.Amount < money.FromSomoni(1) {
		fields["amount"] = "Сумма — минимум 1 сомони"
	}
	if len(fields) > 0 {
		return SalaryPayoutDTO{}, apierr.Validation("Проверьте данные выплаты", fields)
	}
	scope := "cashier.salary-payout:" + itoa(centerID) + ":" + itoa(req.TeacherID)
	return idempotency.Do(ctx, s.db, s.idem, scope, idemKey, func(tx *gorm.DB) (SalaryPayoutDTO, error) {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return SalaryPayoutDTO{}, err
		}
		if ok, err := s.repo.TeacherExists(ctx, tx, centerID, req.TeacherID); err != nil {
			return SalaryPayoutDTO{}, err
		} else if !ok {
			return SalaryPayoutDTO{}, apierr.Field("Преподаватель не найден в этом центре", "teacherId", "Неизвестный преподаватель")
		}
		if err := s.repo.LockStaff(ctx, tx, req.TeacherID); err != nil {
			return SalaryPayoutDTO{}, err
		}
		if req.ProofFileID != nil {
			if ok, err := s.repo.UploadedFileExists(ctx, tx, centerID, *req.ProofFileID); err != nil {
				return SalaryPayoutDTO{}, err
			} else if !ok {
				return SalaryPayoutDTO{}, apierr.Field("Файл подтверждения не найден", "proofFileId", "Загрузите файл заново")
			}
		}
		net, err := s.salaryNet(ctx, centerID, req.TeacherID, month)
		if err != nil {
			return SalaryPayoutDTO{}, err
		}
		if net <= 0 {
			return SalaryPayoutDTO{}, apierr.Field("К выплате нет суммы: итог за период не больше нуля", "period", "Нет суммы к выплате")
		}
		paid, err := s.repo.PaidTotal(ctx, tx, centerID, req.TeacherID, month)
		if err != nil {
			return SalaryPayoutDTO{}, err
		}
		remaining := net - paid
		if remaining <= 0 {
			return SalaryPayoutDTO{}, apierr.Conflict("Зарплата за этот период выплачена полностью")
		}
		amount := remaining
		if req.Amount != nil {
			if *req.Amount > remaining {
				return SalaryPayoutDTO{}, apierr.Field("Сумма больше остатка к выплате ("+remaining.String()+")", "amount", "Не больше остатка")
			}
			amount = *req.Amount
		}
		p := &SalaryPayout{CenterID: centerID, TeacherID: req.TeacherID, Period: month, AmountDiram: amount, PaidBy: actor.Name,
			PaidAt: time.Now().UTC(), Method: req.Method, TxNo: req.TxNo, ReceiptNote: req.ReceiptNote, ProofFileID: req.ProofFileID}
		if err := s.repo.CreatePayout(ctx, tx, p); err != nil {
			return SalaryPayoutDTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "salary.paid_out", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After: map[string]any{"teacher": req.TeacherID, "period": req.Period, "amount": amount, "net": net, "paidBefore": paid,
				"method": req.Method, "tx": req.TxNo},
			Reason: "Выплата зарплаты за " + req.Period,
		}); err != nil {
			return SalaryPayoutDTO{}, err
		}
		return salaryPayoutToDTO(p), nil
	})
}

func monthRange(fromStr, toStr string) ([]time.Time, error) {
	from, err := parsePeriod(fromStr)
	if err != nil {
		return nil, err
	}
	to, err := parsePeriod(toStr)
	if err != nil {
		return nil, err
	}
	if to.Before(from) || to.Sub(from) > 24*31*24*time.Hour {
		return nil, apierr.Field("Период — не больше 24 месяцев, начало не позже конца", "to", "Проверьте период")
	}
	var out []time.Time
	for m := from; !m.After(to); m = m.AddDate(0, 1, 0) {
		out = append(out, m)
	}
	return out, nil
}

// TeacherSalaryMonths — статусы месяцев зарплаты преподавателя за период (CTR-PAY-040): текущий месяц —
// «Начислено», прошедший без выплат — «К выплате», с частью — «Частично», полностью — «Выплачено».
func (s *Service) TeacherSalaryMonths(ctx context.Context, centerID, staffID int64, fromStr, toStr string) ([]SalaryMonthDTO, error) {
	months, err := monthRange(fromStr, toStr)
	if err != nil {
		return nil, err
	}
	now := time.Now().In(clock.Dushanbe())
	current := time.Date(now.Year(), now.Month(), 1, 0, 0, 0, 0, time.UTC)
	out := make([]SalaryMonthDTO, 0, len(months))
	for _, m := range months {
		net, err := s.salaryNet(ctx, centerID, staffID, m)
		if err != nil {
			return nil, err
		}
		paid, err := s.repo.PaidTotal(ctx, s.db, centerID, staffID, m)
		if err != nil {
			return nil, err
		}
		d := SalaryMonthDTO{Period: m.Format("2006-01"), Net: net, Paid: paid}
		last, err := s.repo.LastPayout(ctx, centerID, staffID, m)
		if err != nil {
			return nil, err
		}
		d.Method, d.LastPaidAt = last.Method, last.PaidAt
		switch {
		case net > 0 && paid >= net:
			d.Status = MonthPaid
		case paid > 0:
			d.Status = MonthPartial
		case !m.Before(current) || net <= 0:
			d.Status = MonthAccrued
		default:
			d.Status = MonthToPay
		}
		out = append(out, d)
	}
	return out, nil
}

// IncomeCertificate — справка о доходе преподавателя в центре за период (CTR-PAY-040, SYS-DOC-010).
func (s *Service) IncomeCertificate(ctx context.Context, centerID, staffID int64, fromStr, toStr string) (IncomeCertificateDTO, error) {
	months, err := s.TeacherSalaryMonths(ctx, centerID, staffID, fromStr, toStr)
	if err != nil {
		return IncomeCertificateDTO{}, err
	}
	out := IncomeCertificateDTO{From: fromStr, To: toStr, Months: months, IssuedAt: time.Now().UTC()}
	center, err := s.repo.Center(ctx, s.db, centerID)
	if err != nil {
		return IncomeCertificateDTO{}, err
	}
	out.CenterName = center.Name
	if out.TeacherName, err = s.repo.StaffName(ctx, centerID, staffID); err != nil {
		return IncomeCertificateDTO{}, err
	}
	for _, m := range months {
		out.TotalAccrued += m.Net
		out.TotalPaid += m.Paid
	}
	return out, nil
}
