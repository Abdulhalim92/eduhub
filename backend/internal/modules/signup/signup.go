// Package signup — заявки центров на подключение (PLT-CTR-070). Публичная сторона: гость оставляет
// заявку (без аккаунта), платформа рассматривает её и подключает центр отдельно (PLT-CTR-020). Очередь
// заявок у SuperAdmin — отдельная задача (спецификация: «план»).
package signup

import (
	"context"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// Статусы заявки на подключение.
const (
	StatusPending   = "pending"
	StatusProcessed = "processed"
	StatusDeclined  = "declined"
)

// Request — заявка центра на подключение.
type Request struct {
	ID            int64      `gorm:"column:id;primaryKey"`
	CenterName    string     `gorm:"column:center_name"`
	City          string     `gorm:"column:city"`
	Direction     string     `gorm:"column:direction"`
	OwnerName     string     `gorm:"column:owner_name"`
	Phone         string     `gorm:"column:phone"`
	Email         string     `gorm:"column:email"`
	Comment       string     `gorm:"column:comment"`
	Status        string     `gorm:"column:status"`
	CenterID      *int64     `gorm:"column:center_id"`
	DeclineReason string     `gorm:"column:decline_reason"`
	ProcessedAt   *time.Time `gorm:"column:processed_at"`
	CreatedAt     time.Time  `gorm:"column:created_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Request) TableName() string { return "connect_requests" }

// Repository — доступ к заявкам и проверкам дублей.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий заявок.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// Create вставляет заявку (id присваивается БД).
func (r *Repository) Create(ctx context.Context, tx *gorm.DB, req *Request) error {
	if err := tx.WithContext(ctx).Create(req).Error; err != nil {
		return fmt.Errorf("signup: create request: %w", err)
	}
	return nil
}

// CenterNameExists сообщает, есть ли подключённый центр с таким названием (регистр не важен).
func (r *Repository) CenterNameExists(ctx context.Context, tx *gorm.DB, name string) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Table("centers").Where("lower(name) = lower(?)", name).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("signup: center name check: %w", err)
	}
	return n > 0, nil
}

// PendingNameExists сообщает, есть ли заявка на рассмотрении с таким названием.
func (r *Repository) PendingNameExists(ctx context.Context, tx *gorm.DB, name string) (bool, error) {
	return r.pendingExists(ctx, tx, "lower(center_name) = lower(?)", name)
}

// PendingPhoneExists сообщает, есть ли заявка на рассмотрении с таким телефоном.
func (r *Repository) PendingPhoneExists(ctx context.Context, tx *gorm.DB, phone string) (bool, error) {
	return r.pendingExists(ctx, tx, "phone = ?", phone)
}

func (r *Repository) pendingExists(ctx context.Context, tx *gorm.DB, cond string, arg any) (bool, error) {
	var n int64
	err := tx.WithContext(ctx).Table("connect_requests").
		Where("status = ? AND ("+cond+")", StatusPending, arg).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("signup: pending check: %w", err)
	}
	return n > 0, nil
}

// SubmitInput — тело публичной заявки на подключение.
type SubmitInput struct {
	CenterName string `json:"centerName"`
	City       string `json:"city"`
	Direction  string `json:"direction"`
	OwnerName  string `json:"ownerName"`
	Phone      string `json:"phone"`
	Email      string `json:"email"`
	Comment    string `json:"comment"`
	Consent    bool   `json:"consent"`
}

// SubmitResult — ответ на заявку: номер и телефон для обратной связи.
type SubmitResult struct {
	Number string `json:"number"`
	Phone  string `json:"phone"`
}

// Service — приём и валидация заявок на подключение, а также их рассмотрение (SuperAdmin).
type Service struct {
	repo      *Repository
	audit     *audit.Recorder
	connector Connector
}

// NewService создаёт сервис заявок.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec}
}

// Submit принимает заявку центра на подключение (PLT-CTR-070): валидация обязательных полей и согласия,
// дедуп по названию (центр/заявка) и по телефону (одна заявка на рассмотрении). Пишет в журнал аудита.
func (s *Service) Submit(ctx context.Context, in SubmitInput) (SubmitResult, error) {
	name := strings.TrimSpace(in.CenterName)
	city := strings.TrimSpace(in.City)
	direction := strings.TrimSpace(in.Direction)
	owner := strings.TrimSpace(in.OwnerName)
	phone := normalizePhone(in.Phone)

	fields := map[string]string{}
	if nlen := len([]rune(name)); nlen < 3 || nlen > 120 {
		fields["centerName"] = "Название центра — от 3 до 120 символов"
	}
	if city == "" {
		fields["city"] = "Укажите город"
	}
	if direction == "" {
		fields["direction"] = "Укажите основное направление"
	}
	if olen := len([]rune(owner)); olen < 3 || olen > 80 {
		fields["ownerName"] = "Имя и фамилия владельца — от 3 до 80 символов"
	}
	if phone == "" {
		fields["phone"] = "Телефон — +992 и 9 цифр"
	}
	if !in.Consent {
		fields["consent"] = "Требуется согласие на обработку персональных данных"
	}
	if len(fields) > 0 {
		return SubmitResult{}, apierr.Validation("Проверьте данные заявки", fields)
	}

	var out SubmitResult
	err := s.repo.db.Transaction(func(tx *gorm.DB) error {
		if taken, err := s.repo.CenterNameExists(ctx, tx, name); err != nil {
			return err
		} else if taken {
			return apierr.Field("Центр с таким названием уже подключён", "centerName", "Название занято")
		}
		if dup, err := s.repo.PendingNameExists(ctx, tx, name); err != nil {
			return err
		} else if dup {
			return apierr.Field("Заявка с таким названием уже на рассмотрении", "centerName", "Заявка уже есть")
		}
		if dup, err := s.repo.PendingPhoneExists(ctx, tx, phone); err != nil {
			return err
		} else if dup {
			return apierr.Conflict("По этому телефону уже есть заявка на рассмотрении")
		}
		req := &Request{
			CenterName: name, City: city, Direction: direction, OwnerName: owner, Phone: phone,
			Email: strings.TrimSpace(in.Email), Comment: strings.TrimSpace(in.Comment),
			Status: StatusPending, CreatedAt: time.Now().UTC(),
		}
		if err := s.repo.Create(ctx, tx, req); err != nil {
			return err
		}
		out = SubmitResult{Number: "REQ-" + strconv.FormatInt(req.ID, 10), Phone: phone}
		// ПДн (имя/телефон) в журнал не кладём (security.md) — фиксируем факт заявки.
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: audit.Actor{Name: "Заявка на подключение", Role: "public"}, Action: "center.connect_requested",
			EntityType: "platform", After: map[string]any{"request": out.Number, "city": city},
			Reason: "Заявка центра на подключение",
		})
	})
	if err != nil {
		return SubmitResult{}, err
	}
	return out, nil
}

// Handler обслуживает публичный маршрут заявки на подключение.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик заявок.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// RegisterPublic подключает публичный маршрут (без токена).
func (h *Handler) RegisterPublic(r gin.IRoutes) {
	r.POST("/signup/connect-request", h.submit)
}

func (h *Handler) submit(c *gin.Context) {
	var in SubmitInput
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, apierr.New(apierr.CodeValidation, "Некорректное тело запроса"))
		return
	}
	res, err := h.svc.Submit(c.Request.Context(), in)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	httpx.OK(c, res)
}

// normalizePhone приводит номер к +992XXXXXXXXX (9 цифр); пустую строку — при невалидном вводе.
func normalizePhone(raw string) string {
	var b strings.Builder
	for _, r := range raw {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	d := b.String()
	switch {
	case len(d) == 9:
		return "+992" + d
	case len(d) == 12 && strings.HasPrefix(d, "992"):
		return "+" + d
	default:
		return ""
	}
}
