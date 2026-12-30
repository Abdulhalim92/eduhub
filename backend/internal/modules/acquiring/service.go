// Package acquiring — эквайринг центра (INT-ACQ-010, CTR-FIN-060): подключения с ключом подписи,
// публичный вебхук с проверкой подписи до любой записи, идемпотентность по event_id, создание платежа
// «Принят» от системного актора и очередь неразобранных. Секрет подписи шифруется (NFR-SEC-040).
package acquiring

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"github.com/line/eduhub-backend/pkg/secretbox"
	"gorm.io/gorm"
)

// PaymentRecorder создаёт платёж эквайринга в переданной транзакции (реализует cashier.Service).
type PaymentRecorder interface {
	RecordAcquiringPayment(ctx context.Context, tx *gorm.DB, centerID, studentID int64, groupID *int64, amount money.Somoni, cardLast4 string) (int64, bool, error)
	RecordAcquiringChargePayment(ctx context.Context, tx *gorm.DB, centerID, chargeID int64, amount money.Somoni, cardLast4 string) (int64, error)
}

// systemActor — актор журнала безопасности для отклонённых вебхуков.
var systemActor = audit.Actor{Name: "Эквайринг", Role: "Система", Device: "webhook"}

// Service реализует операции эквайринга.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
	recorder  PaymentRecorder
	idem      *idempotency.Store
	audit     *audit.Recorder
	key       []byte
	provider  Provider
}

// NewService создаёт сервис эквайринга со StubProvider (реальный — после выбора провайдера, Q-006).
func NewService(repo *Repository, guardians Guardians, recorder PaymentRecorder, idem *idempotency.Store, rec *audit.Recorder, key []byte) *Service {
	return &Service{repo: repo, guardians: guardians, recorder: recorder, idem: idem, audit: rec, key: key, provider: StubProvider{}}
}

// CreateConnection заводит подключение эквайринга: генерит публичный токен и секрет подписи, шифрует
// секрет и сохраняет. Секрет возвращается один раз — больше его узнать нельзя.
func (s *Service) CreateConnection(ctx context.Context, actor audit.Actor, centerID int64) (ConnectionDTO, error) {
	return s.CreateConnectionConfig(ctx, actor, centerID, ConnectionConfig{})
}

// CreateConnectionConfig заводит подключение с адресом страницы оплаты и форматом вебхука провайдера
// (CTR-FIN-060: формат задаётся настройкой, а не кодом). Секрет подписи возвращается один раз.
func (s *Service) CreateConnectionConfig(ctx context.Context, actor audit.Actor, centerID int64, cfg ConnectionConfig) (ConnectionDTO, error) {
	if err := validateConfig(cfg); err != nil {
		return ConnectionDTO{}, err
	}
	if err := s.repo.CenterExists(ctx, centerID); err != nil {
		return ConnectionDTO{}, err
	}
	token, err := randomToken(16)
	if err != nil {
		return ConnectionDTO{}, err
	}
	secret, err := randomToken(32)
	if err != nil {
		return ConnectionDTO{}, err
	}
	enc, err := secretbox.Seal(s.key, []byte(secret))
	if err != nil {
		return ConnectionDTO{}, apierr.New(apierr.CodeInternal, "Не удалось сохранить ключ эквайринга")
	}
	provider := "stub"
	if len(cfg.WebhookFormat) > 0 || cfg.PaymentURL != "" {
		provider = "generic"
	}
	format := cfg.WebhookFormat
	if format == nil {
		format = map[string]string{}
	}
	conn := &Connection{CenterID: centerID, ConnToken: token, SecretEnc: enc, Provider: provider, Active: true,
		PaymentURL: cfg.PaymentURL, WebhookFormat: format, CreatedAt: time.Now().UTC()}
	if err := s.repo.CreateConnection(ctx, conn); err != nil {
		return ConnectionDTO{}, err
	}
	if err := s.audit.Log(ctx, s.repo.DB(), audit.Event{
		Actor: actor, Action: "acquiring.connection_created", EntityType: "center", EntityID: strconv.FormatInt(centerID, 10),
		After: map[string]any{"connection": conn.ID, "token": token}, Reason: "Подключён эквайринг",
	}); err != nil {
		return ConnectionDTO{}, err
	}
	dto := connectionToDTO(conn)
	dto.Secret = secret
	return dto, nil
}

// ListConnections возвращает подключения центра (без секретов).
func (s *Service) ListConnections(ctx context.Context, centerID int64) ([]ConnectionDTO, error) {
	conns, err := s.repo.ListConnections(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]ConnectionDTO, 0, len(conns))
	for i := range conns {
		out = append(out, connectionToDTO(&conns[i]))
	}
	return out, nil
}

// HandleWebhook обрабатывает вебхук эквайринга: центр определяется по conn_token, подпись проверяется
// до любой записи платежа, обработка идемпотентна по event_id. Совпадение по ученику → платёж «Принят»;
// иначе → очередь unmatched.
func (s *Service) HandleWebhook(ctx context.Context, connToken string, body []byte, sig string) (WebhookResult, error) {
	conn, err := s.repo.ByToken(ctx, connToken)
	if err != nil {
		return WebhookResult{}, err
	}
	secret, err := secretbox.Open(s.key, conn.SecretEnc)
	if err != nil {
		// Сбой доступа к ключу на денежном контуре фиксируем в журнале безопасности.
		_ = s.audit.Log(ctx, s.repo.DB(), audit.Event{
			Actor: systemActor, Action: "security.webhook_rejected", EntityType: "center", EntityID: strconv.FormatInt(conn.CenterID, 10),
			After: map[string]any{"connection": connToken, "reason": "key_unavailable"}, Reason: "Не удалось расшифровать ключ эквайринга",
		})
		return WebhookResult{}, apierr.New(apierr.CodeInternal, "Ключ эквайринга недоступен")
	}
	if !s.provider.Verify(secret, body, sig) {
		// Журнал безопасности; платёж не создаётся.
		_ = s.audit.Log(ctx, s.repo.DB(), audit.Event{
			Actor: systemActor, Action: "security.webhook_rejected", EntityType: "center", EntityID: strconv.FormatInt(conn.CenterID, 10),
			After: map[string]any{"connection": connToken}, Reason: "Неверная подпись вебхука эквайринга",
		})
		return WebhookResult{}, apierr.New(apierr.CodeUnauthorized, "Неверная подпись вебхука")
	}

	p, err := parseWebhook(body, conn.WebhookFormat)
	if err != nil {
		return WebhookResult{}, err
	}
	if p.EventID == "" {
		return WebhookResult{}, apierr.Field("Отсутствует идентификатор события", "eventId", "Обязателен")
	}
	if p.OrderRef == "" && p.Amount < money.FromSomoni(1) {
		return WebhookResult{}, apierr.Field("Сумма платежа — минимум 1 сомони", "amount", "Минимум 1")
	}

	return idempotency.Do(ctx, s.repo.DB(), s.idem, "acquiring.webhook:"+connToken, p.EventID, func(tx *gorm.DB) (WebhookResult, error) {
		if p.OrderRef != "" { // онлайн-оплата начисления по намерению (CTR-FIN-060)
			return s.payIntent(ctx, tx, conn, p, body)
		}
		paymentID, matched, err := s.recorder.RecordAcquiringPayment(ctx, tx, conn.CenterID, p.StudentID, p.GroupID, p.Amount, p.CardLast4)
		if err != nil {
			return WebhookResult{}, err
		}
		if !matched {
			u := &Unmatched{
				CenterID: conn.CenterID, ConnToken: connToken, EventID: p.EventID, AmountDiram: p.Amount,
				StudentRef: strconv.FormatInt(p.StudentID, 10), Payload: string(body), CreatedAt: time.Now().UTC(),
			}
			if err := s.repo.InsertUnmatched(ctx, tx, u); err != nil {
				return WebhookResult{}, err
			}
			return WebhookResult{Matched: false}, nil
		}
		return WebhookResult{Matched: true, PaymentID: paymentID}, nil
	})
}

// ListUnmatched возвращает неразобранные платежи центра.
func (s *Service) ListUnmatched(ctx context.Context, centerID int64) ([]UnmatchedDTO, error) {
	rows, err := s.repo.ListUnmatched(ctx, centerID)
	if err != nil {
		return nil, err
	}
	out := make([]UnmatchedDTO, 0, len(rows))
	for i := range rows {
		out = append(out, unmatchedToDTO(&rows[i]))
	}
	return out, nil
}

// randomToken возвращает hex случайных n байт.
func randomToken(n int) (string, error) {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("acquiring: random: %w", err)
	}
	return hex.EncodeToString(b), nil
}
