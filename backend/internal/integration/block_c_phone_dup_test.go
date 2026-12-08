package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Блок C: проверка дубля телефона не должна зависеть от форматирования. В сидере телефоны
// хранятся с пробелами (+992 90 ...), новые — без; сравнение по цифрам ловит совпадение.

func TestStaffDuplicatePhoneIgnoresFormatting(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	svc := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	// Существующий сотрудник с телефоном в формате сидера (с пробелами).
	mustExec(t, db, &cabinet.Staff{
		CenterID: center, Name: "Иван Иванов", Role: cabinet.RoleTeacher,
		Phone: "+992 90 111 11 11", Status: cabinet.StaffActive, HiredAt: time.Now().UTC(),
	})

	// Новый сотрудник с тем же номером без пробелов — должен распознаться как дубль.
	req := staffReq(1, cabinet.RoleTeacher)
	req.Phone = "+992901111111"
	_, err := svc.AddStaff(ctx, actor(), center, req)
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["phone"] == "" {
		t.Fatalf("дубль телефона с другим форматированием должен обнаруживаться: code=%s fields=%+v", ae.Code, ae.Fields)
	}
}

func TestStudentDuplicatePhoneIgnoresFormatting(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	svc := newCabinet(db)
	ctx := context.Background()
	center := makeCenter(t, db, "pro", 0, 0, 0)

	// Существующий ученик с телефоном в формате сидера (с пробелами).
	mustExec(t, db, &cabinet.Student{
		CenterID: center, Name: "Петр Петров", Phone: "+992 90 222 22 22",
		Status: "active", JoinedAt: time.Now().UTC(),
	})

	// Новый ученик с тем же номером без пробелов — должен распознаться как дубль.
	_, err := svc.AddStudent(ctx, actor(), center, cabinet.AddStudentRequest{
		Name: "Пётр Петрович", Phone: "+992902222222", Login: "stud99",
	})
	ae := asAPIError(t, err)
	if ae.Code != apierr.CodeValidation || ae.Fields["phone"] == "" {
		t.Fatalf("дубль телефона с другим форматированием должен обнаруживаться: code=%s fields=%+v", ae.Code, ae.Fields)
	}
}
