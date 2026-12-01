package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/centers"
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

	// Занятое имя — конфликт до создания (критерий 1).
	dup := centers.ConnectInput{Name: "Новый Центр", City: "Д", Owner: "И", Phone: "+992 90 2", AdminLogin: "other"}
	if _, err := c.Connect(ctx, actor(), dup); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatal("занятое имя центра должно давать CONFLICT")
	}
	// Занятый логин админа — ошибка валидации.
	busy := centers.ConnectInput{Name: "Ещё Центр", City: "Д", Owner: "И", Phone: "+992 90 3", AdminLogin: "newcenter"}
	if _, err := c.Connect(ctx, actor(), busy); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatal("занятый логин админа должен давать VALIDATION")
	}
}

// PLT-CTR-060: состав центра (группы/ученики/сотрудники) для SuperAdmin — без телефонов.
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
}
