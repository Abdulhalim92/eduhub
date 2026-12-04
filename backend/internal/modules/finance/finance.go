// Package finance — баланс на платформе и овердрафт центра (PLT-BAL). Пополнение и смена
// лимита овердрафта двигают деньги/права, поэтому идут в транзакции с аудитом (money.md).
package finance

import (
	"context"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/ledger"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// LedgerDTO — проводка для ответа. Деньги — целые сомони.
type LedgerDTO struct {
	ID           int64       `json:"id"`
	At           time.Time   `json:"at"`
	Type         string      `json:"type"`
	Amount       money.Diram `json:"amount"`
	BalanceAfter money.Diram `json:"balanceAfter"`
	Method       string      `json:"method"`
	Reference    string      `json:"reference"`
	InvoiceID    *string     `json:"invoiceId"`
	Comment      string      `json:"comment"`
}

// Response — ответ finance.get.
type Response struct {
	Center   centers.DTO          `json:"center"`
	Ledger   []LedgerDTO          `json:"ledger"`
	Invoices []billing.InvoiceDTO `json:"invoices"`
}

// SetOverdraftRequest — тело PUT /centers/{id}/overdraft.
type SetOverdraftRequest struct {
	Limit  *int64 `json:"limit"` // сомони
	Reason string `json:"reason"`
}

// Repository читает проводки и обновляет лимит овердрафта.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий finance.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// Ledger возвращает последние проводки центра (новые сверху).
func (r *Repository) Ledger(ctx context.Context, centerID int64, limit int) ([]ledger.Entry, error) {
	var out []ledger.Entry
	err := r.db.WithContext(ctx).Where("center_id = ?", centerID).
		Order("at DESC, id DESC").Limit(limit).Find(&out).Error
	if err != nil {
		return nil, fmt.Errorf("finance: ledger: %w", err)
	}
	return out, nil
}

// Service реализует операции баланса и овердрафта.
type Service struct {
	db      *gorm.DB
	repo    *Repository
	centers *centers.Service
	billing *billing.Service
	audit   *audit.Recorder
	idem    *idempotency.Store
}

// NewService создаёт сервис finance.
func NewService(repo *Repository, centersSvc *centers.Service, billingSvc *billing.Service, rec *audit.Recorder, idem *idempotency.Store) *Service {
	return &Service{db: repo.db, repo: repo, centers: centersSvc, billing: billingSvc, audit: rec, idem: idem}
}

// Get возвращает баланс центра, журнал проводок и открытые счета (PLT-BAL-010).
func (s *Service) Get(ctx context.Context, centerID int64) (Response, error) {
	centerDTO, err := s.centers.DTOByID(ctx, centerID)
	if err != nil {
		return Response{}, err
	}
	entries, err := s.repo.Ledger(ctx, centerID, 15)
	if err != nil {
		return Response{}, err
	}
	invoices, err := s.billing.OpenInvoiceDTOs(ctx, centerID)
	if err != nil {
		return Response{}, err
	}
	out := Response{Center: centerDTO, Ledger: make([]LedgerDTO, 0, len(entries)), Invoices: invoices}
	for _, e := range entries {
		out.Ledger = append(out.Ledger, LedgerDTO{
			ID: e.ID, At: e.At, Type: e.Type, Amount: e.AmountDiram, BalanceAfter: e.BalanceAfterDiram,
			Method: e.Method, Reference: e.Reference, InvoiceID: e.InvoiceID, Comment: e.Comment,
		})
	}
	return out, nil
}

// TopUp пополняет баланс: деньги уже поступили вне системы (PLT-BAL-030, BR-002). Идемпотентно.
func (s *Service) TopUp(ctx context.Context, actor audit.Actor, centerID int64, in billing.EvidenceInput, idemKey string) (centers.DTO, error) {
	return idempotency.Do(ctx, s.db, s.idem, "finance.top-up:"+strconv.FormatInt(centerID, 10), idemKey, func(tx *gorm.DB) (centers.DTO, error) {
		fields, _ := billing.ValidateEvidence(in, nil, nil)
		if len(fields) > 0 {
			return centers.DTO{}, apierr.Validation("Проверьте данные пополнения", fields)
		}
		amount := money.FromSomoni(in.ReceivedAmount)
		newBalance, err := ledger.TopUp(ctx, tx, centerID, amount, ledger.Meta{
			Method: in.Method, Reference: in.Reference, ActorName: actor.Name, Comment: in.Comment,
		})
		if err != nil {
			return centers.DTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "balance.topup", EntityType: "center", EntityID: strconv.FormatInt(centerID, 10),
			After: map[string]any{"balance": newBalance.Somoni()}, Reason: in.Method + " · " + in.Reference,
		}); err != nil {
			return centers.DTO{}, err
		}
		return s.centers.DTOByIDTx(ctx, tx, centerID)
	})
}

// SetOverdraft отключён: в первой версии овердрафт не предоставляется (Q-002, PLT-BAL-050).
// Лимит фиксирован 0, изменение недоступно; механизм сохранён в модели (колонка, DTO) на будущее.
func (s *Service) SetOverdraft(_ context.Context, _ audit.Actor, _ int64, _ SetOverdraftRequest) (centers.DTO, error) {
	return centers.DTO{}, apierr.Conflict("Овердрафт отключён: изменение лимита недоступно")
}

// ReverseRequest — тело сторнирования ошибочного пополнения баланса.
type ReverseRequest struct {
	EntryID int64  `json:"entryId"`
	Reason  string `json:"reason"`
}

// ReverseTopUp сторнирует ошибочное пополнение баланса (PLT-BAL-030, BR-010, Q-033): обязательная
// причина, сторнирующая проводка, исходная запись сохраняется. Платформенный актор — SuperAdmin
// (отдельные роли «Финансы»/владелец платформы не моделируются, Q-031). Идемпотентно.
func (s *Service) ReverseTopUp(ctx context.Context, actor audit.Actor, centerID int64, req ReverseRequest, idemKey string) (centers.DTO, error) {
	reason := strings.TrimSpace(req.Reason)
	if len([]rune(reason)) < 5 {
		return centers.DTO{}, apierr.Validation("Укажите причину сторно", map[string]string{"reason": "Минимум 5 символов"})
	}
	return idempotency.Do(ctx, s.db, s.idem, "finance.reverse:"+strconv.FormatInt(centerID, 10), idemKey, func(tx *gorm.DB) (centers.DTO, error) {
		var orig ledger.Entry
		res := tx.WithContext(ctx).Where("id = ? AND center_id = ? AND type = ?", req.EntryID, centerID, "topup").Limit(1).Find(&orig)
		if res.Error != nil {
			return centers.DTO{}, fmt.Errorf("finance: find topup: %w", res.Error)
		}
		if res.RowsAffected == 0 {
			return centers.DTO{}, apierr.NotFound("Пополнение не найдено")
		}
		newBalance, err := ledger.Reverse(ctx, tx, centerID, orig.ID, orig.AmountDiram, ledger.Meta{
			Method: "storno", Reference: strconv.FormatInt(orig.ID, 10), ActorName: actor.Name, Comment: reason,
		})
		if err != nil {
			return centers.DTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "balance.storno", EntityType: "center", EntityID: strconv.FormatInt(centerID, 10),
			Before: map[string]any{"entryId": orig.ID, "amount": orig.AmountDiram.Somoni()},
			After:  map[string]any{"balance": newBalance.Somoni()}, Reason: reason,
		}); err != nil {
			return centers.DTO{}, err
		}
		return s.centers.DTOByIDTx(ctx, tx, centerID)
	})
}

// Handler обслуживает маршруты баланса.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик finance.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты (только SuperAdmin).
func (h *Handler) Register(r gin.IRouter) {
	admin := auth.RequireRole(auth.RoleSuperAdmin)
	r.GET("/centers/:id/finance", admin, h.get)
	r.POST("/centers/:id/balance/top-up", admin, h.topUp)
	r.POST("/centers/:id/balance/reverse", admin, h.reverse)
	r.PUT("/centers/:id/overdraft", admin, h.setOverdraft)
}

func (h *Handler) get(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	res, err := h.svc.Get(c.Request.Context(), id)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) topUp(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var in billing.EvidenceInput
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.TopUp(c.Request.Context(), auth.ActorFrom(c), id, in, c.GetHeader("Idempotency-Key"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) reverse(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req ReverseRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.ReverseTopUp(c.Request.Context(), auth.ActorFrom(c), id, req, c.GetHeader("Idempotency-Key"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) setOverdraft(c *gin.Context) {
	id, err := idParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var req SetOverdraftRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.SetOverdraft(c.Request.Context(), auth.ActorFrom(c), id, req)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func idParam(c *gin.Context) (int64, error) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		return 0, apierr.New(apierr.CodeValidation, "Некорректный идентификатор центра")
	}
	return id, nil
}
