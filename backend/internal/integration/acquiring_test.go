package integration_test

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/acquiring"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

var acqKey = []byte("test-acquiring-master-key-32bytes!!")[:32]

func newAcquiring(db *gorm.DB) *acquiring.Service {
	cash := cashier.NewService(cashier.NewRepository(db), audit.New(), idempotency.New(db))
	return acquiring.NewService(acquiring.NewRepository(db), identity.NewRepository(db), cash, idempotency.New(db), audit.New(), acqKey)
}

func sign(secret, body string) string {
	m := hmac.New(sha256.New, []byte(secret))
	m.Write([]byte(body))
	return hex.EncodeToString(m.Sum(nil))
}

func acqPaymentCount(t *testing.T, db *gorm.DB, centerID int64) int64 {
	t.Helper()
	var n int64
	if err := db.Table("payments").Where("center_id = ? AND method = ?", centerID, cashier.MethodAcquiring).Count(&n).Error; err != nil {
		t.Fatalf("count acq payments: %v", err)
	}
	return n
}

// TestINT_ACQ_010_MatchedPayment — валидная подпись + известный ученик → платёж «Принят» (acq) от
// системного актора; запись в аудит payment.accepted.
func TestINT_ACQ_010_MatchedPayment(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	body := fmt.Sprintf(`{"eventId":"evt-1","amount":300,"studentId":%d,"cardLast4":"4321"}`, students[0])

	res, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), sign(conn.Secret, body))
	if err != nil {
		t.Fatalf("вебхук: %v", err)
	}
	if !res.Matched || res.PaymentID == 0 {
		t.Fatalf("платёж должен быть создан: %+v", res)
	}
	if acqPaymentCount(t, db, center) != 1 {
		t.Fatalf("ожидался 1 acq-платёж, got %d", acqPaymentCount(t, db, center))
	}
	var row struct {
		Method string
		Status string
	}
	db.Raw("SELECT method, status FROM payments WHERE id = ?", res.PaymentID).Scan(&row)
	if row.Method != cashier.MethodAcquiring || row.Status != cashier.PayPaid {
		t.Fatalf("платёж должен быть acq/paid: %s/%s", row.Method, row.Status)
	}
	if auditCount(t, db, "payment.accepted") != 1 {
		t.Fatal("должна быть запись аудита payment.accepted")
	}
}

// TestINT_ACQ_010_BadSignature — неверная подпись: UNAUTHORIZED, платёж не создан, запись в журнал
// безопасности.
func TestINT_ACQ_010_BadSignature(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	body := fmt.Sprintf(`{"eventId":"evt-2","amount":300,"studentId":%d}`, students[0])

	if _, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), "deadbeef"); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("неверная подпись должна давать UNAUTHORIZED, got %v", err)
	}
	if acqPaymentCount(t, db, center) != 0 {
		t.Fatal("при неверной подписи платёж не должен создаваться")
	}
	if auditCount(t, db, "security.webhook_rejected") != 1 {
		t.Fatal("должна быть запись в журнал безопасности")
	}
}

// TestINT_ACQ_010_IdempotentEvent — повтор event_id создаёт платёж один раз.
func TestINT_ACQ_010_IdempotentEvent(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	body := fmt.Sprintf(`{"eventId":"evt-dup","amount":300,"studentId":%d}`, students[0])
	sig := sign(conn.Secret, body)

	r1, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), sig)
	if err != nil {
		t.Fatal(err)
	}
	r2, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), sig)
	if err != nil {
		t.Fatalf("повтор вебхука: %v", err)
	}
	if r1.PaymentID != r2.PaymentID {
		t.Fatalf("повтор event_id должен вернуть тот же платёж: %d / %d", r1.PaymentID, r2.PaymentID)
	}
	if acqPaymentCount(t, db, center) != 1 {
		t.Fatalf("повтор event_id не должен дублировать платёж, got %d", acqPaymentCount(t, db, center))
	}
}

// TestINT_ACQ_010_UnmatchedQueued — нет совпадения по ученику → unmatched в очередь, платежа нет.
func TestINT_ACQ_010_UnmatchedQueued(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	body := `{"eventId":"evt-x","amount":300,"studentId":999999}`

	res, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), sign(conn.Secret, body))
	if err != nil {
		t.Fatal(err)
	}
	if res.Matched {
		t.Fatal("неизвестный ученик не должен давать платёж")
	}
	if acqPaymentCount(t, db, center) != 0 {
		t.Fatal("платёж не должен создаваться для unmatched")
	}
	un, err := acq.ListUnmatched(ctx, center)
	if err != nil || len(un) != 1 {
		t.Fatalf("должна быть одна запись unmatched: %+v / %v", un, err)
	}
}

// TestINT_ACQ_010_BlockedCenterStillRecords — платёж от системного актора создаётся и в blocked-центре (A13).
func TestINT_ACQ_010_BlockedCenterStillRecords(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	if err := db.Exec("UPDATE centers SET status = 'blocked' WHERE id = ?", center).Error; err != nil {
		t.Fatal(err)
	}
	body := fmt.Sprintf(`{"eventId":"evt-blk","amount":300,"studentId":%d}`, students[0])

	res, err := acq.HandleWebhook(ctx, conn.Token, []byte(body), sign(conn.Secret, body))
	if err != nil || !res.Matched {
		t.Fatalf("в blocked-центре платёж эквайринга должен создаваться (A13): %+v / %v", res, err)
	}
}

// TestINT_ACQ_010_UnknownConnection — неизвестное подключение → NOT_FOUND без раскрытия.
func TestINT_ACQ_010_UnknownConnection(t *testing.T) {
	db, _ := freshDB(t)
	acq := newAcquiring(db)
	ctx := context.Background()
	if _, err := acq.HandleWebhook(ctx, "no-such-conn", []byte(`{}`), "x"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("неизвестное подключение должно давать NOT_FOUND")
	}
}

// TestNFR_SEC_040_SecretEncryptedAtRest — секрет подписи в БД не хранится в открытом виде.
func TestNFR_SEC_040_SecretEncryptedAtRest(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	acq := newAcquiring(db)
	ctx := context.Background()

	conn, err := acq.CreateConnection(ctx, actor(), center)
	if err != nil {
		t.Fatal(err)
	}
	var enc []byte
	db.Raw("SELECT secret_enc FROM acquiring_connections WHERE conn_token = ?", conn.Token).Scan(&enc)
	if len(enc) == 0 {
		t.Fatal("шифртекст секрета должен быть сохранён")
	}
	if string(enc) == conn.Secret {
		t.Fatal("секрет не должен храниться в открытом виде")
	}
}
