package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/acquiring"
)

// W8 (CTR-FIN-060): кнопку «Оплатить картой» клиент показывает по флагу onlinePay ребёнка —
// у центра ребёнка есть действующее подключение эквайринга.
func TestCTRFIN060_ChildOnlinePayFlag(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	var acc int64
	if err := db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99286"+time.Now().Format("150405.000000")[7:]).Scan(&acc).Error; err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, center, students[0], acc)
	svc := newParent(db)
	flag := func() bool {
		t.Helper()
		kids, err := svc.Children(context.Background(), acc)
		if err != nil || len(kids) != 1 {
			t.Fatalf("дети: %v %d", err, len(kids))
		}
		return kids[0].OnlinePay
	}
	if flag() {
		t.Fatal("без подключения эквайринга onlinePay = false")
	}
	if _, err := newAcquiring(db).CreateConnectionConfig(context.Background(), actor(), center,
		acquiring.ConnectionConfig{PaymentURL: "https://pay.example/checkout"}); err != nil {
		t.Fatalf("подключение: %v", err)
	}
	if !flag() {
		t.Fatal("с действующим подключением onlinePay = true")
	}
	mustExecSQL(t, db, `UPDATE acquiring_connections SET active = false WHERE center_id = ?`, center)
	if flag() {
		t.Fatal("выключенное подключение: onlinePay = false")
	}
}
