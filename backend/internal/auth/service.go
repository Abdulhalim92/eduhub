package auth

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"math"
	"strings"
	"time"
	"unicode"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/credentials"
	"github.com/line/eduhub-backend/pkg/apierr"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// Блокировка подбора пароля (BR-025).
const (
	lockAfter    = 5
	lockDuration = 15 * time.Minute

	// tempPasswordTTL — срок действия временного пароля с момента выдачи (Q-023, SYS-ACC-010, BR-025).
	tempPasswordTTL = 24 * time.Hour
)

// Service реализует вход и смену пароля.
type Service struct {
	db         *gorm.DB
	repo       *Repository
	tokens     *TokenService
	audit      *audit.Recorder
	bcryptCost int

	dummyHash []byte
	compare   func(hash, password []byte) error
}

// NewService создаёт сервис auth.
func NewService(db *gorm.DB, repo *Repository, tokens *TokenService, rec *audit.Recorder, bcryptCost int) *Service {
	return &Service{db: db, repo: repo, tokens: tokens, audit: rec, bcryptCost: bcryptCost,
		dummyHash: newDummyHash(bcryptCost), compare: bcrypt.CompareHashAndPassword}
}

// newDummyHash — хеш случайной строки той же стоимости, что и реальные пароли.
// Нужен, чтобы вход с несуществующим логином занимал столько же времени, сколько с неверным паролем.
func newDummyHash(cost int) []byte {
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return nil
	}
	h, err := bcrypt.GenerateFromPassword([]byte(hex.EncodeToString(raw)), cost)
	if err != nil {
		return nil
	}
	return h
}

// checkPassword сверяет пароль с хешем; при отсутствии хеша (нет такого логина)
// выполняет сравнение с фиктивным хешем и возвращает false.
func (s *Service) checkPassword(hash *string, password string) bool {
	if hash == nil {
		_ = s.compare(s.dummyHash, []byte(password))
		return false
	}
	return s.compare([]byte(*hash), []byte(password)) == nil
}

// SetPasswordCompare подменяет функцию сравнения хешей (только для тестов).
func (s *Service) SetPasswordCompare(fn func(hash, password []byte) error) {
	s.compare = fn
}

// HashPassword возвращает bcrypt-хеш (используется сидером и сменой пароля).
func (s *Service) HashPassword(raw string) (string, error) {
	b, err := bcrypt.GenerateFromPassword([]byte(raw), s.bcryptCost)
	if err != nil {
		return "", fmt.Errorf("auth: hash: %w", err)
	}
	return string(b), nil
}

// Login проверяет логин/пароль с учётом блокировки подбора и выдаёт токены.
func (s *Service) Login(ctx context.Context, req LoginRequest) (Session, error) {
	login := normalizeLogin(req.Login)
	u, err := s.authenticate(ctx, login, req.Password)
	if err != nil {
		return Session{}, err
	}
	return s.session(ctx, u)
}

// authenticate — общая проверка: блокировка → логин/пароль → активность.
// Одинаковое сообщение для «нет логина» и «неверный пароль», чтобы не раскрывать существование логина.
func (s *Service) authenticate(ctx context.Context, login, password string) (*User, error) {
	att, err := s.repo.Attempt(ctx, login)
	if err != nil {
		return nil, err
	}
	if att != nil && att.LockedUntil != nil && att.LockedUntil.After(time.Now()) {
		mins := int(math.Ceil(time.Until(*att.LockedUntil).Minutes()))
		return nil, apierr.New(apierr.CodeLocked, fmt.Sprintf("Слишком много неудачных попыток. Повторите через %d мин", mins))
	}

	u, err := s.repo.FindByLogin(ctx, login)
	if err != nil {
		return nil, err
	}
	var hash *string
	if u != nil {
		hash = &u.PasswordHash
	}
	if !s.checkPassword(hash, password) {
		if err := s.registerFailure(ctx, login, att); err != nil {
			return nil, err
		}
		return nil, apierr.New(apierr.CodeUnauthorized, "Неверный логин или пароль")
	}

	if err := s.repo.ClearAttempt(ctx, login); err != nil {
		return nil, err
	}
	if !u.Active {
		return nil, apierr.New(apierr.CodeForbidden, "Доступ закрыт. Обратитесь к администратору центра")
	}
	// Истёкший временный пароль недействителен — ни для входа, ни для смены (Q-023, BR-025).
	if u.MustChangePassword && u.TempPasswordExpiresAt != nil && time.Now().UTC().After(*u.TempPasswordExpiresAt) {
		return nil, apierr.New(apierr.CodeUnauthorized, "Временный пароль истёк. Запросите новый")
	}
	return u, nil
}

func (s *Service) registerFailure(ctx context.Context, login string, att *LoginAttempt) error {
	if att == nil {
		att = &LoginAttempt{Login: login}
	}
	att.FailCount++
	if att.FailCount >= lockAfter {
		att.FailCount = 0
		until := time.Now().Add(lockDuration)
		att.LockedUntil = &until
	}
	return s.repo.SaveAttempt(ctx, att)
}

// ChangePassword меняет пароль после проверки текущего (POST /auth/password).
func (s *Service) ChangePassword(ctx context.Context, req ChangePasswordRequest) (Session, error) {
	login := normalizeLogin(req.Login)
	u, err := s.authenticate(ctx, login, req.Password)
	if err != nil {
		return Session{}, err
	}
	if err := validateNewPassword(req.NewPassword, req.Password); err != nil {
		return Session{}, err
	}
	hash, err := s.HashPassword(req.NewPassword)
	if err != nil {
		return Session{}, err
	}
	now := time.Now().UTC()
	u.PasswordHash = hash
	u.MustChangePassword = false
	u.TempPasswordExpiresAt = nil
	u.PasswordChangedAt = &now
	if err := s.repo.SaveUser(ctx, u); err != nil {
		return Session{}, err
	}
	// Пароль в журнал не попадает (BR-025) — только факт смены.
	if err := s.audit.Log(ctx, s.db, audit.Event{
		Actor:      audit.Actor{Name: u.Name, Role: RoleLabel(u.Role), Device: "Страница входа"},
		Action:     "auth.password_changed",
		EntityType: "user",
		EntityID:   u.Login,
		EntityName: u.Name,
		Reason:     u.Name + " сменил пароль",
	}); err != nil {
		return Session{}, err
	}
	return s.session(ctx, u)
}

// ProvisionCenterAdmin создаёт владельца центра (users, role center_admin) с одноразовым паролем
// в переданной транзакции tx — атомарно с созданием центра (PLT-CTR-020, BR-025). Возвращает пароль
// открытым текстом единожды для показа; в журнал и ответы он не попадает.
func (s *Service) ProvisionCenterAdmin(ctx context.Context, tx *gorm.DB, centerID int64, name, login string) (string, string, error) {
	login = normalizeLogin(login)
	// Тело запроса (POST /centers, одобрение заявки) называет поле adminLogin — переносим подсказку
	// под это имя, иначе клиент не подсветит нужное поле (ValidateLogin отдаёт поле "login").
	if _, aerr := credentials.ValidateLogin(login); aerr != nil {
		return "", "", apierr.Field(aerr.Message, "adminLogin", aerr.Fields["login"])
	}
	var n int64
	if err := tx.WithContext(ctx).Model(&User{}).Where("login = ?", login).Count(&n).Error; err != nil {
		return "", "", fmt.Errorf("auth: login check: %w", err)
	}
	if n > 0 {
		return "", "", apierr.Field("Логин администратора уже занят", "adminLogin", "Выберите другой логин")
	}
	password, err := credentials.GeneratePassword(10)
	if err != nil {
		return "", "", err
	}
	hash, err := s.HashPassword(password)
	if err != nil {
		return "", "", err
	}
	exp := time.Now().UTC().Add(tempPasswordTTL)
	u := User{Login: login, PasswordHash: hash, Role: RoleCenterAdmin, Name: name, TenantID: &centerID, MustChangePassword: true, TempPasswordExpiresAt: &exp, Active: true}
	if err := tx.WithContext(ctx).Create(&u).Error; err != nil {
		return "", "", fmt.Errorf("auth: create center admin: %w", err)
	}
	return login, password, nil
}

// ResetCenterAdmin перевыдаёт владельцу центра (center_admin) одноразовый пароль (POST
// /centers/{id}/admin-access, PLT-CTR, BR-025): логин сохраняется, пароль меняется, must_change=true.
// Пароль возвращается открытым текстом единожды и в журнал не попадает. Требует причину (BR).
func (s *Service) ResetCenterAdmin(ctx context.Context, actor audit.Actor, centerID int64, reason string) (login, password string, err error) {
	reason = strings.TrimSpace(reason)
	if len([]rune(reason)) < 5 {
		return "", "", apierr.Field("Укажите основание (минимум 5 символов)", "reason", "Минимум 5 символов")
	}
	u, err := s.repo.FindCenterAdmin(ctx, centerID)
	if err != nil {
		return "", "", err
	}
	if u == nil {
		return "", "", apierr.NotFound("У центра нет администратора")
	}
	password, err = credentials.GeneratePassword(10)
	if err != nil {
		return "", "", err
	}
	hash, err := s.HashPassword(password)
	if err != nil {
		return "", "", err
	}
	exp := time.Now().UTC().Add(tempPasswordTTL)
	u.PasswordHash = hash
	u.MustChangePassword = true
	u.TempPasswordExpiresAt = &exp
	u.Active = true
	if err := s.repo.SaveUser(ctx, u); err != nil {
		return "", "", err
	}
	// Пароль в журнал не попадает (BR-025) — только факт сброса с основанием.
	if err := s.audit.Log(ctx, s.db, audit.Event{
		Actor:      actor,
		Action:     "access.admin_reset",
		EntityType: "center",
		EntityID:   fmt.Sprintf("%d", centerID),
		EntityName: u.Name,
		Reason:     reason,
	}); err != nil {
		return "", "", err
	}
	return u.Login, password, nil
}

// Refresh обменивает refresh-токен на новую пару (POST /auth/refresh).
func (s *Service) Refresh(ctx context.Context, refreshToken string) (RefreshResult, error) {
	claims, err := s.tokens.VerifyRefresh(refreshToken)
	if err != nil {
		return RefreshResult{}, err
	}
	if claims.Typ != "" {
		revoked, err := s.repo.IsRevoked(ctx, claims.ID)
		if err != nil {
			return RefreshResult{}, err
		}
		if revoked {
			return RefreshResult{}, apierr.New(apierr.CodeUnauthorized, "Недействительный токен")
		}
	}
	if claims.StaffID != nil {
		status, err := s.repo.StaffStatus(ctx, *claims.StaffID)
		if err != nil {
			return RefreshResult{}, err
		}
		if err := StaffAccessError(status); err != nil {
			return RefreshResult{}, err
		}
	}
	access, refresh, err := s.tokens.reissue(claims)
	if err != nil {
		return RefreshResult{}, err
	}
	return RefreshResult{Token: access, RefreshToken: refresh}, nil
}

func (s *Service) session(ctx context.Context, u *User) (Session, error) {
	access, refresh, err := s.tokens.Issue(*u)
	if err != nil {
		return Session{}, err
	}
	sess := Session{
		Login:        u.Login,
		Role:         u.Role,
		RoleLabel:    RoleLabel(u.Role),
		Name:         u.Name,
		MustChange:   u.MustChangePassword,
		Cabinet:      cabinetRoles[u.Role],
		Token:        access,
		RefreshToken: refresh,
	}
	if u.TenantID != nil {
		name, err := s.repo.CenterName(ctx, *u.TenantID)
		if err != nil {
			return Session{}, err
		}
		sess.CenterID = u.TenantID
		sess.CenterName = &name
	}
	return sess, nil
}

func normalizeLogin(raw string) string {
	return strings.ToLower(strings.TrimSpace(raw))
}

// validateNewPassword повторяет правило контракта: не короче 8, буква и цифра, не равен текущему.
func validateNewPassword(np, current string) error {
	var hasLetter, hasDigit bool
	for _, r := range np {
		switch {
		case unicode.IsLetter(r):
			hasLetter = true
		case unicode.IsDigit(r):
			hasDigit = true
		}
	}
	if len([]rune(np)) < 8 || !hasLetter || !hasDigit {
		return apierr.Field("Пароль слишком простой", "newPassword", "Не короче 8 символов, с буквой и цифрой")
	}
	if np == current {
		return apierr.Field("Новый пароль совпадает с текущим", "newPassword", "Придумайте другой пароль")
	}
	return nil
}

// Logout отзывает refresh-токен (POST /auth/logout). Невалидный, истёкший, не-refresh токен и токен
// старого формата без typ — тихий успех без записи: ответ не раскрывает валидность токена.
func (s *Service) Logout(ctx context.Context, actor audit.Actor, refreshToken string) error {
	claims, err := s.tokens.VerifyRefresh(refreshToken)
	if err != nil || claims.Typ == "" || claims.ID == "" || claims.ExpiresAt == nil {
		return nil
	}
	inserted, err := s.repo.RevokeRefresh(ctx, claims.ID, claims.ExpiresAt.Time)
	if err != nil || !inserted {
		return err
	}
	if actor.Name == "" {
		actor.Name = claims.Name
	}
	if actor.Role == "" {
		actor.Role = RoleLabel(claims.Role)
	}
	if actor.UID == 0 {
		actor.UID = claims.UID
	}
	if err := s.audit.Log(ctx, s.db, audit.Event{
		Actor:      actor,
		Action:     "auth.logout",
		EntityType: "user",
		EntityID:   claims.Login,
		EntityName: claims.Name,
		Reason:     "Выход из системы",
	}); err != nil {
		return err
	}
	return nil
}

// PurgeExpiredRevoked удаляет записи об отозванных токенах, срок которых истёк.
func (s *Service) PurgeExpiredRevoked(ctx context.Context, now time.Time) (int64, error) {
	return s.repo.PurgeExpiredRevoked(ctx, now)
}
