package cashier

import (
	"context"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// ChargeRequest — тело приёма оплаты. Суммы — в сомони (контракт api.js), баллы — целые.
type ChargeRequest struct {
	StudentID    int64       `json:"studentId"`
	GroupID      *int64      `json:"groupId"`
	Purpose      string      `json:"purpose"`
	Amount       money.Diram `json:"amount"`
	Method       string      `json:"method"`
	Lessons      int         `json:"lessons"`
	DiscountCoin int         `json:"discountCoin"`
	CashierName  string      `json:"cashierName"`
	// p2p-реквизиты (CTR-FIN-060): заполняются при method == p2p.
	TxNo      string `json:"txNo"`
	CardLast4 string `json:"cardLast4"`
	P2PDate   string `json:"p2pDate"` // дата перевода, YYYY-MM-DD
	// Period (YYYY-MM, опционально): месяц, который покрывает платёж (CTR-FIN-020). Если задан, платёж
	// распределяется на начисление (ученик+группа+месяц); иначе — свободный платёж (прежнее поведение).
	Period string `json:"period"`
}

// isFourDigits сообщает, что строка — ровно 4 десятичные цифры (маска карты/кошелька для p2p).
func isFourDigits(s string) bool {
	if len(s) != 4 {
		return false
	}
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}

// Charge принимает оплату: считает скидку за баллы, печатает чек, начисляет оплаченные уроки,
// привязывает к открытой смене. Атомарно и идемпотентно по Idempotency-Key (money.md).
func (s *Service) Charge(ctx context.Context, actor audit.Actor, centerID int64, req ChargeRequest, idemKey string) (PaymentDTO, error) {
	if !payMethods[req.Method] {
		return PaymentDTO{}, apierr.Field("Выберите способ оплаты", "method", "cash | pos | card")
	}
	if req.Amount < money.FromSomoni(1) {
		return PaymentDTO{}, apierr.Field("Сумма оплаты — минимум 1 сомони", "amount", "Минимум 1")
	}
	if req.Lessons < 0 {
		return PaymentDTO{}, apierr.Field("Число уроков не может быть отрицательным", "lessons", "Минимум 0")
	}
	if req.DiscountCoin < 0 {
		return PaymentDTO{}, apierr.Field("Баллы для скидки не могут быть отрицательными", "discountCoin", "Минимум 0")
	}
	if req.Lessons > 0 && req.GroupID == nil {
		return PaymentDTO{}, apierr.Field("Для оплаты уроков укажите группу", "groupId", "Группа обязательна")
	}

	// p2p-реквизиты: номер транзакции, маска карты (ровно 4 цифры) и дата перевода (не в будущем).
	var p2pTxNo, p2pLast4 string
	var p2pPaidAt *time.Time
	if req.Method == MethodP2P {
		p2pTxNo = strings.TrimSpace(req.TxNo)
		if p2pTxNo == "" {
			return PaymentDTO{}, apierr.Field("Укажите номер транзакции перевода", "txNo", "Номер обязателен")
		}
		p2pLast4 = strings.TrimSpace(req.CardLast4)
		if !isFourDigits(p2pLast4) {
			return PaymentDTO{}, apierr.Field("Укажите последние 4 цифры карты или кошелька", "cardLast4", "Ровно 4 цифры")
		}
		d, err := time.Parse("2006-01-02", req.P2PDate)
		if err != nil {
			return PaymentDTO{}, apierr.Field("Дата перевода в формате ГГГГ-ММ-ДД", "p2pDate", "ГГГГ-ММ-ДД")
		}
		if d.After(time.Now().UTC()) {
			return PaymentDTO{}, apierr.Field("Дата перевода не может быть в будущем", "p2pDate", "Не позже сегодня")
		}
		p2pPaidAt = &d
	}

	// Привязка к месяцу (CTR-FIN-020): начисление ведётся на связку «ученик + группа».
	var allocPeriod *time.Time
	if req.Period != "" {
		if req.GroupID == nil {
			return PaymentDTO{}, apierr.Field("Для оплаты за месяц укажите группу", "groupId", "Группа обязательна")
		}
		m, err := time.Parse("2006-01", req.Period)
		if err != nil {
			return PaymentDTO{}, apierr.Field("Месяц оплаты в формате ГГГГ-ММ", "period", "ГГГГ-ММ")
		}
		allocPeriod = &m
	}

	return idempotency.Do(ctx, s.db, s.idem, "cashier.charge", idemKey, func(tx *gorm.DB) (PaymentDTO, error) {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return PaymentDTO{}, err
		}
		if err := writable(center, "принимать оплату"); err != nil {
			return PaymentDTO{}, err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, req.StudentID); err != nil {
			return PaymentDTO{}, err
		} else if !ok {
			return PaymentDTO{}, apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		if req.GroupID != nil {
			if ok, err := s.repo.GroupInCenter(ctx, tx, centerID, *req.GroupID); err != nil {
				return PaymentDTO{}, err
			} else if !ok {
				return PaymentDTO{}, apierr.Field("Группа не найдена в этом центре", "groupId", "Неизвестная группа")
			}
		}

		set, err := s.repo.Settings(ctx, tx, centerID)
		if err != nil {
			return PaymentDTO{}, err
		}
		if set == nil {
			set = defaultSettings(centerID)
		}

		// Скидка за баллы: не выше того, что даёт курс и остаток баллов, и не выше потолка процента.
		var discount money.Diram
		coinsSpent := 0
		if req.DiscountCoin > 0 {
			coin, err := s.repo.StudentCoinForUpdate(ctx, tx, req.StudentID)
			if err != nil {
				return PaymentDTO{}, err
			}
			if req.DiscountCoin > coin {
				return PaymentDTO{}, apierr.Field("Недостаточно баллов у ученика", "discountCoin", "Не больше остатка баллов")
			}
			requestedSomoni := int64(req.DiscountCoin / set.CoinRate) // курс: баллов за 1 сомони
			capDiram := money.Diram(int64(req.Amount) * int64(set.MaxDiscountPct) / 100)
			capSomoni := capDiram.Somoni()
			grantedSomoni := requestedSomoni
			if grantedSomoni > capSomoni {
				grantedSomoni = capSomoni
			}
			discount = money.FromSomoni(grantedSomoni)
			coinsSpent = int(grantedSomoni) * set.CoinRate
		}
		final := req.Amount - discount
		if final < 0 {
			final = money.Diram(0)
		}

		open, err := s.repo.OpenShift(ctx, tx, centerID)
		if err != nil {
			return PaymentDTO{}, err
		}
		var shiftID *int64
		if open != nil {
			shiftID = &open.ID
		}
		// BR-033: номер p2p-транзакции уникален в пределах центра (повтор отклоняется до вставки).
		if req.Method == MethodP2P {
			if exists, err := s.repo.P2PTxExists(ctx, tx, centerID, p2pTxNo); err != nil {
				return PaymentDTO{}, err
			} else if exists {
				return PaymentDTO{}, apierr.New(apierr.CodeTxDuplicate, "Этот номер транзакции уже внесён в центре")
			}
		}

		// Распределение на начисление месяца: гасим долг суммой платежа, остаток — в переплату (BR-029).
		var allocCharge *Charge
		var allocated, overpay money.Diram
		if allocPeriod != nil {
			ch, ok, err := s.repo.FindChargeForUpdate(ctx, tx, centerID, req.StudentID, *req.GroupID, *allocPeriod)
			if err != nil {
				return PaymentDTO{}, err
			}
			if !ok {
				return PaymentDTO{}, apierr.Field("Нет начисления за этот месяц", "period", "Сначала создайте начисление")
			}
			outstanding := ch.TotalDiram - ch.PaidDiram
			if outstanding < 0 {
				outstanding = 0
			}
			allocated = req.Amount
			if allocated > outstanding {
				allocated = outstanding
			}
			overpay = req.Amount - allocated
			allocCharge = ch
		}

		receiptNo, err := s.repo.NextReceiptNo(ctx, tx)
		if err != nil {
			return PaymentDTO{}, err
		}

		p := &Payment{
			CenterID: centerID, StudentID: req.StudentID, GroupID: req.GroupID, Purpose: req.Purpose,
			AmountDiram: req.Amount, DiscountCoin: coinsSpent, DiscountDiram: discount, FinalDiram: final,
			Method: req.Method, Lessons: req.Lessons, ShiftID: shiftID, Status: PayPaid,
			ReceiptNo: receiptNo, CashierName: req.CashierName, CreatedAt: time.Now().UTC(),
			RecordedBy: actorUID(actor),
			TxNo:       p2pTxNo, CardLast4: p2pLast4, PaidAt: p2pPaidAt,
			OverpayDiram: overpay,
		}
		if allocCharge != nil {
			p.ChargeID = &allocCharge.ID
		}
		if err := s.repo.CreatePayment(ctx, tx, p); err != nil {
			return PaymentDTO{}, err
		}
		if allocCharge != nil {
			allocCharge.PaidDiram += allocated
			if err := s.repo.SaveCharge(ctx, tx, allocCharge); err != nil {
				return PaymentDTO{}, err
			}
			if overpay > 0 {
				if err := s.repo.AddStudentOverpay(ctx, tx, req.StudentID, overpay); err != nil {
					return PaymentDTO{}, err
				}
			}
		}
		if coinsSpent > 0 {
			if err := s.spendFIFO(ctx, tx, centerID, req.StudentID, coinsSpent); err != nil {
				return PaymentDTO{}, err
			}
		}
		if req.Lessons > 0 && req.GroupID != nil {
			if _, err := s.repo.AddLessons(ctx, tx, req.StudentID, *req.GroupID, req.Lessons); err != nil {
				return PaymentDTO{}, err
			}
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "payment.created", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After: map[string]any{"payment": p.ID, "receipt": receiptNo, "student": req.StudentID, "amount": req.Amount.Somoni(),
				"discount": discount.Somoni(), "final": final.Somoni(), "lessons": req.Lessons, "method": req.Method,
				"period": req.Period, "allocated": allocated.Somoni(), "overpay": overpay.Somoni()},
			Reason: "Принята оплата",
		}); err != nil {
			return PaymentDTO{}, err
		}
		return paymentToDTO(p), nil
	})
}

// acquiringActor — системный актор платежей эквайринга (платёж создаётся без участия человека).
var acquiringActor = audit.Actor{Name: "Эквайринг", Role: "Система", Device: "webhook"}

// RecordAcquiringPayment создаёт платёж «Принят» из вебхука эквайринга (INT-ACQ-010) в переданной
// транзакции tx (атомарно с идемпотентным захватом event_id). Выполняется от системного актора: без
// guard блокировки (A13 — факт оплаты не теряется в любом состоянии подписки, BR-026) и без кассовой
// смены (A6). Если ученик не найден в центре — matched=false, платёж не создаётся. Деньги — только маска.
func (s *Service) RecordAcquiringPayment(ctx context.Context, tx *gorm.DB, centerID, studentID int64, groupID *int64, amount money.Diram, cardLast4 string) (int64, bool, error) {
	center, err := s.repo.Center(ctx, tx, centerID)
	if err != nil {
		return 0, false, err
	}
	if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, studentID); err != nil {
		return 0, false, err
	} else if !ok {
		return 0, false, nil
	}
	// Группу из тела вебхука принимаем только если она принадлежит этому центру (иначе игнорируем —
	// факт оплаты при этом не теряем, BR-026).
	if groupID != nil {
		if ok, err := s.repo.GroupInCenter(ctx, tx, centerID, *groupID); err != nil {
			return 0, false, err
		} else if !ok {
			groupID = nil
		}
	}
	receiptNo, err := s.repo.NextReceiptNo(ctx, tx)
	if err != nil {
		return 0, false, err
	}
	p := &Payment{
		CenterID: centerID, StudentID: studentID, GroupID: groupID, Purpose: "Эквайринг",
		AmountDiram: amount, FinalDiram: amount, Method: MethodAcquiring, Status: PayPaid,
		ReceiptNo: receiptNo, CardLast4: cardLast4, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreatePayment(ctx, tx, p); err != nil {
		return 0, false, err
	}
	if err := s.audit.Log(ctx, tx, audit.Event{
		Actor: acquiringActor, Action: "payment.accepted", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
		After:  map[string]any{"payment": p.ID, "receipt": receiptNo, "student": studentID, "amount": amount.Somoni(), "method": MethodAcquiring},
		Reason: "Платёж эквайринга",
	}); err != nil {
		return 0, false, err
	}
	return p.ID, true, nil
}

// Refund оформляет возврат по чеку: сторно (статус refunded, запись не удаляется), причина обязательна.
// Возврат снимает начисленные уроки (не ниже 0) и возвращает списанные баллы.
func (s *Service) Refund(ctx context.Context, actor audit.Actor, centerID, paymentID int64, reason string) (PaymentDTO, error) {
	if reason == "" {
		return PaymentDTO{}, apierr.Field("Укажите причину возврата", "reason", "Причина обязательна")
	}
	var out PaymentDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		p, err := s.repo.FindPayment(ctx, tx, centerID, paymentID)
		if err != nil {
			return err
		}
		if p.Status != PayPaid {
			return apierr.Conflict("Возврат возможен только по оплаченному чеку")
		}
		now := time.Now().UTC()
		p.Status = PayRefunded
		p.RefundReason = reason
		p.RefundedAt = &now
		if err := s.repo.SavePayment(ctx, tx, p); err != nil {
			return err
		}
		// Откатываем побочные эффекты оплаты.
		if p.Lessons > 0 && p.GroupID != nil {
			if _, err := s.repo.AddLessons(ctx, tx, p.StudentID, *p.GroupID, -p.Lessons); err != nil {
				return err
			}
		}
		if p.DiscountCoin > 0 {
			if err := s.restoreLot(ctx, tx, centerID, int(p.StudentID), p.DiscountCoin); err != nil {
				return err
			}
		}
		// Откат распределения на начисление месяца (CTR-FIN-020): восстановить долг и снять переплату.
		if p.ChargeID != nil {
			ch, err := s.repo.LockChargeByID(ctx, tx, centerID, *p.ChargeID)
			if err != nil {
				return err
			}
			ch.PaidDiram -= (p.AmountDiram - p.OverpayDiram)
			if ch.PaidDiram < 0 {
				ch.PaidDiram = 0
			}
			if err := s.repo.SaveCharge(ctx, tx, ch); err != nil {
				return err
			}
			if p.OverpayDiram > 0 {
				if err := s.repo.AddStudentOverpay(ctx, tx, p.StudentID, -p.OverpayDiram); err != nil {
					return err
				}
			}
		}
		// Сигнал крупного сторно (SYS-AUD-040): сумма возврата ≥ порога центра.
		if set, err := s.repo.Settings(ctx, tx, centerID); err != nil {
			return err
		} else if set != nil && set.LargeReversal > 0 && p.FinalDiram.Somoni() >= int64(set.LargeReversal) {
			if err := s.raiseAlert(ctx, tx, actor, center, AlertLargeReversal, map[string]any{
				"payment": p.ID, "amount": p.FinalDiram.Somoni(), "receipt": p.ReceiptNo,
			}); err != nil {
				return err
			}
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "payment.refunded", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			Before: map[string]any{"status": PayPaid}, After: map[string]any{"payment": p.ID, "receipt": p.ReceiptNo, "final": p.FinalDiram.Somoni()},
			Reason: reason,
		}); err != nil {
			return err
		}
		out = paymentToDTO(p)
		return nil
	})
	return out, err
}

// ListPayments возвращает чеки центра (опциональный фильтр по статусу).
func (s *Service) ListPayments(ctx context.Context, centerID int64, status string) ([]PaymentDTO, error) {
	if _, err := s.repo.Center(ctx, s.db, centerID); err != nil {
		return nil, err
	}
	ps, err := s.repo.Payments(ctx, centerID)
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
	out := make([]PaymentDTO, 0, len(ps))
	for i := range ps {
		if status != "" && ps[i].Status != status {
			continue
		}
		d := paymentToDTO(&ps[i])
		d.StudentName = sNames[d.StudentID]
		if d.GroupID != nil {
			d.GroupName = gNames[*d.GroupID]
		}
		out = append(out, d)
	}
	return out, nil
}
