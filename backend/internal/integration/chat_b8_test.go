package integration_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/messaging"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
)

// B8 (LRN-CHT-010, BR-049, Q-051): личные диалоги один на один между людьми с общим центром; переписку видят
// только участники; теневой профиль ребёнка в чате не участвует; только текст; счётчик непрочитанных.

type b8Env struct {
	*b10Env
	chat     *messaging.Service
	alerts   *fakeAlerts
	teacher  int64 // аккаунт преподавателя группы
	owner    int64 // аккаунт владельца центра
	outsider int64 // аккаунт из другого центра
}

func newB8Env(t *testing.T) *b8Env {
	t.Helper()
	base := newB10Env(t)
	e := &b8Env{b10Env: base, alerts: &fakeAlerts{}}
	e.chat = messaging.NewService(messaging.NewRepository(base.db), filestore.StubStorage{}, e.alerts, idempotency.New(base.db))
	// Ученик со своим входом; второй ученик группы (other) — теневой профиль без аккаунта.
	mustExecSQL(t, base.db, `UPDATE students SET account_id = ? WHERE id = ?`, base.self, base.student)
	mustExecSQL(t, base.db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'student', 'active')`, base.self, base.center)
	mustExecSQL(t, base.db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'parent', 'active')`, base.parent, base.center)
	e.teacher = base.account("+99281")
	mustExecSQL(t, base.db, `UPDATE staff SET account_id = ? WHERE id = ?`, e.teacher, base.tid)
	mustExecSQL(t, base.db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'teacher', 'active')`, e.teacher, base.center)
	e.owner = base.id(`SELECT account_id FROM memberships WHERE tenant_id = ? AND role = 'owner'`, base.center)
	other := makeCenter(t, base.db, "pro", 0, 0, 0)
	e.outsider = base.account("+99282")
	mustExecSQL(t, base.db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'owner', 'active')`, e.outsider, other)
	return e
}

func (e *b8Env) contactIDs(account int64) map[int64]messaging.ContactDTO {
	e.t.Helper()
	cs, err := e.chat.Contacts(context.Background(), account)
	if err != nil {
		e.t.Fatalf("контакты: %v", err)
	}
	out := map[int64]messaging.ContactDTO{}
	for _, c := range cs {
		out[c.AccountID] = c
	}
	return out
}

func (e *b8Env) open(from, to int64) messaging.DialogDTO {
	e.t.Helper()
	d, err := e.chat.Open(context.Background(), from, to)
	if err != nil {
		e.t.Fatalf("диалог: %v", err)
	}
	return d
}

func (e *b8Env) send(from, dialog int64, text, key string) (messaging.MessageDTO, error) {
	return e.chat.Send(context.Background(), from, dialog, text, key)
}

func TestBR049_ShadowProfileNotInContacts(t *testing.T) {
	e := newB8Env(t)
	tc := e.contactIDs(e.teacher)
	if _, ok := tc[e.self]; !ok {
		t.Fatal("ученик группы со своим входом должен быть в контактах преподавателя")
	}
	if _, ok := tc[e.parent]; !ok {
		t.Fatal("родитель ученика группы должен быть в контактах преподавателя")
	}
	if _, ok := tc[e.owner]; !ok {
		t.Fatal("владелец центра должен быть в контактах преподавателя")
	}
	students := 0
	for _, c := range tc {
		for _, r := range c.Roles {
			if r.Role == "student" {
				students++
			}
		}
	}
	if students != 1 {
		t.Fatalf("в контактах учеников %d, нужен 1 (теневой профиль не участвует)", students)
	}
	// Контакты симметричны и без телефона.
	for _, who := range []int64{e.self, e.parent, e.owner} {
		if _, ok := e.contactIDs(who)[e.teacher]; !ok {
			t.Fatalf("аккаунт %d должен видеть преподавателя в контактах", who)
		}
	}
	if _, ok := e.contactIDs(e.parent)[e.self]; ok {
		t.Fatal("родитель не должен видеть в контактах учеников")
	}
}

func TestBR049_NoCommonCenterRejected(t *testing.T) {
	e := newB8Env(t)
	if _, ok := e.contactIDs(e.teacher)[e.outsider]; ok {
		t.Fatal("человек без общего центра не должен быть в контактах")
	}
	if _, err := e.chat.Open(context.Background(), e.teacher, e.outsider); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("диалог без общего центра — 404, получено %v", err)
	}
	if _, err := e.chat.Open(context.Background(), e.teacher, e.teacher); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("диалог с собой — 404, получено %v", err)
	}
	// Общий центр проверяется и при каждой отправке: ученика убрали из группы — отправка отклонена.
	d := e.open(e.teacher, e.self)
	if _, err := e.send(e.teacher, d.ID, "Здравствуйте", ""); err != nil {
		t.Fatal(err)
	}
	mustExecSQL(t, e.db, `UPDATE students SET group_id = NULL WHERE id = ?`, e.student)
	if _, err := e.send(e.teacher, d.ID, "Ещё", ""); asAPIError(t, err).Code != apierr.CodeForbidden {
		t.Fatalf("отправка без общего центра — 403, получено %v", err)
	}
}

func TestBR049_OnlyParticipantsRead(t *testing.T) {
	e := newB8Env(t)
	ctx := context.Background()
	d := e.open(e.teacher, e.self)
	if again := e.open(e.self, e.teacher); again.ID != d.ID {
		t.Fatalf("у пары один диалог: %d и %d", d.ID, again.ID)
	}
	if _, err := e.send(e.teacher, d.ID, "Домашнее задание на завтра", ""); err != nil {
		t.Fatal(err)
	}
	if n, _ := e.chat.UnreadTotal(ctx, e.self); n != 1 {
		t.Fatalf("непрочитанных у ученика %d, нужно 1", n)
	}
	for name, acc := range map[string]int64{"владелец": e.owner, "родитель": e.parent, "чужой": e.outsider} {
		if _, err := e.chat.Messages(ctx, acc, d.ID, messaging.MessagesQuery{}); asAPIError(t, err).Code != apierr.CodeNotFound {
			t.Fatalf("%s читает чужую переписку: %v", name, err)
		}
		if _, err := e.send(acc, d.ID, "Вмешательство", ""); asAPIError(t, err).Code != apierr.CodeNotFound {
			t.Fatalf("%s пишет в чужой диалог: %v", name, err)
		}
		list, err := e.chat.Dialogs(ctx, acc)
		if err != nil || len(list) != 0 {
			t.Fatalf("%s видит чужие диалоги: %+v, %v", name, list, err)
		}
	}
	msgs, err := e.chat.Messages(ctx, e.self, d.ID, messaging.MessagesQuery{})
	if err != nil || len(msgs.Items) != 1 || msgs.Items[0].Text != "Домашнее задание на завтра" || msgs.Items[0].Mine {
		t.Fatalf("ученик читает диалог: %+v, %v", msgs, err)
	}
}

func TestLRNCHT010_ReadResetsUnread(t *testing.T) {
	e := newB8Env(t)
	ctx := context.Background()
	d := e.open(e.teacher, e.self)
	for i := range 3 {
		if _, err := e.send(e.teacher, d.ID, "Сообщение "+strconv.Itoa(i), ""); err != nil {
			t.Fatal(err)
		}
	}
	list, err := e.chat.Dialogs(ctx, e.self)
	if err != nil || len(list) != 1 || list[0].Unread != 3 || list[0].LastMessage == nil || list[0].Peer.AccountID != e.teacher {
		t.Fatalf("список диалогов ученика: %+v, %v", list, err)
	}
	if err := e.chat.MarkRead(ctx, e.self, d.ID); err != nil {
		t.Fatal(err)
	}
	if n, _ := e.chat.UnreadTotal(ctx, e.self); n != 0 {
		t.Fatalf("после прочтения непрочитанных %d", n)
	}
	// Свои сообщения непрочитанными не считаются.
	if n, _ := e.chat.UnreadTotal(ctx, e.teacher); n != 0 {
		t.Fatalf("у отправителя непрочитанных %d", n)
	}
	// Курсор: сообщения после известного.
	page, err := e.chat.Messages(ctx, e.self, d.ID, messaging.MessagesQuery{Limit: 2})
	if err != nil || len(page.Items) != 2 || !page.HasMore {
		t.Fatalf("последние 2 сообщения: %+v, %v", page, err)
	}
	older, err := e.chat.Messages(ctx, e.self, d.ID, messaging.MessagesQuery{Before: page.Items[0].ID, Limit: 10})
	if err != nil || len(older.Items) != 1 || older.Items[0].Text != "Сообщение 0" {
		t.Fatalf("сообщения до курсора: %+v, %v", older, err)
	}
}

func TestBR049_MessageTextNotLogged(t *testing.T) {
	e := newB8Env(t)
	const secret = "Секретный текст переписки 7319"
	d := e.open(e.teacher, e.self)
	if _, err := e.send(e.teacher, d.ID, secret, ""); err != nil {
		t.Fatal(err)
	}
	var n int64
	e.db.Raw(`SELECT count(*) FROM audit_log WHERE coalesce(after::text, '') LIKE ? OR coalesce(before::text, '') LIKE ? OR reason LIKE ?`,
		"%7319%", "%7319%", "%7319%").Scan(&n)
	if n != 0 {
		t.Fatal("текст сообщения попал в журнал аудита")
	}
	if len(e.alerts.sent) != 1 || e.alerts.sent[0].AccountID != e.self {
		t.Fatalf("уведомление получателю: %+v", e.alerts.sent)
	}
	for k, v := range e.alerts.sent[0].Data {
		if strings.Contains(v, "7319") {
			t.Fatalf("текст сообщения попал в уведомление (%s)", k)
		}
	}
}

func TestLRNCHT010_TextRulesIdempotencyRate(t *testing.T) {
	e := newB8Env(t)
	d := e.open(e.teacher, e.self)
	if _, err := e.send(e.teacher, d.ID, "   ", ""); asAPIError(t, err).Fields["text"] == "" {
		t.Fatalf("пустое сообщение — fields.text, получено %v", err)
	}
	if _, err := e.send(e.teacher, d.ID, strings.Repeat("я", 4001), ""); asAPIError(t, err).Fields["text"] == "" {
		t.Fatal("длиннее 4000 знаков — fields.text")
	}
	a, err := e.send(e.teacher, d.ID, "Один раз", "key-1")
	if err != nil {
		t.Fatal(err)
	}
	b, err := e.send(e.teacher, d.ID, "Один раз", "key-1")
	if err != nil || b.ID != a.ID {
		t.Fatalf("повтор с тем же ключом должен вернуть прежнее сообщение: %+v, %v", b, err)
	}
	// Частота: не больше 30 сообщений в минуту, в том числе при параллельной отправке.
	var wg sync.WaitGroup
	errs := make([]error, 35)
	for i := range errs {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, errs[i] = e.send(e.teacher, d.ID, "Поток "+strconv.Itoa(i), "")
		}(i)
	}
	wg.Wait()
	var total int64
	e.db.Raw(`SELECT count(*) FROM messages WHERE sender_account_id = ? AND created_at > now() - interval '1 minute'`, e.teacher).Scan(&total)
	if total != 30 {
		t.Fatalf("за минуту отправлено %d, лимит 30", total)
	}
	locked := 0
	for _, err := range errs {
		if err != nil && asAPIError(t, err).Code == apierr.CodeLocked {
			locked++
		}
	}
	if locked != 6 {
		t.Fatalf("отклонено по частоте %d, нужно 6", locked)
	}
}

// HTTP: контакты, диалог, отправка с вложением (вложение игнорируется), прочтение; без аккаунта — 403.
func TestLRNCHT010_HTTP(t *testing.T) {
	te := newTeacherEnv(t)
	var sid, teacherAcc, studentAcc int64
	te.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", te.gid).Scan(&sid)
	te.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99283"+time.Now().Format("150405.000000")[7:]).Scan(&teacherAcc)
	te.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99284"+time.Now().Format("150405.000000")[7:]).Scan(&studentAcc)
	mustExecSQL(t, te.db, `UPDATE staff SET account_id = ? WHERE id = ?`, teacherAcc, te.tid)
	mustExecSQL(t, te.db, `INSERT INTO memberships (account_id, tenant_id, role, status) VALUES (?, ?, 'teacher', 'active')`, teacherAcc, te.center)
	mustExecSQL(t, te.db, `UPDATE students SET account_id = ? WHERE id = ?`, studentAcc, sid)
	teacher, _, err := te.tokens.IssueMembership(auth.Membership{AccountID: teacherAcc, TenantID: te.center, Role: auth.RoleTeacher, Name: "Преп", Phone: "+992900000081", StaffID: &te.tid})
	if err != nil {
		t.Fatal(err)
	}
	student, _, err := te.tokens.IssueMembership(auth.Membership{AccountID: studentAcc, TenantID: te.center, Role: auth.RoleStudent, Name: "Ученик", Phone: "+992900000082", StudentID: &sid})
	if err != nil {
		t.Fatal(err)
	}
	code, body := te.call(teacher, http.MethodGet, "/me/contacts", "")
	if code != http.StatusOK || !strings.Contains(body, `"accountId":`+strconv.FormatInt(studentAcc, 10)) || strings.Contains(body, "+99284") {
		t.Fatalf("контакты (без телефонов): %d %s", code, body)
	}
	code, body = te.call(teacher, http.MethodPost, "/me/chats", `{"accountId":`+strconv.FormatInt(studentAcc, 10)+`}`)
	if code != http.StatusOK {
		t.Fatalf("открыть диалог: %d %s", code, body)
	}
	var did int64
	te.db.Raw(`SELECT id FROM dialogs ORDER BY id DESC LIMIT 1`).Scan(&did)
	path := "/me/chats/" + strconv.FormatInt(did, 10)
	code, body = te.call(teacher, http.MethodPost, path+"/messages", `{"text":"Привет","attachments":[{"fileId":1}]}`)
	if code != http.StatusOK || strings.Contains(body, "attachments") {
		t.Fatalf("отправка (вложение не поддерживается): %d %s", code, body)
	}
	if code, body := te.call(student, http.MethodGet, "/me/chats/unread", ""); code != http.StatusOK || !strings.Contains(body, `"total":1`) {
		t.Fatalf("непрочитанные: %d %s", code, body)
	}
	if code, body := te.call(student, http.MethodGet, path+"/messages", ""); code != http.StatusOK || !strings.Contains(body, "Привет") {
		t.Fatalf("сообщения: %d %s", code, body)
	}
	if code, body := te.call(student, http.MethodPost, path+"/read", ""); code != http.StatusOK {
		t.Fatalf("прочтение: %d %s", code, body)
	}
	if code, body := te.call(student, http.MethodGet, "/me/chats", ""); code != http.StatusOK || !strings.Contains(body, `"unread":0`) {
		t.Fatalf("список диалогов: %d %s", code, body)
	}
	// Без аккаунта (вход по паролю без номера) чата нет.
	if code, _ := te.call(te.token(te.center, &te.tid), http.MethodGet, "/me/chats", ""); code != http.StatusForbidden {
		t.Fatalf("чат без аккаунта — 403, получено %d", code)
	}
}
