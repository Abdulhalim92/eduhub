package acquiring

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// formatKeys — поля вебхука, путь к которым задаёт настройка подключения (по умолчанию путь = имя поля);
// paidValue — значение статуса «оплачено» (по умолчанию paid).
var formatKeys = map[string]bool{"eventId": true, "orderRef": true, "amount": true, "status": true, "paidValue": true,
	"cardLast4": true, "studentId": true, "groupId": true}

func validateConfig(c ConnectionConfig) error {
	fields := map[string]string{}
	if c.PaymentURL != "" {
		u, err := url.Parse(c.PaymentURL)
		if err != nil || u.Scheme != "https" || u.Host == "" {
			fields["paymentUrl"] = "Адрес страницы оплаты — https://…"
		}
	}
	for k, v := range c.WebhookFormat {
		if !formatKeys[k] || strings.TrimSpace(v) == "" || len(v) > 100 {
			fields["webhookFormat"] = "Поля формата: eventId, orderRef, amount, status, paidValue, cardLast4, studentId, groupId"
		}
	}
	if len(fields) > 0 {
		return apierr.Validation("Проверьте настройку эквайринга", fields)
	}
	return nil
}

// guardianCenter — центр ребёнка по активной опеке родителя; иначе 404.
func (s *Service) guardianCenter(ctx context.Context, accountID, studentID int64) (int64, error) {
	tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
	if err != nil {
		return 0, err
	}
	if !found {
		return 0, apierr.NotFound("Ребёнок не найден")
	}
	return tenant, nil
}

// CreatePayIntent — родитель запускает онлайн-оплату начисления ребёнка (CTR-FIN-060): намерение на остаток
// долга, номер заказа для провайдера и адрес страницы оплаты. Идемпотентно по Idempotency-Key. Ученик онлайн
// не платит (BR-036): маршрут — только родителю.
func (s *Service) CreatePayIntent(ctx context.Context, actor audit.Actor, accountID, studentID, chargeID int64, idemKey string) (IntentDTO, error) {
	return s.CreatePayIntentAmount(ctx, actor, accountID, studentID, chargeID, nil, idemKey)
}

// CreatePayIntentAmount — то же с суммой: nil — весь остаток долга; иначе от 1 сомони до остатка (частичная
// онлайн-оплата). Прежние неоплаченные намерения по этому начислению закрываются как «Истекло».
func (s *Service) CreatePayIntentAmount(ctx context.Context, actor audit.Actor, accountID, studentID, chargeID int64, amount *money.Somoni, idemKey string) (IntentDTO, error) {
	tenant, err := s.guardianCenter(ctx, accountID, studentID)
	if err != nil {
		return IntentDTO{}, err
	}
	scope := "acquiring.intent:" + strconv.FormatInt(tenant, 10) + ":" + strconv.FormatInt(accountID, 10)
	return idempotency.Do(ctx, s.repo.DB(), s.idem, scope, idemKey, func(tx *gorm.DB) (IntentDTO, error) {
		ch, found, err := s.repo.StudentCharge(ctx, tx, tenant, studentID, chargeID)
		if err != nil {
			return IntentDTO{}, err
		}
		if !found {
			return IntentDTO{}, apierr.NotFound("Начисление не найдено")
		}
		outstanding := ch.Total - ch.Paid
		if outstanding <= 0 {
			return IntentDTO{}, apierr.Conflict("Долг за этот месяц уже погашен")
		}
		pay := outstanding
		if amount != nil {
			if *amount < money.FromSomoni(1) || *amount > outstanding {
				return IntentDTO{}, apierr.Field("Сумма — от 1 сомони до остатка долга ("+outstanding.String()+")", "amount", "Не больше остатка долга")
			}
			pay = *amount
		}
		conn, err := s.repo.ActiveConnection(ctx, tx, tenant)
		if err != nil {
			return IntentDTO{}, err
		}
		if conn == nil {
			return IntentDTO{}, apierr.Conflict("Онлайн-оплата в этом центре не подключена")
		}
		ref, err := randomToken(12)
		if err != nil {
			return IntentDTO{}, err
		}
		if err := s.repo.ExpireOpenIntents(ctx, tx, chargeID, accountID); err != nil {
			return IntentDTO{}, err
		}
		now := time.Now().UTC()
		expires := now.Add(IntentTTL)
		in := Intent{CenterID: tenant, ConnectionID: conn.ID, ChargeID: chargeID, StudentID: studentID, PayerAccountID: accountID,
			Amount: pay, OrderRef: ref, Status: IntentCreated, CreatedAt: now, ExpiresAt: &expires}
		if err := s.repo.CreateIntent(ctx, tx, &in); err != nil {
			return IntentDTO{}, err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "acquiring.intent.created", EntityType: "center",
			EntityID: strconv.FormatInt(tenant, 10), After: map[string]any{"intent": in.ID, "charge": chargeID, "student": studentID, "amount": pay}}); err != nil {
			return IntentDTO{}, err
		}
		return intentToDTO(in, conn.PaymentURL), nil
	})
}

// GetIntent — статус намерения оплаты для родителя.
func (s *Service) GetIntent(ctx context.Context, accountID, studentID, intentID int64) (IntentDTO, error) {
	if _, err := s.guardianCenter(ctx, accountID, studentID); err != nil {
		return IntentDTO{}, err
	}
	in, err := s.repo.PayerIntent(ctx, accountID, studentID, intentID)
	if err != nil {
		return IntentDTO{}, err
	}
	if in == nil {
		return IntentDTO{}, apierr.NotFound("Оплата не найдена")
	}
	if in.Status == IntentCreated && in.ExpiresAt != nil && time.Now().UTC().After(*in.ExpiresAt) {
		in.Status = IntentExpired
		if err := s.repo.ExpireIntent(ctx, in.ID); err != nil {
			return IntentDTO{}, err
		}
	}
	paymentURL, err := s.repo.PaymentURL(ctx, in.ConnectionID)
	if err != nil {
		return IntentDTO{}, err
	}
	return intentToDTO(*in, paymentURL), nil
}

// parsedWebhook — поля вебхука, извлечённые по формату подключения.
type parsedWebhook struct {
	EventID   string
	OrderRef  string
	Amount    money.Somoni
	Paid      bool
	CardLast4 string
	StudentID int64
	GroupID   *int64
}

// lookup — значение по пути «a.b.c» в разобранном JSON.
func lookup(doc map[string]any, path string) (any, bool) {
	var cur any = doc
	for _, part := range strings.Split(path, ".") {
		m, ok := cur.(map[string]any)
		if !ok {
			return nil, false
		}
		if cur, ok = m[part]; !ok {
			return nil, false
		}
	}
	return cur, true
}

func asString(v any) string {
	switch x := v.(type) {
	case string:
		return x
	case json.Number:
		return x.String()
	case nil:
		return ""
	default:
		return fmt.Sprint(x)
	}
}

// parseWebhook извлекает поля по формату подключения (путь по умолчанию — имя поля); статус без поля в теле —
// «оплачено» (прежний формат вебхука без статуса).
func parseWebhook(body []byte, format map[string]string) (parsedWebhook, error) {
	dec := json.NewDecoder(strings.NewReader(string(body)))
	dec.UseNumber()
	var doc map[string]any
	if err := dec.Decode(&doc); err != nil {
		return parsedWebhook{}, apierr.New(apierr.CodeValidation, "Некорректное тело вебхука")
	}
	path := func(key string) string {
		if p, ok := format[key]; ok && p != "" {
			return p
		}
		return key
	}
	get := func(key string) (string, bool) {
		v, ok := lookup(doc, path(key))
		return asString(v), ok
	}
	var out parsedWebhook
	out.EventID, _ = get("eventId")
	out.OrderRef, _ = get("orderRef")
	out.CardLast4, _ = get("cardLast4")
	if raw, ok := get("amount"); ok && raw != "" {
		amt, err := money.ParseSomoni(raw)
		if err != nil {
			return parsedWebhook{}, apierr.Field("Некорректная сумма платежа", "amount", "Сомони, не более двух знаков")
		}
		out.Amount = amt
	}
	paidValue := "paid"
	if v, ok := format["paidValue"]; ok && v != "" {
		paidValue = v
	}
	status, hasStatus := get("status")
	out.Paid = !hasStatus || strings.EqualFold(status, paidValue)
	if raw, ok := get("studentId"); ok && raw != "" {
		id, err := strconv.ParseInt(raw, 10, 64)
		if err != nil {
			return parsedWebhook{}, apierr.Field("Некорректный ученик", "studentId", "Число")
		}
		out.StudentID = id
	}
	if raw, ok := get("groupId"); ok && raw != "" {
		if id, err := strconv.ParseInt(raw, 10, 64); err == nil {
			out.GroupID = &id
		}
	}
	return out, nil
}

// payIntent — вебхук по номеру заказа: оплачено — платёж «Принят» с распределением на начисление, намерение
// «Оплачено»; отказ — «Не оплачено». Уже оплаченное намерение второй платёж не создаёт.
func (s *Service) payIntent(ctx context.Context, tx *gorm.DB, conn *Connection, p parsedWebhook, body []byte) (WebhookResult, error) {
	in, err := s.repo.IntentByOrderForUpdate(ctx, tx, conn.CenterID, p.OrderRef)
	if err != nil {
		return WebhookResult{}, err
	}
	if in == nil {
		u := &Unmatched{CenterID: conn.CenterID, ConnToken: conn.ConnToken, EventID: p.EventID, AmountDiram: p.Amount,
			StudentRef: "order:" + p.OrderRef, Payload: string(body), CreatedAt: time.Now().UTC()}
		if err := s.repo.InsertUnmatched(ctx, tx, u); err != nil {
			return WebhookResult{}, err
		}
		return WebhookResult{Matched: false}, nil
	}
	if in.Status == IntentPaid {
		return WebhookResult{Matched: true, PaymentID: *in.PaymentID}, nil
	}
	// Истёкшее намерение тоже оплачивается, если провайдер прислал «оплачено»: деньги уже у центра (BR-026).
	if !p.Paid {
		if in.Status == IntentExpired {
			return WebhookResult{Matched: true}, nil
		}
		in.Status = IntentFailed
		if err := s.repo.SaveIntent(ctx, tx, in); err != nil {
			return WebhookResult{}, err
		}
		return WebhookResult{Matched: true}, nil
	}
	amount := p.Amount
	if amount <= 0 {
		amount = in.Amount // провайдер без суммы в вебхуке — сумма намерения
	}
	pid, err := s.recorder.RecordAcquiringChargePayment(ctx, tx, conn.CenterID, in.ChargeID, amount, p.CardLast4)
	if err != nil {
		return WebhookResult{}, err
	}
	now := time.Now().UTC()
	in.Status, in.PaymentID, in.PaidAt = IntentPaid, &pid, &now
	if err := s.repo.SaveIntent(ctx, tx, in); err != nil {
		return WebhookResult{}, err
	}
	return WebhookResult{Matched: true, PaymentID: pid}, nil
}
