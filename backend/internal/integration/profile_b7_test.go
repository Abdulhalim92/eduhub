package integration_test

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/profile"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
)

// B7 (SYS-ACC-050, BR-050, Q-052): профиль — имя, язык, аватар, смена телефона по коду, пароль сотрудника;
// родитель меняет имя и фото ребёнка; фото ребёнка не видно центру.

type b7Env struct {
	*b10Env
	prof   *profile.Service
	ident  *identity.Service
	sender *captureSender
}

func newB7Env(t *testing.T) *b7Env {
	t.Helper()
	base := newB10Env(t)
	ident, sender := newIdentity(base.db)
	return &b7Env{b10Env: base, prof: profile.NewService(profile.NewRepository(base.db), filestore.StubStorage{}), ident: ident, sender: sender}
}

func (e *b7Env) phoneOf(account int64) string {
	var p string
	e.db.Raw(`SELECT phone FROM accounts WHERE id = ?`, account).Scan(&p)
	return p
}

func TestSYSACC050_NameLanguageAvatar(t *testing.T) {
	e := newB7Env(t)
	ctx := context.Background()
	name, lang := "Мадина", "tg"
	got, err := e.prof.Update(ctx, e.parent, profile.UpdateProfileRequest{DisplayName: &name, Language: &lang})
	if err != nil || got.DisplayName != "Мадина" || got.Language != "tg" {
		t.Fatalf("имя и язык: %+v, %v", got, err)
	}
	bad := "fr"
	if _, err := e.prof.Update(ctx, e.parent, profile.UpdateProfileRequest{Language: &bad}); asAPIError(t, err).Fields["language"] == "" {
		t.Fatalf("неизвестный язык — fields.language, получено %v", err)
	}
	empty := "  "
	if _, err := e.prof.Update(ctx, e.parent, profile.UpdateProfileRequest{DisplayName: &empty}); asAPIError(t, err).Fields["displayName"] == "" {
		t.Fatalf("пустое имя — fields.displayName, получено %v", err)
	}
	// Аватар: не изображение и больше 5 МБ отклоняются с полем (крит. 5).
	if _, err := e.prof.RequestAvatar(ctx, e.parent, profile.UploadRequest{ContentType: "application/pdf", SizeBytes: 1000}); asAPIError(t, err).Fields["contentType"] == "" {
		t.Fatalf("pdf как аватар — fields.contentType, получено %v", err)
	}
	if _, err := e.prof.RequestAvatar(ctx, e.parent, profile.UploadRequest{ContentType: "image/png", SizeBytes: 5<<20 + 1}); asAPIError(t, err).Fields["sizeBytes"] == "" {
		t.Fatalf("больше 5 МБ — fields.sizeBytes, получено %v", err)
	}
	up, err := e.prof.RequestAvatar(ctx, e.parent, profile.UploadRequest{ContentType: "image/webp", SizeBytes: 200_000})
	if err != nil || up.UploadURL == "" {
		t.Fatalf("ссылка на загрузку: %+v, %v", up, err)
	}
	// Чужой файл подтвердить нельзя.
	if _, err := e.prof.ConfirmAvatar(ctx, e.self, up.FileID); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой файл — 404, получено %v", err)
	}
	me, err := e.prof.ConfirmAvatar(ctx, e.parent, up.FileID)
	if err != nil || me.AvatarURL == nil {
		t.Fatalf("аватар: %+v, %v", me, err)
	}
	// Личные файлы не расходуют квоту центра.
	var n int64
	e.db.Raw(`SELECT count(*) FROM files WHERE center_id = ?`, e.center).Scan(&n)
	if n != 0 {
		t.Fatalf("аватар попал в файлы центра: %d", n)
	}
}

func TestSYSACC050_PhoneNotChangedWithoutCode(t *testing.T) {
	e := newB7Env(t)
	ctx := context.Background()
	old := e.phoneOf(e.parent)
	const newPhone = "+992 93 111 22 33"
	if err := e.ident.RequestPhoneChange(ctx, actor(), e.parent, newPhone); err != nil {
		t.Fatalf("запрос смены: %v", err)
	}
	code := e.sender.codes["+992931112233"]
	if code == "" {
		t.Fatal("код на новый номер не отправлен")
	}
	if e.phoneOf(e.parent) != old {
		t.Fatal("номер изменился до подтверждения кодом")
	}
	if err := e.ident.ConfirmPhoneChange(ctx, actor(), e.parent, "000000"); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("неверный код — 401, получено %v", err)
	}
	if e.phoneOf(e.parent) != old {
		t.Fatal("номер изменился по неверному коду")
	}
	// Код смены номера не годится для входа: таблица кодов входа не затронута.
	if _, err := e.ident.VerifyOtp(ctx, newPhone, code); err == nil {
		t.Fatal("код смены номера не должен давать вход")
	}
	if err := e.ident.ConfirmPhoneChange(ctx, actor(), e.parent, code); err != nil {
		t.Fatalf("подтверждение: %v", err)
	}
	if e.phoneOf(e.parent) != "+992931112233" {
		t.Fatalf("номер после подтверждения: %s", e.phoneOf(e.parent))
	}
	// Повторное подтверждение тем же кодом — запроса уже нет.
	if err := e.ident.ConfirmPhoneChange(ctx, actor(), e.parent, code); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("повтор кода — 401, получено %v", err)
	}
	// Аудит без полного номера.
	var after string
	e.db.Raw(`SELECT after::text FROM audit_log WHERE action = 'account.phone_changed' ORDER BY id DESC LIMIT 1`).Scan(&after)
	if after == "" || strings.Contains(after, "1112233") {
		t.Fatalf("аудит смены номера должен быть с маской: %q", after)
	}
}

func TestSYSACC050_PhoneTaken(t *testing.T) {
	e := newB7Env(t)
	ctx := context.Background()
	taken := e.phoneOf(e.self)
	if err := e.ident.RequestPhoneChange(ctx, actor(), e.parent, taken); asAPIError(t, err).Fields["newPhone"] == "" {
		t.Fatalf("занятый номер — fields.newPhone, получено %v", err)
	}
	if err := e.ident.RequestPhoneChange(ctx, actor(), e.parent, e.phoneOf(e.parent)); asAPIError(t, err).Fields["newPhone"] == "" {
		t.Fatalf("свой же номер — fields.newPhone, получено %v", err)
	}
	// Номер заняли между запросом и подтверждением — смена отклонена.
	const newPhone = "+992 93 444 55 66"
	if err := e.ident.RequestPhoneChange(ctx, actor(), e.parent, newPhone); err != nil {
		t.Fatal(err)
	}
	code := e.sender.codes["+992934445566"]
	mustExecSQL(t, e.db, `UPDATE accounts SET phone = '+992934445566' WHERE id = ?`, e.self)
	if err := e.ident.ConfirmPhoneChange(ctx, actor(), e.parent, code); asAPIError(t, err).Fields["newPhone"] == "" {
		t.Fatalf("номер заняли до подтверждения — fields.newPhone, получено %v", err)
	}
	// Частота запросов — как у кода входа.
	if err := e.ident.RequestPhoneChange(ctx, actor(), e.parent, "+992 93 777 88 99"); asAPIError(t, err).Code != apierr.CodeLocked {
		t.Fatalf("повторный запрос раньше минуты — LOCKED, получено %v", err)
	}
}

func TestBR050_ChildPhotoHiddenFromCenter(t *testing.T) {
	e := newB7Env(t)
	ctx := context.Background()
	nick := "Алиша"
	child, err := e.prof.UpdateChild(ctx, e.parent, e.student, profile.UpdateChildRequest{DisplayName: &nick})
	if err != nil || child.DisplayName != "Алиша" {
		t.Fatalf("имя ребёнка: %+v, %v", child, err)
	}
	up, err := e.prof.RequestChildPhoto(ctx, e.parent, e.student, profile.UploadRequest{ContentType: "image/jpeg", SizeBytes: 100_000})
	if err != nil {
		t.Fatal(err)
	}
	child, err = e.prof.ConfirmChildPhoto(ctx, e.parent, e.student, up.FileID)
	if err != nil || child.PhotoURL == nil {
		t.Fatalf("фото ребёнка: %+v, %v", child, err)
	}
	// Чужой ребёнок — 404.
	if _, err := e.prof.UpdateChild(ctx, e.parent, e.other, profile.UpdateChildRequest{DisplayName: &nick}); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой ребёнок — 404, получено %v", err)
	}
	// Ребёнок со своим входом видит своё фото.
	me, err := e.prof.Get(ctx, e.self, &e.student, &e.center)
	if err != nil || me.StudentPhotoURL == nil {
		t.Fatalf("ученик должен видеть своё фото: %+v, %v", me, err)
	}
	// Центр и преподаватель фото не видят: в составе группы преподавателя нет ни ссылки, ни ключа файла.
	var key string
	e.db.Raw(`SELECT storage_key FROM account_files WHERE id = ?`, up.FileID).Scan(&key)
	grp, err := newJournal(e.db).TeacherGroup(ctx, e.center, e.tid, e.gid)
	if err != nil {
		t.Fatal(err)
	}
	raw, _ := json.Marshal(grp)
	if strings.Contains(string(raw), key) || strings.Contains(strings.ToLower(string(raw)), "photo") {
		t.Fatalf("фото ребёнка попало в состав группы преподавателя: %s", raw)
	}
}

func TestSYSACC050_StaffPassword(t *testing.T) {
	te := newTeacherEnv(t)
	authSvc := auth.NewService(te.db, auth.NewRepository(te.db), auth.NewTokenService("test-secret", time.Minute, time.Hour), audit.New(), 4)
	const login, pass = "teach.b7", "Pass12345"
	mustExecSQL(t, te.db, `DELETE FROM access_credentials WHERE owner_kind = 'staff' AND owner_id = ?`, te.tid)
	seedStaffCred(t, te.db, authSvc, te.tid, login, pass, false, time.Now())
	ctx := context.Background()
	if err := authSvc.ChangeOwnStaffPassword(ctx, te.tid, "wrong-pass", "NewPass123"); asAPIError(t, err).Code != apierr.CodeUnauthorized {
		t.Fatalf("неверный текущий пароль — 401, получено %v", err)
	}
	if err := authSvc.ChangeOwnStaffPassword(ctx, te.tid, pass, "NewPass123"); err != nil {
		t.Fatalf("смена пароля: %v", err)
	}
	if _, err := authSvc.StaffLogin(ctx, auth.LoginRequest{Login: login, Password: "NewPass123"}); err != nil {
		t.Fatalf("вход с новым паролем: %v", err)
	}
	var n int64
	te.db.Raw(`SELECT count(*) FROM audit_log WHERE action = 'auth.password_changed'`).Scan(&n)
	if n == 0 {
		t.Fatal("смена пароля должна писаться в аудит")
	}
}

// HTTP: профиль родителя, смена телефона, пароль без парольного входа, фото ребёнка.
func TestSYSACC050_HTTP(t *testing.T) {
	te := newTeacherEnv(t)
	var sid, acc int64
	te.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id LIMIT 1", te.gid).Scan(&sid)
	te.db.Raw(`INSERT INTO accounts (phone) VALUES (?) RETURNING id`, "+99291"+time.Now().Format("150405.000000")[7:]).Scan(&acc)
	mustExecSQL(t, te.db, `INSERT INTO student_guardians (tenant_id, student_id, account_id) VALUES (?, ?, ?)`, te.center, sid, acc)
	parent, _, err := te.tokens.IssueMembership(auth.Membership{AccountID: acc, TenantID: te.center, Role: auth.RoleParent, Name: "Родитель", Phone: "+992900000091"})
	if err != nil {
		t.Fatal(err)
	}
	if code, body := te.call(parent, http.MethodPatch, "/me/profile", `{"displayName":"Мама","language":"tg"}`); code != http.StatusOK || !strings.Contains(body, `"language":"tg"`) {
		t.Fatalf("PATCH профиля: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodGet, "/me/profile", ""); code != http.StatusOK || !strings.Contains(body, `"displayName":"Мама"`) {
		t.Fatalf("GET профиля: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodPost, "/me/profile/avatar", `{"contentType":"text/html","sizeBytes":10}`); code != http.StatusBadRequest || !strings.Contains(body, "contentType") {
		t.Fatalf("аватар не изображение: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodPost, "/me/profile/password", `{"currentPassword":"x","newPassword":"NewPass123"}`); code != http.StatusConflict {
		t.Fatalf("пароль у входа по коду: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodPost, "/me/profile/phone", `{"newPhone":"+992 93 222 33 44"}`); code != http.StatusOK {
		t.Fatalf("запрос смены номера: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodPost, "/me/profile/phone/confirm", `{"code":"000000"}`); code != http.StatusUnauthorized {
		t.Fatalf("неверный код: %d %s", code, body)
	}
	path := "/me/children/" + strconv.FormatInt(sid, 10)
	if code, body := te.call(parent, http.MethodPatch, path+"/profile", `{"displayName":"Алиша"}`); code != http.StatusOK || !strings.Contains(body, "Алиша") {
		t.Fatalf("профиль ребёнка: %d %s", code, body)
	}
	if code, body := te.call(parent, http.MethodPost, path+"/photo", `{"contentType":"image/png","sizeBytes":1000}`); code != http.StatusOK || !strings.Contains(body, "uploadUrl") {
		t.Fatalf("фото ребёнка: %d %s", code, body)
	}
	// Преподаватель без аккаунта (вход по паролю) профиля аккаунта не имеет.
	if code, _ := te.call(te.token(te.center, &te.tid), http.MethodGet, "/me/profile", ""); code != http.StatusForbidden {
		t.Fatalf("профиль без аккаунта — 403, получено %d", code)
	}
}
