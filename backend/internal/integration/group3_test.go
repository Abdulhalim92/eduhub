package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/settings"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// PLT-CTR-020: подключение центра создаёт центр на «Старт» и выдаёт логин+одноразовый пароль админа.
func TestCTR_CTR_020_ConnectCenter(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	c := centers.NewService(centers.NewRepository(db), audit.New())
	authSvc := newAuth(db)
	c.SetAdminProvisioner(authSvc)
	ctx := context.Background()

	in := centers.ConnectInput{Name: "Новый Центр", City: "Душанбе", Owner: "Иван Иванов", Phone: "+992 90 111 22 33", AdminLogin: "newcenter"}
	res, err := c.Connect(ctx, actor(), in)
	if err != nil {
		t.Fatalf("подключение центра: %v", err)
	}
	if res.Center.Plan != "Старт" || res.Center.Status != "active" {
		t.Fatalf("центр должен быть на «Старт»/active: %+v", res.Center)
	}
	if res.Login != "newcenter" || len([]rune(res.Password)) < 8 {
		t.Fatalf("ожидались логин и одноразовый пароль: %q / %q", res.Login, res.Password)
	}

	// Выданными логином и паролем админ входит и обязан сменить пароль; центр — его.
	sess, err := authSvc.Login(ctx, auth.LoginRequest{Login: "newcenter", Password: res.Password})
	if err != nil {
		t.Fatalf("вход админа выданным паролем: %v", err)
	}
	if !sess.MustChange || sess.CenterID == nil || *sess.CenterID != res.Center.ID {
		t.Fatalf("сессия админа некорректна: %+v", sess)
	}

	// Занятое имя — VALIDATION с fields.name до создания (критерий 1).
	dup := centers.ConnectInput{Name: "Новый Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 02", AdminLogin: "other"}
	if _, err := c.Connect(ctx, actor(), dup); asAPIError(t, err).Fields["name"] == "" {
		t.Fatal("занятое имя центра должно давать VALIDATION с fields.name")
	}
	// Занятый логин админа — ошибка валидации.
	busy := centers.ConnectInput{Name: "Ещё Центр", City: "Д", Owner: "И", Phone: "+992 90 000 00 03", AdminLogin: "newcenter"}
	if _, err := c.Connect(ctx, actor(), busy); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("занятый логин админа должен давать VALIDATION")
	}
}

// PLT-CTR-060 (Q-022): состав центра (группы/ученики/сотрудники) для SuperAdmin — с телефонами.
func TestCTR_CTR_060_People(t *testing.T) {
	db, _ := freshDB(t)
	cab, center, _, _, students := journalGroup(t, db) // 1 группа, 1 преподаватель, 2 ученика
	ctx := context.Background()

	res, err := cab.People(ctx, center)
	if err != nil {
		t.Fatalf("состав центра: %v", err)
	}
	if len(res.Groups) != 1 || res.Groups[0].Members != len(students) || res.Groups[0].Teacher == "" {
		t.Fatalf("группы: %+v", res.Groups)
	}
	if len(res.Students) != len(students) {
		t.Fatalf("учеников ожидалось %d: %+v", len(students), res.Students)
	}
	if len(res.Staff) != 1 || res.Staff[0].Role == "" {
		t.Fatalf("сотрудники: %+v", res.Staff)
	}
	// Q-022: SuperAdmin видит телефоны учеников и сотрудников.
	if res.Students[0].Phone == "" {
		t.Fatalf("ожидался телефон ученика (Q-022): %+v", res.Students[0])
	}
	if res.Staff[0].Phone == "" {
		t.Fatalf("ожидался телефон сотрудника (Q-022): %+v", res.Staff[0])
	}
}

// PLT-DSH: адресное предложение ставит оффер высшего тарифа; DTO центра отдаёт {planId, planName}.
func TestCenterOffer(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	c := centers.NewService(centers.NewRepository(db), audit.New())
	ctx := context.Background()
	center := makeCenter(t, db, "start", 0, 0, 0) // на «Старт», активен

	res, err := c.SendOffers(ctx, actor(), []int64{center}, "pro")
	if err != nil {
		t.Fatalf("отправка оффера: %v", err)
	}
	if res.Sent != 1 || res.Skipped != 0 {
		t.Fatalf("ожидалось sent=1 skipped=0: %+v", res)
	}
	dto, err := c.DTOByID(ctx, center)
	if err != nil {
		t.Fatal(err)
	}
	if dto.Offer == nil || dto.Offer.PlanID != "pro" || dto.Offer.PlanName != "Про" {
		t.Fatalf("оффер в DTO: %+v", dto.Offer)
	}

	// Тариф не выше текущего (сам «Старт») — предложить нельзя, центр пропускается.
	skip, err := c.SendOffers(ctx, actor(), []int64{center}, "start")
	if err != nil {
		t.Fatal(err)
	}
	if skip.Sent != 0 || skip.Skipped != 1 {
		t.Fatalf("тариф не выше текущего должен пропускаться: %+v", skip)
	}
}

// Настройки платформы: список с дефолтом, изменение известного ключа, неизвестный ключ — NOT_FOUND.
func TestPlatformSettings(t *testing.T) {
	db, _ := freshDB(t)
	svc := settings.NewService(settings.NewRepository(db), audit.New())
	ctx := context.Background()

	list, err := svc.List(ctx)
	if err != nil {
		t.Fatalf("список настроек: %v", err)
	}
	var age *settings.Item
	for i := range list.Items {
		if list.Items[i].Key == "child_self_login_age" {
			age = &list.Items[i]
		}
	}
	if age == nil || age.Value != "8" || age.Default != "8" {
		t.Fatalf("возраст по умолчанию должен быть 8 (Q-037): %+v", age)
	}

	if _, err := svc.Set(ctx, actor(), "child_self_login_age", "16"); err != nil {
		t.Fatalf("изменение настройки: %v", err)
	}
	after, _ := svc.List(ctx)
	for _, it := range after.Items {
		if it.Key == "child_self_login_age" && it.Value != "16" {
			t.Fatalf("значение должно стать 16: %+v", it)
		}
	}
	// Некорректное значение — VALIDATION.
	if _, err := svc.Set(ctx, actor(), "child_self_login_age", "99"); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("возраст вне диапазона должен отклоняться")
	}
	// Неизвестный ключ — NOT_FOUND.
	if _, err := svc.Set(ctx, actor(), "unknown_key", "x"); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("неизвестный ключ должен давать NOT_FOUND")
	}
}
