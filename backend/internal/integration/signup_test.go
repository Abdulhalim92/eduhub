package integration_test

import (
	"context"
	"fmt"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/signup"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

func newSignup(db *gorm.DB) *signup.Service {
	return signup.NewService(signup.NewRepository(db), audit.New())
}

// TestConnectRequestSubmit — заявка центра на подключение (PLT-CTR-070): валидация обязательных полей и
// согласия; дедуп по названию (подключённый центр / заявка на рассмотрении) и по телефону.
func TestConnectRequestSubmit(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	var centerName string
	db.Raw("SELECT name FROM centers WHERE id = ?", center).Scan(&centerName)
	svc := newSignup(db)
	ctx := context.Background()

	valid := signup.SubmitInput{CenterName: "Новый Центр", City: "Душанбе", Direction: "Математика", OwnerName: "Иван Иванов", Phone: "+992 90 111 22 33", Consent: true}

	// Без согласия — валидация.
	noConsent := valid
	noConsent.Consent = false
	if _, err := svc.Submit(ctx, noConsent); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("заявка без согласия должна отклоняться")
	}
	// Название совпадает с подключённым центром — отказ.
	dupCenter := valid
	dupCenter.CenterName = centerName
	if _, err := svc.Submit(ctx, dupCenter); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("название подключённого центра должно отклоняться")
	}

	// Валидная заявка — номер и нормализованный телефон.
	res, err := svc.Submit(ctx, valid)
	if err != nil || res.Number == "" || res.Phone != "+992901112233" {
		t.Fatalf("валидная заявка: %+v / %v", res, err)
	}

	// Тот же телефон — одна заявка на рассмотрении (конфликт).
	samePhone := valid
	samePhone.CenterName = "Другой Центр"
	if _, err := svc.Submit(ctx, samePhone); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторная заявка по тому же телефону должна давать конфликт")
	}
	// То же название заявки на рассмотрении (другой телефон) — отказ.
	sameName := valid
	sameName.Phone = "+992 90 222 33 44"
	if _, err := svc.Submit(ctx, sameName); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("название заявки на рассмотрении должно отклоняться")
	}
}

// TestConnectRequestReview — очередь заявок у SuperAdmin (PLT-CTR-070): одобрение создаёт центр и
// переводит заявку в processed; отклонение — в declined с причиной; повторная обработка — конфликт.
func TestConnectRequestReview(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	cen := centers.NewService(centers.NewRepository(db), audit.New())
	cen.SetAdminProvisioner(newAuth(db))
	svc := newSignup(db)
	svc.SetConnector(cen)
	ctx := context.Background()

	pageAll := httpx.Page{Page: 1, PageSize: 100}
	reqID := func(phone string) int64 {
		var id int64
		db.Raw("SELECT id FROM connect_requests WHERE phone = ?", phone).Scan(&id)
		return id
	}

	// Заявка на одобрение.
	if _, err := svc.Submit(ctx, signup.SubmitInput{CenterName: "Центр Альфа", City: "Душанбе", Direction: "Математика", OwnerName: "Иван Иванов", Phone: "+992 90 111 22 33", Consent: true}); err != nil {
		t.Fatalf("заявка 1: %v", err)
	}
	id1 := reqID("+992901112233")

	list, err := svc.List(ctx, signup.StatusPending, pageAll)
	if err != nil || list.Total != 1 || list.Items[0].Number != fmt.Sprintf("REQ-%d", id1) {
		t.Fatalf("очередь pending: %+v / %v", list, err)
	}

	// Одобрение создаёт центр и переводит заявку в processed со ссылкой на центр.
	res, err := svc.Approve(ctx, actor(), id1, signup.ApproveInput{AdminLogin: "alfa"})
	if err != nil || res.Center.Status != "active" || res.Login != "alfa" {
		t.Fatalf("одобрение: %+v / %v", res, err)
	}
	if list, _ := svc.List(ctx, signup.StatusPending, pageAll); list.Total != 0 {
		t.Fatalf("после одобрения pending должно быть пусто: %+v", list)
	}
	var status string
	var centerID *int64
	if err := db.Raw("SELECT status, center_id FROM connect_requests WHERE id = ?", id1).Row().Scan(&status, &centerID); err != nil {
		t.Fatal(err)
	}
	if status != signup.StatusProcessed || centerID == nil || *centerID != res.Center.ID {
		t.Fatalf("заявка не отмечена processed с центром: %s / %v", status, centerID)
	}
	// Повторное одобрение — конфликт.
	if _, err := svc.Approve(ctx, actor(), id1, signup.ApproveInput{AdminLogin: "alfa2"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("повторное одобрение должно давать конфликт")
	}

	// Заявка на отклонение.
	if _, err := svc.Submit(ctx, signup.SubmitInput{CenterName: "Центр Бета", City: "Худжанд", Direction: "Английский", OwnerName: "Пётр Петров", Phone: "+992 90 222 33 44", Consent: true}); err != nil {
		t.Fatalf("заявка 2: %v", err)
	}
	id2 := reqID("+992902223344")
	// Без причины — валидация.
	if err := svc.Decline(ctx, actor(), id2, "  "); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("отклонение без причины должно отклоняться")
	}
	if err := svc.Decline(ctx, actor(), id2, "Нет лицензии"); err != nil {
		t.Fatalf("отклонение: %v", err)
	}
	// Одобрить отклонённую нельзя.
	if _, err := svc.Approve(ctx, actor(), id2, signup.ApproveInput{AdminLogin: "beta"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("одобрение отклонённой заявки должно давать конфликт")
	}
	// Несуществующая заявка — не найдено.
	if _, err := svc.Approve(ctx, actor(), 999999, signup.ApproveInput{AdminLogin: "x"}); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("одобрение несуществующей заявки — NOT_FOUND")
	}
}
