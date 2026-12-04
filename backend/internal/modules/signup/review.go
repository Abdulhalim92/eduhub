package signup

import (
	"context"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

func reqIDParam(c *gin.Context) (int64, error) {
	id, err := strconv.ParseInt(c.Param("id"), 10, 64)
	if err != nil {
		return 0, apierr.New(apierr.CodeValidation, "Некорректный идентификатор заявки")
	}
	return id, nil
}

// Connector подключает центр по рассмотренной заявке (реализует centers.Service; инъекция избегает
// жёсткой связки и повторения логики PLT-CTR-020).
type Connector interface {
	Connect(ctx context.Context, actor audit.Actor, in centers.ConnectInput) (centers.ConnectResult, error)
}

// SetConnector задаёт сервис подключения центра для одобрения заявок (вызывается при сборке сервера).
func (s *Service) SetConnector(c Connector) { s.connector = c }

// Get читает заявку по id (без блокировки).
func (r *Repository) Get(ctx context.Context, id int64) (*Request, error) {
	var req Request
	err := r.db.WithContext(ctx).Table("connect_requests").Where("id = ?", id).Take(&req).Error
	if err != nil {
		return nil, err
	}
	return &req, nil
}

// List возвращает заявки с фильтром по статусу (пусто/"all" — все) и пагинацией, новые — последними.
func (r *Repository) List(ctx context.Context, status string, p httpx.Page) ([]Request, int, error) {
	q := r.db.WithContext(ctx).Table("connect_requests")
	if status != "" && status != "all" {
		q = q.Where("status = ?", status)
	}
	var total int64
	if err := q.Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("signup: count requests: %w", err)
	}
	var items []Request
	err := q.Order("created_at ASC, id ASC").Limit(p.PageSize).Offset(p.Offset()).Find(&items).Error
	if err != nil {
		return nil, 0, fmt.Errorf("signup: list requests: %w", err)
	}
	return items, int(total), nil
}

// GetForUpdate блокирует строку заявки (FOR UPDATE) для безопасного перевода статуса.
func (r *Repository) GetForUpdate(ctx context.Context, tx *gorm.DB, id int64) (*Request, error) {
	var req Request
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).Table("connect_requests").
		Where("id = ?", id).Take(&req).Error
	if err != nil {
		return nil, err
	}
	return &req, nil
}

// MarkProcessed переводит заявку в processed и связывает с созданным центром.
func (r *Repository) MarkProcessed(ctx context.Context, tx *gorm.DB, id, centerID int64) error {
	err := tx.WithContext(ctx).Table("connect_requests").Where("id = ?", id).Updates(map[string]any{
		"status": StatusProcessed, "center_id": centerID, "processed_at": time.Now().UTC(),
	}).Error
	if err != nil {
		return fmt.Errorf("signup: mark processed: %w", err)
	}
	return nil
}

// MarkDeclined переводит заявку в declined с причиной.
func (r *Repository) MarkDeclined(ctx context.Context, tx *gorm.DB, id int64, reason string) error {
	err := tx.WithContext(ctx).Table("connect_requests").Where("id = ?", id).Updates(map[string]any{
		"status": StatusDeclined, "decline_reason": reason, "processed_at": time.Now().UTC(),
	}).Error
	if err != nil {
		return fmt.Errorf("signup: mark declined: %w", err)
	}
	return nil
}

// RequestDTO — заявка для очереди SuperAdmin.
type RequestDTO struct {
	ID            int64  `json:"id"`
	Number        string `json:"number"`
	CenterName    string `json:"centerName"`
	City          string `json:"city"`
	Direction     string `json:"direction"`
	OwnerName     string `json:"ownerName"`
	Phone         string `json:"phone"`
	Email         string `json:"email"`
	Comment       string `json:"comment"`
	Status        string `json:"status"`
	CenterID      *int64 `json:"centerId"`
	DeclineReason string `json:"declineReason"`
	CreatedAt     string `json:"createdAt"`
}

func toRequestDTO(r Request) RequestDTO {
	return RequestDTO{
		ID: r.ID, Number: "REQ-" + itoa(r.ID), CenterName: r.CenterName, City: r.City,
		Direction: r.Direction, OwnerName: r.OwnerName, Phone: r.Phone, Email: r.Email,
		Comment: r.Comment, Status: r.Status, CenterID: r.CenterID, DeclineReason: r.DeclineReason,
		CreatedAt: r.CreatedAt.UTC().Format(time.RFC3339),
	}
}

// ListResult — страница заявок на подключение.
type ListResult struct {
	Items    []RequestDTO `json:"items"`
	Total    int          `json:"total"`
	Page     int          `json:"page"`
	PageSize int          `json:"pageSize"`
}

// List возвращает заявки для очереди SuperAdmin.
func (s *Service) List(ctx context.Context, status string, p httpx.Page) (ListResult, error) {
	items, total, err := s.repo.List(ctx, status, p)
	if err != nil {
		return ListResult{}, err
	}
	out := ListResult{Items: make([]RequestDTO, 0, len(items)), Total: total, Page: p.Page, PageSize: p.PageSize}
	for _, it := range items {
		out.Items = append(out.Items, toRequestDTO(it))
	}
	return out, nil
}

// ApproveInput — параметры одобрения: логин администратора центра и необязательное уточнение названия.
type ApproveInput struct {
	Name       string `json:"name"`
	AdminLogin string `json:"adminLogin"`
}

// Approve одобряет заявку (PLT-CTR-070): создаёт центр по данным заявки (PLT-CTR-020) и переводит заявку
// в processed со ссылкой на центр. Повторная обработка не-pending заявки — конфликт. Центр создаётся
// авторитетно (собственная проверка занятости названия в centers.Connect); статус заявки фиксируется под
// блокировкой строки, поэтому гонка не создаёт дубль.
func (s *Service) Approve(ctx context.Context, actor audit.Actor, id int64, in ApproveInput) (centers.ConnectResult, error) {
	if s.connector == nil {
		return centers.ConnectResult{}, apierr.New(apierr.CodeInternal, "Подключение центра недоступно")
	}
	req, err := s.repo.Get(ctx, id)
	if err != nil {
		return centers.ConnectResult{}, notFoundOr(err)
	}
	if req.Status != StatusPending {
		return centers.ConnectResult{}, apierr.Conflict("Заявка уже обработана")
	}

	name := strings.TrimSpace(in.Name)
	if name == "" {
		name = req.CenterName
	}
	res, err := s.connector.Connect(ctx, actor, centers.ConnectInput{
		Name: name, City: req.City, Owner: req.OwnerName, Phone: req.Phone, AdminLogin: in.AdminLogin,
	})
	if err != nil {
		return centers.ConnectResult{}, err
	}

	err = s.repo.db.Transaction(func(tx *gorm.DB) error {
		locked, err := s.repo.GetForUpdate(ctx, tx, id)
		if err != nil {
			return notFoundOr(err)
		}
		if locked.Status != StatusPending {
			return apierr.Conflict("Заявка уже обработана")
		}
		if err := s.repo.MarkProcessed(ctx, tx, id, res.Center.ID); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.connect_approved", EntityType: "center",
			EntityID: itoa(res.Center.ID), After: map[string]any{"request": "REQ-" + itoa(id), "center": res.Center.ID},
			Reason: "Заявка центра на подключение одобрена",
		})
	})
	if err != nil {
		return centers.ConnectResult{}, err
	}
	return res, nil
}

// Decline отклоняет заявку (PLT-CTR-070): перевод pending → declined с причиной. Повтор по не-pending — конфликт.
func (s *Service) Decline(ctx context.Context, actor audit.Actor, id int64, reason string) error {
	reason = strings.TrimSpace(reason)
	if reason == "" {
		return apierr.Field("Укажите причину отклонения", "reason", "Обязательно")
	}
	return s.repo.db.Transaction(func(tx *gorm.DB) error {
		req, err := s.repo.GetForUpdate(ctx, tx, id)
		if err != nil {
			return notFoundOr(err)
		}
		if req.Status != StatusPending {
			return apierr.Conflict("Заявка уже обработана")
		}
		if err := s.repo.MarkDeclined(ctx, tx, id, reason); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.connect_declined", EntityType: "platform",
			After: map[string]any{"request": "REQ-" + itoa(id)}, Reason: reason,
		})
	})
}

func notFoundOr(err error) error {
	if err == gorm.ErrRecordNotFound {
		return apierr.NotFound("Заявка не найдена")
	}
	return err
}

// RegisterAdmin подключает маршруты очереди заявок (только SuperAdmin).
func (h *Handler) RegisterAdmin(r gin.IRouter) {
	admin := auth.RequireRole(auth.RoleSuperAdmin)
	r.GET("/signup/connect-requests", admin, h.list)
	r.POST("/signup/connect-requests/:id/approve", admin, h.approve)
	r.POST("/signup/connect-requests/:id/decline", admin, h.decline)
}

func (h *Handler) list(c *gin.Context) {
	res, err := h.svc.List(c.Request.Context(), c.Query("status"), httpx.ParsePage(c))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) approve(c *gin.Context) {
	id, err := reqIDParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var in ApproveInput
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.Approve(c.Request.Context(), auth.ActorFrom(c), id, in)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

func (h *Handler) decline(c *gin.Context) {
	id, err := reqIDParam(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var in struct {
		Reason string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	if err := h.svc.Decline(c.Request.Context(), auth.ActorFrom(c), id, in.Reason); err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, gin.H{"ok": true})
}
