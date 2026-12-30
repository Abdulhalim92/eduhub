// Счета, платежи центров и SMS-пакеты платформы.

package main

import (
	"context"
	"fmt"
	"log/slog"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/ledger"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/sms"
	"gorm.io/gorm"
)

// seedBilling добавляет демо-счета и проводки по балансу (как в api.js). Идемпотентно:
// если счета уже есть — пропускает.
func seedBilling(ctx context.Context, db *gorm.DB) error {
	var n int64
	if err := db.WithContext(ctx).Table("invoices").Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		slog.Info("billing seed skipped (invoices exist)")
		return nil
	}
	ago := func(d int) time.Time { return time.Now().UTC().AddDate(0, 0, -d) }
	admin := billing.ActorRef{Name: "Алексей К.", Role: "SuperAdmin"}

	due1042, paid1042 := ago(-2), ago(3)
	due1043, reminded1043 := ago(2), ago(4)
	invoices := []billing.Invoice{
		{
			ID: "INV-1042", CenterID: 1, Kind: billing.KindRenewal, Purpose: "Подписка Бизнес (1 мес)",
			AmountDiram: som(1800), Status: billing.StatusPaid, IssuedAt: ago(5), DueAt: &due1042, PaidAt: &paid1042,
			PaidVia: ptrStr("manual"), Method: ptrStr("Безнал (Р/С)"), Channel: ptrStr("bank"), Reference: "ПП № 18",
			Payment: &billing.Payment{Channel: "bank", Method: "Безнал (Р/С)", Reference: "ПП № 18", ReceivedAmount: 1800, ReceivedOn: ago(3).Format("2006-01-02"), Via: "manual", ConfirmedBy: admin},
		},
		{
			ID: "INV-1043", CenterID: 3, Kind: billing.KindCourse, CourseID: ptrI64(2), Purpose: "Курс: Подготовка к НЦТ",
			AmountDiram: som(1500), Status: billing.StatusPending, IssuedAt: ago(9), DueAt: &due1043, RemindedAt: &reminded1043,
		},
		{
			ID: "INV-1044", CenterID: 2, Kind: billing.KindTrial, Purpose: "Триал: Бизнес (30 дней)",
			AmountDiram: som(0), Status: billing.StatusTrial, IssuedAt: ago(10), Method: ptrStr("Промокод START30"), Channel: ptrStr("promo"),
		},
	}
	if err := db.WithContext(ctx).Create(&invoices).Error; err != nil {
		return err
	}

	events := []billing.Event{
		{InvoiceID: "INV-1042", At: ago(5), Type: "issued", ActorName: admin.Name, ActorRole: admin.Role, Text: "Счёт выставлен"},
		{InvoiceID: "INV-1042", At: ago(3), Type: "paid", ActorName: admin.Name, ActorRole: admin.Role, Text: "Оплата подтверждена вручную: Безнал (Р/С) · ПП № 18"},
		{InvoiceID: "INV-1042", At: ago(3), Type: "applied", ActorName: admin.Name, ActorRole: admin.Role, Text: "Подписка продлена на 30 дней"},
		{InvoiceID: "INV-1043", At: ago(9), Type: "issued", ActorName: admin.Name, ActorRole: admin.Role, Text: "Счёт выставлен"},
		{InvoiceID: "INV-1043", At: ago(4), Type: "reminded", ActorName: admin.Name, ActorRole: admin.Role, Text: "Напоминание отправлено владельцу центра"},
		{InvoiceID: "INV-1044", At: ago(10), Type: "issued", ActorName: admin.Name, ActorRole: admin.Role, Text: "Триал активирован по промокоду START30"},
	}
	if err := db.WithContext(ctx).Create(&events).Error; err != nil {
		return err
	}

	// По две проводки на центр (пополнение и списание), итог = текущий баланс (как в api.js).
	var entries []ledger.Entry
	for _, s := range centerData() {
		top := s.balance
		if top < 0 {
			top = 0
		}
		top += 200
		charge := top - s.balance
		entries = append(entries,
			ledger.Entry{CenterID: s.id, At: ago(20), Type: "topup", AmountDiram: som(top), BalanceAfterDiram: som(top), Method: "Безнал (Р/С)", Reference: "ПП № " + strconv.FormatInt(100+s.id, 10), ActorName: admin.Name},
			ledger.Entry{CenterID: s.id, At: ago(12), Type: "charge", AmountDiram: som(-charge), BalanceAfterDiram: som(s.balance), Method: "Списание с баланса на платформе", Reference: "Подписка (1 мес)", ActorName: admin.Name},
		)
	}
	if err := db.WithContext(ctx).Create(&entries).Error; err != nil {
		return err
	}
	slog.Info("billing seed done", "invoices", len(invoices), "ledger", len(entries))
	return nil
}

func seedSMS(ctx context.Context, db *gorm.DB) error {
	var n int64
	if err := db.WithContext(ctx).Table("sms_packages").Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		slog.Info("sms seed skipped (packages exist)")
		return nil
	}
	packages := []sms.Package{
		{ID: "sms500", SMS: 500, PriceDiram: som(120), Description: "Базовый пакет для небольших центров", Active: true},
		{ID: "sms1000", SMS: 1000, PriceDiram: som(210), Description: "Популярный пакет для активных групп", Active: true},
		{ID: "sms5000", SMS: 5000, PriceDiram: som(900), Description: "Выгодный пакет для крупных сетей", Active: true},
	}
	if err := db.WithContext(ctx).Create(&packages).Error; err != nil {
		return err
	}
	pkgPrice := map[string]int64{"sms500": 120, "sms1000": 210, "sms5000": 900}
	pkgCount := map[string]int{"sms500": 500, "sms1000": 1000, "sms5000": 5000}
	type saleSeed struct {
		centerID          int64
		packageID         string
		remaining, days   int
		method, reference string
	}
	seeds := []saleSeed{
		{1, "sms1000", 820, 6, "Списание с баланса на платформе", "Подписка"},
		{3, "sms5000", 3400, 11, "Безнал (Р/С)", "ПП № 211"},
		{2, "sms500", 45, 3, "Перевод на карту", "4821"},
		{4, "sms1000", 950, 19, "Безнал (Р/С)", "ПП № 198"},
		{5, "sms500", 310, 8, "Наличные", "ПКО № 31"},
		{6, "sms1000", 130, 14, "Безнал (Р/С)", "ПП № 187"},
		{18, "sms500", 500, 2, "Списание с баланса на платформе", "SMS-пакет 500"},
		{20, "sms5000", 4700, 5, "Безнал (Р/С)", "ПП № 230"},
		{26, "sms5000", 1200, 24, "Безнал (Р/С)", "ПП № 176"},
		{27, "sms1000", 60, 21, "Наличные", "ПКО № 28"},
	}
	sales := make([]sms.Sale, 0, len(seeds))
	for i, s := range seeds {
		sales = append(sales, sms.Sale{
			ID: fmt.Sprintf("SMS-%d", 2040+i), CenterID: s.centerID, PackageID: s.packageID, SMS: pkgCount[s.packageID],
			Remaining: s.remaining, PriceDiram: som(pkgPrice[s.packageID]), BoughtAt: time.Now().UTC().AddDate(0, 0, -s.days),
			Status: "paid", Method: s.method, Reference: s.reference, ActorName: "Алексей К.",
		})
	}
	if err := db.WithContext(ctx).Create(&sales).Error; err != nil {
		return err
	}
	slog.Info("sms seed done", "packages", len(packages), "sales", len(sales))
	return nil
}
