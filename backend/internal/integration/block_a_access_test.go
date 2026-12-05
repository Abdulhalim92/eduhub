package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/credentials"
	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// newCentersWithProfile собирает centers+cabinet с инъекциями подключения:
// выдача доступа администратору (auth) и создание пустого профиля (cabinet).
func newCentersWithProfile(db *gorm.DB) (*centers.Service, *cabinet.Service) {
	cen := centers.NewService(centers.NewRepository(db), audit.New())
	cen.SetAdminProvisioner(newAuth(db))
	cab := cabinet.NewService(cabinet.NewRepository(db), cen, credentials.New(4), audit.New())
	cen.SetProfileInitializer(cab)
	return cen, cab
}

func hasCenter(res cabinet.ProfileCentersResponse, id int64) bool {
	for _, it := range res.Items {
		if it.ID == id {
			return true
		}
	}
	return false
}

// A2: подключение центра создаёт пустой профиль — cabinet.Profile отдаёт 200, а не 404.
func TestConnectCreatesEmptyProfile(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	cen, cab := newCentersWithProfile(db)
	ctx := context.Background()

	res, err := cen.Connect(ctx, actor(), centers.ConnectInput{
		Name: "Новый центр", City: "Душанбе", Owner: "Владелец", Phone: "+992900000000", AdminLogin: "newadmin",
	})
	if err != nil {
		t.Fatalf("подключение центра: %v", err)
	}
	if _, err := cab.Profile(ctx, res.Center.ID); err != nil {
		t.Fatalf("профиль нового центра должен быть доступен (не 404): %v", err)
	}
}

// A1: /cabinet/centers скоупится по принципалу; центр без профиля тоже в списке (LEFT JOIN).
func TestProfileCentersScopedByPrincipal(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	_, cab := newCentersWithProfile(db)
	ctx := context.Background()

	// Центры без профиля (как новый, ещё не заполненный).
	c1 := makeCenter(t, db, "start", 0, 0, 0)
	c2 := makeCenter(t, db, "pro", 0, 0, 0)

	// SuperAdmin (all=true) видит оба центра, включая без профиля.
	all, err := cab.ProfileCenters(ctx, true, nil)
	if err != nil {
		t.Fatal(err)
	}
	if !hasCenter(all, c1) || !hasCenter(all, c2) {
		t.Fatalf("SuperAdmin должен видеть все центры, включая без профиля: %+v", all.Items)
	}

	// Сотрудник центра c1 видит только свой центр (и он без профиля — должен присутствовать).
	own, err := cab.ProfileCenters(ctx, false, &c1)
	if err != nil {
		t.Fatal(err)
	}
	if len(own.Items) != 1 || own.Items[0].ID != c1 {
		t.Fatalf("сотрудник должен видеть только свой центр: %+v", own.Items)
	}

	// Аккаунт без центра не видит ничего.
	none, err := cab.ProfileCenters(ctx, false, nil)
	if err != nil {
		t.Fatal(err)
	}
	if len(none.Items) != 0 {
		t.Fatalf("без tenantID список должен быть пуст: %+v", none.Items)
	}
}

// A3: ошибка формата логина администратора приходит в поле adminLogin (как в теле запроса).
func TestConnectAdminLoginFieldError(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	cen, _ := newCentersWithProfile(db)
	ctx := context.Background()

	_, err := cen.Connect(ctx, actor(), centers.ConnectInput{
		Name: "Центр А", City: "Душанбе", Owner: "Владелец", Phone: "+992900000000", AdminLogin: "ab", // < 4 символов
	})
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["adminLogin"] == "" {
		t.Fatalf("ошибка логина должна быть в поле adminLogin: code=%s fields=%+v", ae.Code, ae.Fields)
	}
}

// A4: centerDto отдаёт subscriptionState (BR-034) — и дефолт active, и переопределённое состояние.
func TestCenterDTOHasSubscriptionState(t *testing.T) {
	db, _ := freshDB(t)
	seedStartPlan(t, db)
	seedProPlan(t, db)
	cen := newCenters(db)
	ctx := context.Background()

	active := makeCenter(t, db, "start", 0, 0, 0)
	blocked := seedCenter(t, db, &centers.Center{
		Name: "Заблокированный", Status: "blocked", SubscriptionState: "read_only",
		StaffUsed: 1, StorageUsedGB: 1, BranchesUsed: 1,
	})

	d1, err := cen.DTOByID(ctx, active)
	if err != nil {
		t.Fatal(err)
	}
	if d1.SubscriptionState != "active" {
		t.Fatalf("subscriptionState по умолчанию active, got %q", d1.SubscriptionState)
	}

	d2, err := cen.DTOByID(ctx, blocked)
	if err != nil {
		t.Fatal(err)
	}
	if d2.SubscriptionState != "read_only" {
		t.Fatalf("subscriptionState должен быть read_only, got %q", d2.SubscriptionState)
	}
}
