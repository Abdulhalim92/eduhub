package cashier

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// GrantPoints начисляет баллы ученику: создаёт лот со сроком (coin_ttl_days настроек) и синхронно
// увеличивает кэш students.coin. Выполняется в переданной транзакции — вызывается из journal/cabinet при
// начислении (лоты — источник истины баллов, CTR-FIN-030). Возвращает новый баланс баллов (кэш).
func (s *Service) GrantPoints(ctx context.Context, tx *gorm.DB, centerID, studentID int64, amount int, source, note string) (int, error) {
	set, err := s.repo.Settings(ctx, tx, centerID)
	if err != nil {
		return 0, err
	}
	if set == nil {
		set = defaultSettings(centerID)
	}
	now := time.Now().UTC()
	expires := now.AddDate(0, 0, set.CoinTTLDays)
	lot := &PointLot{
		CenterID: centerID, StudentID: studentID, Amount: amount, Remaining: amount,
		GrantedAt: now, ExpiresAt: &expires, Source: source, Note: note, CreatedAt: now,
	}
	if err := s.repo.CreateLot(ctx, tx, lot); err != nil {
		return 0, err
	}
	if err := s.repo.AddCoinCache(ctx, tx, studentID, amount); err != nil {
		return 0, err
	}
	return s.repo.StudentCoin(ctx, tx, studentID)
}

// spendFIFO списывает amount баллов ученика по лотам в порядке срока (FIFO) и уменьшает кэш. Недостаточно
// баллов → POINTS_INSUFFICIENT. Лоты блокируются FOR UPDATE (защита от гонок, лот не уходит в минус).
func (s *Service) spendFIFO(ctx context.Context, tx *gorm.DB, centerID, studentID int64, amount int) error {
	if amount <= 0 {
		return nil
	}
	lots, err := s.repo.ActiveLotsForUpdate(ctx, tx, centerID, studentID, time.Now().UTC())
	if err != nil {
		return err
	}
	left := amount
	for i := range lots {
		if left == 0 {
			break
		}
		take := lots[i].Remaining
		if take > left {
			take = left
		}
		lots[i].Remaining -= take
		if err := s.repo.SaveLot(ctx, tx, &lots[i]); err != nil {
			return err
		}
		left -= take
	}
	if left > 0 {
		return apierr.New(apierr.CodePointsInsufficient, "Недостаточно баллов у ученика")
	}
	return s.repo.AddCoinCache(ctx, tx, studentID, -amount)
}

// restoreLot возвращает баллы новым лотом (например, при сторно скидки). Какие именно лоты были списаны,
// не трекается — восстановление идёт новым лотом со стандартным сроком.
func (s *Service) restoreLot(ctx context.Context, tx *gorm.DB, centerID int64, studentID, amount int) error {
	if amount <= 0 {
		return nil
	}
	if _, err := s.GrantPoints(ctx, tx, centerID, int64(studentID), amount, "refund", "возврат баллов при сторно"); err != nil {
		return err
	}
	return nil
}

// BurnExpiredPoints гасит остатки лотов с истёкшим сроком (BR-030): remaining → 0, кэш уменьшается.
// Идемпотентно (сгоревший лот имеет remaining = 0). Временный триггер вместо планировщика. Возвращает
// сумму сгоревших баллов.
func (s *Service) BurnExpiredPoints(ctx context.Context, actor audit.Actor, centerID int64) (int, error) {
	burned := 0
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		lots, err := s.repo.ExpiredLotsForUpdate(ctx, tx, centerID, time.Now().UTC())
		if err != nil {
			return err
		}
		for i := range lots {
			amt := lots[i].Remaining
			lots[i].Remaining = 0
			lots[i].Burned += amt
			if err := s.repo.SaveLot(ctx, tx, &lots[i]); err != nil {
				return err
			}
			if err := s.repo.AddCoinCache(ctx, tx, lots[i].StudentID, -amt); err != nil {
				return err
			}
			burned += amt
		}
		if burned > 0 {
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "points.burned", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
				After:  map[string]any{"burned": burned, "lots": len(lots)},
				Reason: "Сгорание баллов по сроку",
			}); err != nil {
				return err
			}
		}
		return nil
	})
	return burned, err
}

const pointHistoryRetentionMonths = 24 // срок хранения истории баллов, месяцев (BR-030)

// PurgePointHistory удаляет потреблённые лоты баллов (remaining = 0) старше 24 месяцев (BR-030). Активные лоты (remaining > 0) не трогаются, кэш баллов не меняется. Идемпотентно.
// Вызывается планировщиком (cmd/worker).
func (s *Service) PurgePointHistory(ctx context.Context, actor audit.Actor, centerID int64, now time.Time) (int, error) {
	before := now.AddDate(0, -pointHistoryRetentionMonths, 0)
	var deleted int64
	err := s.db.Transaction(func(tx *gorm.DB) error {
		n, err := s.repo.DeleteConsumedLotsBefore(ctx, tx, centerID, before)
		if err != nil {
			return err
		}
		deleted = n
		if n > 0 {
			return s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "points.history_purged", EntityType: "center", EntityID: itoa(centerID),
				After: map[string]any{"deletedLots": n}, Reason: "Очистка истории баллов (24 месяца)",
			})
		}
		return nil
	})
	return int(deleted), err
}

// PayPointsRequest — тело оплаты месяца баллами.
type PayPointsRequest struct {
	StudentID int64  `json:"studentId"`
	GroupID   int64  `json:"groupId"`
	Period    string `json:"period"`
	Points    int    `json:"points"`
}

// PayWithPoints оплачивает начисление месяца баллами (CTR-FIN-030): курс settings.CoinRate фиксируется
// в записи, баллы списываются FIFO (не выше остатка), сумма деньгами не выше остатка долга. Платёж
// method='points'. Инициатор — касса/админ (самообслуживание ученика/родителя — шаг 4.4).
func (s *Service) PayWithPoints(ctx context.Context, actor audit.Actor, centerID int64, req PayPointsRequest, idemKey string) (PaymentDTO, error) {
	month, err := parsePeriod(req.Period)
	if err != nil {
		return PaymentDTO{}, err
	}
	if req.Points < 1 {
		return PaymentDTO{}, apierr.Field("Баллов — минимум 1", "points", "Минимум 1")
	}
	scope := "cashier.pay-points:" + itoa(centerID) + ":" + itoa(req.StudentID)
	return idempotency.Do(ctx, s.db, s.idem, scope, idemKey, func(tx *gorm.DB) (PaymentDTO, error) {
		center, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return PaymentDTO{}, err
		}
		if err := writable(center, "оплачивать баллами"); err != nil {
			return PaymentDTO{}, err
		}
		if _, ok, err := s.repo.StudentInCenter(ctx, tx, centerID, access.BranchFilter(ctx), req.StudentID); err != nil {
			return PaymentDTO{}, err
		} else if !ok {
			return PaymentDTO{}, apierr.Field("Ученик не найден в этом центре", "studentId", "Неизвестный ученик")
		}
		set, err := s.repo.Settings(ctx, tx, centerID)
		if err != nil {
			return PaymentDTO{}, err
		}
		if set == nil {
			set = defaultSettings(centerID)
		}
		// Курс фиксируется: целое число сомони из баллов (округления нет — требуем кратность курсу).
		if req.Points%set.CoinRate != 0 {
			return PaymentDTO{}, apierr.Field("Баллы должны быть кратны курсу обмена", "points", "Кратно курсу")
		}
		moneyDiram := money.FromSomoni(int64(req.Points / set.CoinRate))

		charge, ok, err := s.repo.FindChargeForUpdate(ctx, tx, centerID, req.StudentID, req.GroupID, month)
		if err != nil {
			return PaymentDTO{}, err
		}
		if !ok {
			return PaymentDTO{}, apierr.Field("Нет начисления за этот месяц", "period", "Сначала создайте начисление")
		}
		alreadyPoints, err := s.repo.PointsPaidForCharge(ctx, tx, charge.ID)
		if err != nil {
			return PaymentDTO{}, err
		}
		debt, halfLeft := pointsHeadroom(charge.TotalDiram, charge.PaidDiram, alreadyPoints)
		if moneyDiram > debt {
			return PaymentDTO{}, apierr.Field("Баллов больше, чем долг за месяц", "points", "Не больше долга")
		}

		if moneyDiram > halfLeft {
			return PaymentDTO{}, apierr.Field("Баллами можно закрыть не более 50% стоимости месяца", "points", "Не больше 50% месяца")
		}
		if err := s.spendFIFO(ctx, tx, centerID, req.StudentID, req.Points); err != nil {
			return PaymentDTO{}, err
		}
		charge.PaidDiram += moneyDiram
		if err := s.repo.SaveCharge(ctx, tx, charge); err != nil {
			return PaymentDTO{}, err
		}
		receiptNo, err := s.repo.NextReceiptNo(ctx, tx)
		if err != nil {
			return PaymentDTO{}, err
		}
		chargeID := charge.ID
		p := &Payment{
			CenterID: centerID, StudentID: req.StudentID, GroupID: &req.GroupID, Purpose: "Оплата баллами",
			AmountDiram: moneyDiram, FinalDiram: moneyDiram, DiscountCoin: req.Points, Method: MethodPoints,
			Status: PayPaid, ReceiptNo: receiptNo, RecordedBy: actorUID(actor), ChargeID: &chargeID, CreatedAt: time.Now().UTC(),
		}
		if err := s.repo.CreatePayment(ctx, tx, p); err != nil {
			return PaymentDTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "payment.points", EntityType: "center", EntityID: itoa(centerID), EntityName: center.Name,
			After: map[string]any{"payment": p.ID, "student": req.StudentID, "points": req.Points, "rate": set.CoinRate,
				"amount": moneyDiram, "period": req.Period},
			Reason: "Оплата начисления баллами",
		}); err != nil {
			return PaymentDTO{}, err
		}
		return paymentToDTO(p), nil
	})
}

// pointsHeadroom — единое правило оплаты баллами: debt — остаток долга месяца, halfLeft — сколько ещё
// можно закрыть баллами до 50% стоимости месяца (с учётом уже оплаченного баллами). Оба значения >= 0.
func pointsHeadroom(total, paid, alreadyByPoints money.Somoni) (debt, halfLeft money.Somoni) {
	debt = total - paid
	if debt < 0 {
		debt = 0
	}
	halfLeft = total/2 - alreadyByPoints
	if halfLeft < 0 {
		halfLeft = 0
	}
	return debt, halfLeft
}

// maxPointsFor — максимум баллов, который можно применить к начислению сейчас: min(остаток баллов,
// 50%-лимит, долг), в целых сомони по курсу, округление вниз до кратного курсу.
func maxPointsFor(balancePoints, coinRate int, total, paid, alreadyByPoints money.Somoni) int {
	if coinRate < 1 || balancePoints < 1 {
		return 0
	}
	debt, halfLeft := pointsHeadroom(total, paid, alreadyByPoints)
	capDiram := min(debt, halfLeft)
	byMoney := int64(capDiram/money.FromSomoni(1)) * int64(coinRate)
	pts := int64(balancePoints)
	if byMoney < pts {
		pts = byMoney
	}
	return int(pts) / coinRate * coinRate
}

// LotSpend — сколько баллов списано из лота и его срок (для возврата лотом с исходным сроком, BR-055).
type LotSpend struct {
	LotID     int64      `json:"lotId"`
	Amount    int        `json:"amount"`
	ExpiresAt *time.Time `json:"expiresAt"`
}

// SpendPointsTracked списывает баллы по лотам в порядке срока (как оплата баллами) и возвращает, из каких
// лотов списано. Выполняется в транзакции вызывающего; лоты блокируются FOR UPDATE. Мало баллов —
// POINTS_INSUFFICIENT, ничего не списывается (откат транзакции).
func (s *Service) SpendPointsTracked(ctx context.Context, tx *gorm.DB, centerID, studentID int64, amount int) ([]LotSpend, error) {
	if amount <= 0 {
		return []LotSpend{}, nil
	}
	lots, err := s.repo.ActiveLotsForUpdate(ctx, tx, centerID, studentID, time.Now().UTC())
	if err != nil {
		return nil, err
	}
	spends := []LotSpend{}
	left := amount
	for i := range lots {
		if left == 0 {
			break
		}
		take := lots[i].Remaining
		if take > left {
			take = left
		}
		lots[i].Remaining -= take
		if err := s.repo.SaveLot(ctx, tx, &lots[i]); err != nil {
			return nil, err
		}
		spends = append(spends, LotSpend{LotID: lots[i].ID, Amount: take, ExpiresAt: lots[i].ExpiresAt})
		left -= take
	}
	if left > 0 {
		return nil, apierr.New(apierr.CodePointsInsufficient, "Недостаточно баллов у ученика")
	}
	if err := s.repo.AddCoinCache(ctx, tx, studentID, -amount); err != nil {
		return nil, err
	}
	return spends, nil
}

// RestorePointSpends возвращает списанные баллы отдельными лотами с исходными сроками (BR-055).
// Истёкший к моменту возврата лот сгорит при ближайшем гашении.
func (s *Service) RestorePointSpends(ctx context.Context, tx *gorm.DB, centerID, studentID int64, spends []LotSpend, note string) error {
	now := time.Now().UTC()
	total := 0
	for _, sp := range spends {
		if sp.Amount <= 0 {
			continue
		}
		lot := &PointLot{CenterID: centerID, StudentID: studentID, Amount: sp.Amount, Remaining: sp.Amount,
			GrantedAt: now, ExpiresAt: sp.ExpiresAt, Source: "refund", Note: note, CreatedAt: now}
		if err := s.repo.CreateLot(ctx, tx, lot); err != nil {
			return err
		}
		total += sp.Amount
	}
	if total == 0 {
		return nil
	}
	return s.repo.AddCoinCache(ctx, tx, studentID, total)
}
