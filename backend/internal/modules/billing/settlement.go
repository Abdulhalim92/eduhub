package billing

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Статусы запроса на пополнение баланса (Q-018).
const (
	TopUpPending  = "pending"
	TopUpResolved = "resolved"
)

// TopUpRequest — запрос центра на пополнение баланса на платформе (PLT-BAL-030, CTR-STL-010, Q-018).
// Фактическое пополнение выполняет платформа (finance.TopUp); запрос затем закрывается резолвом.
type TopUpRequest struct {
	ID          int64        `gorm:"column:id;primaryKey"`
	CenterID    int64        `gorm:"column:center_id"`
	AmountDiram money.Somoni `gorm:"column:amount_somoni"`
	Note        string       `gorm:"column:note"`
	Status      string       `gorm:"column:status"`
	CreatedBy   string       `gorm:"column:created_by"`
	CreatedAt   time.Time    `gorm:"column:created_at"`
	ResolvedBy  *string      `gorm:"column:resolved_by"`
	ResolvedAt  *time.Time   `gorm:"column:resolved_at"`
}

// TableName задаёт имя таблицы для GORM.
func (TopUpRequest) TableName() string { return "topup_requests" }

// TopUpRequestDTO — запрос на пополнение для ответа.
type TopUpRequestDTO struct {
	ID         int64        `json:"id"`
	CenterID   int64        `json:"centerId"`
	CenterName string       `json:"centerName,omitempty"`
	Amount     money.Somoni `json:"amount"`
	Note       string       `json:"note"`
	Status     string       `json:"status"`
	CreatedAt  time.Time    `json:"createdAt"`
}

func toTopUpDTO(r TopUpRequest) TopUpRequestDTO {
	return TopUpRequestDTO{ID: r.ID, CenterID: r.CenterID, Amount: r.AmountDiram, Note: r.Note, Status: r.Status, CreatedAt: r.CreatedAt}
}

// LedgerItem — проводка по балансу центра для раздела «Баланс и счета» (CTR-STL-010).
type LedgerItem struct {
	At           time.Time    `json:"at"`
	Type         string       `json:"type"`
	Amount       money.Somoni `json:"amount"`
	BalanceAfter money.Somoni `json:"balanceAfter"`
	Comment      string       `json:"comment"`
}

// SettlementDTO — раздел «Баланс и счета» кабинета центра (CTR-STL-010): баланс на платформе,
// доступно к расходу, остаток SMS, последние проводки, открытые счета и запросы пополнения.
type SettlementDTO struct {
	Balance       money.Somoni      `json:"balance"`
	Available     money.Somoni      `json:"available"`
	SMSBalance    int               `json:"smsBalance"`
	Ledger        []LedgerItem      `json:"ledger"`
	Invoices      []InvoiceDTO      `json:"invoices"`
	TopUpRequests []TopUpRequestDTO `json:"topUpRequests"`
}

// Settlement возвращает срез расчётов с платформой для кабинета своего центра (CTR-STL-010). Чтение.
func (s *Service) Settlement(ctx context.Context, centerID int64) (SettlementDTO, error) {
	brief, err := s.repo.CenterBriefByID(ctx, centerID)
	if err != nil {
		return SettlementDTO{}, err
	}
	invoices, err := s.OpenInvoiceDTOs(ctx, centerID)
	if err != nil {
		return SettlementDTO{}, err
	}
	reqs, err := s.topUpRequests(ctx, &centerID, TopUpPending)
	if err != nil {
		return SettlementDTO{}, err
	}
	ledgerRows, err := s.repo.LedgerTail(ctx, centerID, 10)
	if err != nil {
		return SettlementDTO{}, err
	}
	ledger := make([]LedgerItem, 0, len(ledgerRows))
	for _, e := range ledgerRows {
		ledger = append(ledger, LedgerItem{At: e.At, Type: e.Type, Amount: e.AmountDiram, BalanceAfter: e.BalanceAfterDiram, Comment: e.Comment})
	}
	smsBalance, err := s.repo.SMSBalance(ctx, centerID)
	if err != nil {
		return SettlementDTO{}, err
	}
	return SettlementDTO{
		Balance:       brief.BalanceDiram,
		Available:     brief.BalanceDiram, // овердрафт отключён (спека 2.9, BR-005)
		SMSBalance:    smsBalance,
		Ledger:        ledger,
		Invoices:      invoices,
		TopUpRequests: reqs,
	}, nil
}

// assertInvoiceBelongs проверяет, что счёт существует и принадлежит центру (иначе NOT_FOUND —
// чужие счета центру не видны и недоступны для оплаты).
func (s *Service) assertInvoiceBelongs(ctx context.Context, invID string, centerID int64) error {
	inv, err := s.repo.Find(ctx, invID)
	if err != nil {
		return err
	}
	if inv.CenterID != centerID {
		return apierr.NotFound("Счёт не найден")
	}
	return nil
}

// OwnerPayOnline — центр оплачивает свой открытый счёт онлайн картой (CTR-STL-010). Проверяет
// принадлежность счёта центру.
func (s *Service) OwnerPayOnline(ctx context.Context, centerID int64, invID, idemKey string) (InvoiceDTO, error) {
	if err := s.assertInvoiceBelongs(ctx, invID, centerID); err != nil {
		return InvoiceDTO{}, err
	}
	return s.PayOnline(ctx, invID, idemKey)
}

// OwnerPayFromBalance — центр оплачивает свой открытый счёт списанием со своего баланса на платформе
// (Q-018, CTR-STL-010). Проверяет принадлежность; списание ниже нуля запрещено (овердрафт отключён).
func (s *Service) OwnerPayFromBalance(ctx context.Context, actor audit.Actor, centerID int64, invID, idemKey string) (InvoiceDTO, error) {
	if err := s.assertInvoiceBelongs(ctx, invID, centerID); err != nil {
		return InvoiceDTO{}, err
	}
	return s.PayFromBalance(ctx, actor, invID, idemKey)
}

// TopUpRequestInput — тело запроса на пополнение баланса.
type TopUpRequestInput struct {
	Amount money.Somoni `json:"amount"`
	Note   string       `json:"note"`
}

// RequestTopUp создаёт запрос центра на пополнение баланса (Q-018, CTR-STL-010): фактическое
// пополнение выполняет платформа (PLT-BAL-030), запрос фиксируется в журнале аудита.
func (s *Service) RequestTopUp(ctx context.Context, actor audit.Actor, centerID int64, in TopUpRequestInput) (TopUpRequestDTO, error) {
	if in.Amount < money.FromDirams(1) || in.Amount > money.FromSomoni(1_000_000) {
		return TopUpRequestDTO{}, apierr.Field("Сумма пополнения — от 0.01 до 1 000 000 сомони", "amount", "От 1 до 1 000 000")
	}
	req := TopUpRequest{
		CenterID: centerID, AmountDiram: in.Amount, Note: strings.TrimSpace(in.Note),
		Status: TopUpPending, CreatedBy: actor.Name, CreatedAt: time.Now().UTC(),
	}
	err := s.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.WithContext(ctx).Create(&req).Error; err != nil {
			return fmt.Errorf("billing: create topup request: %w", err)
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "balance.topup_requested", EntityType: "center", EntityID: itoa(centerID),
			After: map[string]any{"amount": in.Amount, "requestId": req.ID}, Reason: req.Note,
		})
	})
	if err != nil {
		return TopUpRequestDTO{}, err
	}
	return toTopUpDTO(req), nil
}

// ListTopUpRequests возвращает запросы пополнения (SuperAdmin), фильтр по статусу, новые сверху.
func (s *Service) ListTopUpRequests(ctx context.Context, status string) ([]TopUpRequestDTO, error) {
	return s.topUpRequests(ctx, nil, status)
}

func (s *Service) topUpRequests(ctx context.Context, centerID *int64, status string) ([]TopUpRequestDTO, error) {
	// JOIN centers даёт название центра: в очереди SuperAdmin запросы идут из разных центров.
	type topUpRow struct {
		TopUpRequest
		CenterName string `gorm:"column:center_name"`
	}
	q := s.db.WithContext(ctx).Table("topup_requests AS t").
		Select("t.*, c.name AS center_name").
		Joins("JOIN centers c ON c.id = t.center_id")
	if centerID != nil {
		q = q.Where("t.center_id = ?", *centerID)
	}
	if status != "" {
		q = q.Where("t.status = ?", status)
	}
	var rows []topUpRow
	if err := q.Order("t.created_at DESC, t.id DESC").Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("billing: topup requests: %w", err)
	}
	out := make([]TopUpRequestDTO, 0, len(rows))
	for _, r := range rows {
		dto := toTopUpDTO(r.TopUpRequest)
		dto.CenterName = r.CenterName
		out = append(out, dto)
	}
	return out, nil
}

// ResolveTopUpRequest закрывает запрос пополнения (SuperAdmin) после фактического пополнения баланса.
func (s *Service) ResolveTopUpRequest(ctx context.Context, actor audit.Actor, id int64) (TopUpRequestDTO, error) {
	var out TopUpRequest
	err := s.db.Transaction(func(tx *gorm.DB) error {
		var req TopUpRequest
		res := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).Limit(1).Find(&req, "id = ?", id)
		if res.Error != nil {
			return fmt.Errorf("billing: find topup request: %w", res.Error)
		}
		if res.RowsAffected == 0 {
			return apierr.NotFound("Запрос не найден")
		}
		if req.Status != TopUpPending {
			return apierr.Conflict("Запрос уже закрыт")
		}
		now := time.Now().UTC()
		name := actor.Name
		req.Status = TopUpResolved
		req.ResolvedBy = &name
		req.ResolvedAt = &now
		if err := tx.WithContext(ctx).Save(&req).Error; err != nil {
			return fmt.Errorf("billing: resolve topup request: %w", err)
		}
		out = req
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "balance.topup_resolved", EntityType: "center", EntityID: itoa(req.CenterID),
			After: map[string]any{"requestId": req.ID}, Reason: "Запрос пополнения закрыт",
		})
	})
	if err != nil {
		return TopUpRequestDTO{}, err
	}
	return toTopUpDTO(out), nil
}
