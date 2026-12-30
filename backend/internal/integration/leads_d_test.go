package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/catalog"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// D (CTR-CRM-010, LRN-CAT-010, BR-056): единая воронка заявок на пробный урок — каталог, Web-приложение и
// ручной ввод; статусы «Новая» → «Связались» → «Записан на пробный» → «Пришёл» / «Не пришёл» → «Зачислен» /
// «Отказ» (с причиной); дубль (телефон родителя + имя ребёнка) объединяется с открытой заявкой.

func trialDate() string { return time.Now().UTC().AddDate(0, 0, 3).Format("2006-01-02") }

type leadsEnv struct {
	db     *gorm.DB
	svc    *catalog.Service
	center int64
	gid    int64
}

func newLeadsEnv(t *testing.T) leadsEnv {
	t.Helper()
	db, _ := freshDB(t)
	_, center, gid, _, _ := journalGroup(t, db)
	publishBranch(t, db, center, "Центральный", "Душанбе", "Сино", 38.56, 68.79, "Математика")
	setCRMModule(t, db, center, true)
	return leadsEnv{db: db, svc: newCatalog(db), center: center, gid: gid}
}

// leadToCame проводит заявку до «Пришёл» (запись на пробный в группу и отметка прихода).
func leadToCame(t *testing.T, svc *catalog.Service, center, leadID, gid int64) {
	t.Helper()
	ctx := context.Background()
	if _, err := svc.Transition(ctx, actor(), center, leadID, "trial", catalog.LeadActionInput{GroupID: &gid, TrialDate: trialDate()}); err != nil {
		t.Fatalf("запись на пробный: %v", err)
	}
	if _, err := svc.Transition(ctx, actor(), center, leadID, "came", catalog.LeadActionInput{}); err != nil {
		t.Fatalf("пришёл: %v", err)
	}
}

func TestBR056_LeadFunnel(t *testing.T) {
	e := newLeadsEnv(t)
	ctx := context.Background()
	l, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Ученик Воронки", ParentName: "Родитель", Phone: "+992 90 300 00 01"})
	if err != nil || l.Status != catalog.LeadNew || l.Source != catalog.SourceCatalog {
		t.Fatalf("заявка: %+v, %v", l, err)
	}
	none := catalog.LeadActionInput{}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "enroll", none); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("зачисление из «Новой» — 409, получено %v", err)
	}
	if got, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "contact", none); err != nil || got.Status != catalog.LeadContacted {
		t.Fatalf("связались: %+v, %v", got, err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", none); asAPIError(t, err).Fields["groupId"] == "" {
		t.Fatalf("запись без группы — fields.groupId, получено %v", err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", catalog.LeadActionInput{GroupID: &e.gid}); asAPIError(t, err).Fields["trialDate"] == "" {
		t.Fatalf("запись без даты — fields.trialDate, получено %v", err)
	}
	past := time.Now().UTC().AddDate(0, 0, -2).Format("2006-01-02")
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", catalog.LeadActionInput{GroupID: &e.gid, TrialDate: past}); asAPIError(t, err).Fields["trialDate"] == "" {
		t.Fatalf("дата в прошлом — fields.trialDate, получено %v", err)
	}
	booked, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", catalog.LeadActionInput{GroupID: &e.gid, TrialDate: trialDate()})
	if err != nil || booked.Status != catalog.LeadTrialBooked || booked.TrialDate == nil || *booked.TrialDate != trialDate() {
		t.Fatalf("записан на пробный: %+v, %v", booked, err)
	}
	if countRows(t, e.db, "SELECT count(*) FROM students WHERE center_id = ? AND name = ?", e.center, "Ученик Воронки") != 0 {
		t.Fatal("запись на пробный ученика не создаёт")
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "enroll", none); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("зачисление до прихода — 409, получено %v", err)
	}
	if got, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "came", none); err != nil || got.Status != catalog.LeadCame {
		t.Fatalf("пришёл: %+v, %v", got, err)
	}
	enrolled, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "enroll", none)
	if err != nil || enrolled.Status != catalog.LeadEnrolled || enrolled.StudentID == nil {
		t.Fatalf("зачислен: %+v, %v", enrolled, err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "decline", catalog.LeadActionInput{Reason: "Передумали"}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("конечный статус — 409, получено %v", err)
	}
	if n := countRows(t, e.db, "SELECT count(*) FROM audit_log WHERE action LIKE 'lead.%' AND entity_id = ?", strconv.FormatInt(e.center, 10)); n < 5 {
		t.Fatalf("аудит переходов: %d", n)
	}
}

func TestBR056_NoShowAndDecline(t *testing.T) {
	e := newLeadsEnv(t)
	ctx := context.Background()
	l, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Не пришёл", Phone: "+992 90 300 00 02"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", catalog.LeadActionInput{GroupID: &e.gid, TrialDate: trialDate()}); err != nil {
		t.Fatal(err)
	}
	if got, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "no_show", catalog.LeadActionInput{}); err != nil || got.Status != catalog.LeadNoShow {
		t.Fatalf("не пришёл: %+v, %v", got, err)
	}
	// Повторная запись после неявки.
	if got, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "trial", catalog.LeadActionInput{TrialDate: trialDate()}); err != nil || got.Status != catalog.LeadTrialBooked {
		t.Fatalf("повторная запись (группа прежняя): %+v, %v", got, err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "decline", catalog.LeadActionInput{}); asAPIError(t, err).Fields["reason"] == "" {
		t.Fatalf("отказ без причины — fields.reason, получено %v", err)
	}
	lost, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "decline", catalog.LeadActionInput{Reason: "Дорого"})
	if err != nil || lost.Status != catalog.LeadLost || lost.LostReason != "Дорого" {
		t.Fatalf("отказ: %+v, %v", lost, err)
	}
	if _, err := e.svc.Transition(ctx, actor(), e.center, l.ID, "fly", catalog.LeadActionInput{}); asAPIError(t, err).Fields["action"] == "" {
		t.Fatalf("неизвестное действие — fields.action, получено %v", err)
	}
}

func TestBR056_ManualWalkIn(t *testing.T) {
	e := newLeadsEnv(t)
	ctx := context.Background()
	if _, err := e.svc.CreateManualLead(ctx, actor(), e.center, catalog.ManualLeadInput{Name: "Звонок", Phone: "+992903000003", Source: "catalog"}); asAPIError(t, err).Fields["source"] == "" {
		t.Fatalf("ручной ввод с источником «Каталог» — fields.source, получено %v", err)
	}
	if _, err := e.svc.CreateManualLead(ctx, actor(), e.center, catalog.ManualLeadInput{Name: "Звонок", Phone: "+992903000003", Source: catalog.SourceVisit, TrialDate: trialDate()}); asAPIError(t, err).Fields["groupId"] == "" {
		t.Fatalf("запись на пробный без группы — fields.groupId, получено %v", err)
	}
	call, err := e.svc.CreateManualLead(ctx, actor(), e.center, catalog.ManualLeadInput{Name: "Звонок", ParentName: "Мама", Phone: "+992903000003", Source: catalog.SourceCall})
	if err != nil || call.Status != catalog.LeadNew || call.Source != catalog.SourceCall {
		t.Fatalf("звонок: %+v, %v", call, err)
	}
	visit, err := e.svc.CreateManualLead(ctx, actor(), e.center, catalog.ManualLeadInput{Name: "Визит", Phone: "+992903000004", Source: catalog.SourceVisit,
		GroupID: &e.gid, TrialDate: trialDate()})
	if err != nil || visit.Status != catalog.LeadTrialBooked || visit.GroupID == nil || *visit.GroupID != e.gid {
		t.Fatalf("визит сразу «Записан на пробный»: %+v, %v", visit, err)
	}
}

func TestBR056_DuplicatesMerged(t *testing.T) {
	e := newLeadsEnv(t)
	ctx := context.Background()
	first, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Дубль Ученик", Phone: "+992 90 300 00 05", Note: "утро"})
	if err != nil {
		t.Fatal(err)
	}
	again, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "  дубль ученик ", Phone: "903000005", Note: "вечер", GroupID: &e.gid})
	if err != nil || again.ID != first.ID || again.Requests != 2 || !strings.Contains(again.Note, "утро") || !strings.Contains(again.Note, "вечер") ||
		again.GroupID == nil {
		t.Fatalf("повтор объединён с заявкой: %+v, %v", again, err)
	}
	// Звонок того же родителя о том же ребёнке с записью на пробный — та же заявка, статус «Записан на пробный».
	walk, err := e.svc.CreateManualLead(ctx, actor(), e.center, catalog.ManualLeadInput{Name: "Дубль Ученик", Phone: "+992903000005", Source: catalog.SourceVisit,
		GroupID: &e.gid, TrialDate: trialDate()})
	if err != nil || walk.ID != first.ID || walk.Status != catalog.LeadTrialBooked || walk.Requests != 3 {
		t.Fatalf("ручной ввод объединён: %+v, %v", walk, err)
	}
	// Брат или сестра (тот же телефон, другое имя) — отдельная заявка.
	sib, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Сестра Ученика", Phone: "+992903000005"})
	if err != nil || sib.ID == first.ID {
		t.Fatalf("другой ребёнок — новая заявка: %+v, %v", sib, err)
	}
	// После закрытия заявки повтор создаёт новую.
	if _, err := e.svc.Transition(ctx, actor(), e.center, first.ID, "decline", catalog.LeadActionInput{Reason: "Выбрали другой центр"}); err != nil {
		t.Fatal(err)
	}
	fresh, err := e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Дубль Ученик", Phone: "+992903000005"})
	if err != nil || fresh.ID == first.ID || fresh.Requests != 1 {
		t.Fatalf("после отказа — новая заявка: %+v, %v", fresh, err)
	}
}

func TestBR056_ConcurrentDuplicatesOneLead(t *testing.T) {
	e := newLeadsEnv(t)
	ctx := context.Background()
	var wg sync.WaitGroup
	errs := make([]error, 6)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.svc.CreateLead(ctx, catalog.CreateLeadInput{TenantID: e.center, Name: "Гонка", Phone: "+992903000006"})
		}(i)
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}
	var n, requests int64
	e.db.Raw(`SELECT count(*), COALESCE(sum(requests), 0) FROM catalog_leads WHERE tenant_id = ? AND phone = '+992903000006'`, e.center).Row().Scan(&n, &requests) //nolint:errcheck
	if n != 1 || requests != 6 {
		t.Fatalf("параллельные повторы — одна заявка с 6 обращениями, получено %d заявок, %d обращений", n, requests)
	}
}

// Web-приложение: родитель со своим аккаунтом оставляет заявку и видит её статус (LRN-CAT-010).
func TestLRNCAT010_AppTrialRequestHTTP(t *testing.T) {
	h := newRolesHarness(t)
	publishBranch(t, h.db, h.center, "Центральный", "Душанбе", "Сино", 38.56, 68.79, "Математика")
	parent := h.staffToken("par1", "parent", nil)
	body := `{"centerId":` + strconv.FormatInt(h.center, 10) + `,"childName":"Сын Родителя","note":"после школы"}`
	code, resp := h.callS(parent, http.MethodPost, "/me/trial-requests", body)
	if code != http.StatusOK || !strings.Contains(resp, `"status":"new"`) {
		t.Fatalf("заявка из приложения: %d %s", code, resp)
	}
	var phone, source string
	h.db.Raw(`SELECT phone FROM catalog_leads WHERE tenant_id = ?`, h.center).Scan(&phone)
	h.db.Raw(`SELECT source FROM catalog_leads WHERE tenant_id = ?`, h.center).Scan(&source)
	if source != catalog.SourceApp {
		t.Fatalf("источник заявки — «Приложение», получено %q", source)
	}
	var accPhone string
	h.db.Raw(`SELECT phone FROM accounts WHERE id = ?`, h.acc["par1"]).Scan(&accPhone)
	if phone == "" || phone != accPhone {
		t.Fatalf("телефон заявки — телефон аккаунта: %q vs %q", phone, accPhone)
	}
	code, resp = h.callS(parent, http.MethodGet, "/me/trial-requests", "")
	if code != http.StatusOK || !strings.Contains(resp, "Сын Родителя") || !strings.Contains(resp, `"statusLabel":"Новая"`) {
		t.Fatalf("мои заявки: %d %s", code, resp)
	}
	if code, resp := h.callS(parent, http.MethodPost, "/me/trial-requests", `{"centerId":`+strconv.FormatInt(h.center, 10)+`}`); code != http.StatusBadRequest {
		t.Fatalf("без имени ребёнка — 400: %d %s", code, resp)
	}
	// Центр видит заявку и может завести обращение вручную.
	code, resp = h.callS(h.owner, http.MethodPost, h.base()+"/leads", `{"name":"Визит","phone":"+992903000007","source":"visit"}`)
	if code != http.StatusOK || !strings.Contains(resp, `"source":"visit"`) {
		t.Fatalf("ручной ввод: %d %s", code, resp)
	}
	code, resp = h.callS(h.owner, http.MethodPost, h.base()+"/leads/"+leadIDFrom(resp)+"/decline", `{"reason":"Не подошло время"}`)
	if code != http.StatusOK || !strings.Contains(resp, `"status":"lost"`) {
		t.Fatalf("отказ по HTTP: %d %s", code, resp)
	}
}

func leadIDFrom(body string) string {
	i := strings.Index(body, `"id":`)
	if i < 0 {
		return "0"
	}
	rest := body[i+5:]
	j := strings.IndexAny(rest, ",}")
	return rest[:j]
}
