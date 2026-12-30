package integration_test

import (
	"bytes"
	"context"
	"net/http"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/documents"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Нефискальные PDF-документы (BR-061): квитанция об оплате, счёт и акт платформы, справка о выплатах
// преподавателю, договор с родителем по шаблону центра. Чужой документ — NOT_FOUND.

func newDocuments(db *gorm.DB) *documents.Service {
	return documents.NewService(documents.NewRepository(db), identity.NewRepository(db), audit.New())
}

func wantPDF(t *testing.T, b []byte, err error, what string) {
	t.Helper()
	if err != nil {
		t.Fatalf("%s: %v", what, err)
	}
	if !bytes.HasPrefix(b, []byte("%PDF-")) {
		t.Fatalf("%s: не PDF", what)
	}
}

func TestBR061_Receipt(t *testing.T) {
	db, _ := freshDB(t)
	_, center, gid, _, students := journalGroup(t, db)
	other := makeCenter(t, db, "pro", 0, 0, 0)
	ctx := context.Background()
	var pid int64
	if err := db.Raw(`INSERT INTO payments (center_id, student_id, group_id, purpose, method, status, receipt_no, cashier_name, amount_somoni, final_somoni)
		VALUES (?, ?, ?, 'Оплата за декабрь', 'cash', 'paid', 'R-000123', 'Мадина Кассир', 450, 450) RETURNING id`, center, students[0], gid).Scan(&pid).Error; err != nil {
		t.Fatal(err)
	}
	svc := newDocuments(db)
	b, err := svc.CenterReceipt(ctx, center, pid)
	wantPDF(t, b, err, "квитанция кассира")
	_, err = svc.CenterReceipt(ctx, other, pid)
	wantCode(t, err, apierr.CodeNotFound)

	b, err = svc.StudentReceipt(ctx, center, students[0], pid)
	wantPDF(t, b, err, "квитанция ученика")
	_, err = svc.StudentReceipt(ctx, center, students[1], pid)
	wantCode(t, err, apierr.CodeNotFound)

	idSvc, _ := newIdentity(db)
	g, err := idSvc.AttachGuardian(ctx, actor(), center, students[0], identity.AttachGuardianInput{Phone: "+992 90 777 00 03", Relation: "Мать"})
	if err != nil {
		t.Fatal(err)
	}
	b, err = svc.ParentReceipt(ctx, g.AccountID, students[0], pid)
	wantPDF(t, b, err, "квитанция родителя")
	_, err = svc.ParentReceipt(ctx, g.AccountID, students[1], pid)
	wantCode(t, err, apierr.CodeNotFound)
}

func TestBR061_InvoiceAndAct(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, _ := journalGroup(t, db)
	other := makeCenter(t, db, "pro", 0, 0, 0)
	ctx := context.Background()
	if err := db.Exec(`INSERT INTO invoices (id, center_id, kind, purpose, status, amount_somoni)
		VALUES ('INV-T-1', ?, 'renewal', 'Продление тарифа «Про» на месяц', 'pending', 990)`, center).Error; err != nil {
		t.Fatal(err)
	}
	svc := newDocuments(db)
	b, err := svc.Invoice(ctx, nil, "INV-T-1")
	wantPDF(t, b, err, "счёт для платформы")
	b, err = svc.Invoice(ctx, &center, "INV-T-1")
	wantPDF(t, b, err, "счёт для центра")
	_, err = svc.Invoice(ctx, &other, "INV-T-1")
	wantCode(t, err, apierr.CodeNotFound)
	_, err = svc.Act(ctx, &center, "INV-T-1")
	wantCode(t, err, apierr.CodeConflict)
	if err := db.Exec(`UPDATE invoices SET status = 'paid', paid_at = now() WHERE id = 'INV-T-1'`).Error; err != nil {
		t.Fatal(err)
	}
	b, err = svc.Act(ctx, &center, "INV-T-1")
	wantPDF(t, b, err, "акт оплаченного счёта")
}

func TestBR061_PayoutStatement(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, tid, _ := journalGroup(t, db)
	other := makeCenter(t, db, "pro", 0, 0, 0)
	ctx := context.Background()
	if err := db.Exec(`INSERT INTO salary_payouts (center_id, teacher_id, period, paid_by, paid_at, amount_somoni, method)
		VALUES (?, ?, '2026-11-01', 'Карима Владелец', '2026-12-05T10:00:00Z', 3200, 'card'),
		       (?, ?, '2026-12-01', 'Карима Владелец', '2027-01-05T10:00:00Z', 3400, 'cash')`, center, tid, center, tid).Error; err != nil {
		t.Fatal(err)
	}
	svc := newDocuments(db)
	b, err := svc.TeacherStatement(ctx, center, tid, documents.Period{From: "2026-12-01", To: "2026-12-31"})
	wantPDF(t, b, err, "справка преподавателя")
	b, err = svc.CenterStatement(ctx, center, tid, documents.Period{})
	wantPDF(t, b, err, "справка для владельца")
	_, err = svc.CenterStatement(ctx, other, tid, documents.Period{})
	wantCode(t, err, apierr.CodeNotFound)
	_, err = svc.TeacherStatement(ctx, center, tid, documents.Period{From: "декабрь"})
	if asAPIError(t, err).Fields["from"] == "" {
		t.Fatal("неверная дата — ошибка поля from")
	}
}

func TestBR061_ParentContract(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	ctx := context.Background()
	idSvc, _ := newIdentity(db)
	g, err := idSvc.AttachGuardian(ctx, actor(), center, students[0], identity.AttachGuardianInput{Phone: "+992 90 777 00 04", Relation: "Отец"})
	if err != nil {
		t.Fatal(err)
	}
	svc := newDocuments(db)
	_, err = svc.ParentContract(ctx, g.AccountID, students[0])
	wantCode(t, err, apierr.CodeConflict)

	_, err = svc.SetContractTemplate(ctx, actor(), center, strings.Repeat("я", documents.ContractMaxLen+1))
	if asAPIError(t, err).Fields["text"] == "" {
		t.Fatal("слишком длинный шаблон — ошибка поля text")
	}
	tpl := "Центр обучает {ребёнок} в группе {группа}. Законный представитель: {родитель}. Стоимость: {цена} в месяц. Дата: {дата}."
	if res, err := svc.SetContractTemplate(ctx, actor(), center, tpl); err != nil || res.Text != tpl {
		t.Fatalf("шаблон договора: %+v / %v", res, err)
	}
	if auditCount(t, db, "center.contract_template_changed") != 1 {
		t.Fatal("смена шаблона пишет аудит")
	}
	b, err := svc.ParentContract(ctx, g.AccountID, students[0])
	wantPDF(t, b, err, "договор родителя")
	_, err = svc.ParentContract(ctx, g.AccountID, students[1])
	wantCode(t, err, apierr.CodeNotFound)
}

func TestBR061_FillContract(t *testing.T) {
	got := documents.FillContract("{ребёнок} / {родитель} / {группа} / {цена} / {дата} / {неизвестно}", documents.ContractVars{
		Child: "Фаридун", Parent: "Қодир", Group: "Английский A1", Price: "450.00 сомони", Date: "30.12.2026",
	})
	want := "Фаридун / Қодир / Английский A1 / 450.00 сомони / 30.12.2026 / {неизвестно}"
	if got != want {
		t.Fatalf("got %q", got)
	}
}

// Через HTTP: справка преподавателя отдаётся как PDF, ученик загружает файл ДЗ, чужая квитанция — 404.
func TestBR061_DocumentsHTTP(t *testing.T) {
	e := newTeacherEnv(t)
	teacher := e.token(e.center, &e.tid)
	code, body := e.call(teacher, http.MethodGet, "/me/teacher/salary/statement.pdf?from=2026-01-01&to=2026-12-31", "")
	if code != http.StatusOK || !strings.HasPrefix(body, "%PDF-") {
		t.Fatalf("справка: %d %.80s", code, body)
	}
	var sid int64
	if err := e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", e.gid).Scan(&sid).Error; err != nil || sid == 0 {
		t.Fatalf("ученик группы: %v", err)
	}
	student, _, err := e.tokens.IssueMembership(auth.Membership{TenantID: e.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000098", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	if code, body = e.call(student, http.MethodPost, "/me/files", `{"contentType":"application/pdf","sizeBytes":1024}`); code != http.StatusOK || !strings.Contains(body, `"fileId"`) {
		t.Fatalf("загрузка учеником: %d %s", code, body)
	}
	if code, body = e.call(student, http.MethodGet, "/me/payments/999999/receipt.pdf", ""); code != http.StatusNotFound {
		t.Fatalf("чужая квитанция: %d %s", code, body)
	}
	if code, _ = e.call(teacher, http.MethodPost, "/me/files", `{"contentType":"application/pdf","sizeBytes":1024}`); code != http.StatusForbidden {
		t.Fatalf("преподаватель не загружает через /me/files: %d", code)
	}
}
