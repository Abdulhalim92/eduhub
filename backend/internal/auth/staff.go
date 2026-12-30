package auth

import (
	"context"
	"fmt"
	"math"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Сообщения отказа сотруднику (BR-044, SYS-ACC-010).
const (
	StaffSuspendedMessage = "Доступ приостановлен: центр перешёл на тариф с меньшим лимитом"
	staffClosedMessage    = "Доступ закрыт. Обратитесь к администратору центра"
)

// staffAttemptKey — ключ login_attempts для входа сотрудника (отдельно от users.login).
func staffAttemptKey(login string) string { return "staff:" + login }

// StaffAccessError возвращает отказ по статусу сотрудника (nil — доступ открыт).
func StaffAccessError(status string) error {
	switch status {
	case "active":
		return nil
	case "suspended":
		return apierr.New(apierr.CodeForbidden, StaffSuspendedMessage)
	default:
		return apierr.New(apierr.CodeForbidden, staffClosedMessage)
	}
}

// StaffLogin — вход преподавателя по логину и паролю центра (POST /auth/staff/login).
// При must_change токены не выдаются: до смены пароля сессии нет.
func (s *Service) StaffLogin(ctx context.Context, req LoginRequest) (Session, error) {
	login := normalizeLogin(req.Login)
	row, err := s.staffAuthenticate(ctx, login, req.Password)
	if err != nil {
		return Session{}, err
	}
	if row.MustChange {
		return Session{Login: login, Role: RoleTeacher, RoleLabel: RoleLabel(RoleTeacher), Name: row.Name,
			CenterID: &row.CenterID, CenterName: &row.CenterName, MustChange: true}, nil
	}
	return s.staffSession(login, row)
}

// StaffChangePassword меняет временный пароль сотрудника (POST /auth/staff/password, BR-025).
func (s *Service) StaffChangePassword(ctx context.Context, req ChangePasswordRequest) (Session, error) {
	login := normalizeLogin(req.Login)
	row, err := s.staffAuthenticate(ctx, login, req.Password)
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
	if err := s.repo.SetStaffPassword(ctx, row.CredentialID, hash); err != nil {
		return Session{}, err
	}
	if err := s.audit.Log(ctx, s.db, audit.Event{
		Actor:      audit.Actor{Name: row.Name, Role: RoleLabel(RoleTeacher), Device: "Страница входа"},
		Action:     "auth.password_changed",
		EntityType: "staff",
		EntityID:   fmt.Sprintf("%d", row.StaffID),
		EntityName: row.Name,
		Reason:     row.Name + " сменил пароль",
	}); err != nil {
		return Session{}, err
	}
	return s.staffSession(login, row)
}

// staffAuthenticate: блокировка → логин/пароль → статус сотрудника и центра → срок временного пароля.
func (s *Service) staffAuthenticate(ctx context.Context, login, password string) (*StaffCredential, error) {
	key := staffAttemptKey(login)
	att, err := s.repo.Attempt(ctx, key)
	if err != nil {
		return nil, err
	}
	if att != nil && att.LockedUntil != nil && att.LockedUntil.After(time.Now()) {
		mins := int(math.Ceil(time.Until(*att.LockedUntil).Minutes()))
		return nil, apierr.New(apierr.CodeLocked, fmt.Sprintf("Слишком много неудачных попыток. Повторите через %d мин", mins))
	}
	row, err := s.repo.StaffCredentialByLogin(ctx, login)
	if err != nil {
		return nil, err
	}
	var hash *string
	if row != nil {
		hash = &row.PasswordHash
	}
	if !s.checkPassword(hash, password) {
		if err := s.registerFailure(ctx, key, att); err != nil {
			return nil, err
		}
		return nil, apierr.New(apierr.CodeUnauthorized, "Неверный логин или пароль")
	}
	if err := s.repo.ClearAttempt(ctx, key); err != nil {
		return nil, err
	}
	if err := StaffAccessError(row.Status); err != nil {
		return nil, err
	}
	if row.Role != RoleTeacher {
		return nil, apierr.New(apierr.CodeForbidden, "Администратор входит в веб-кабинет центра")
	}
	if row.CenterStatus == "blocked" || row.SubscriptionState == "suspended" {
		return nil, apierr.New(apierr.CodeForbidden, "Центр недоступен. Обратитесь к центру")
	}
	if row.MustChange && time.Now().UTC().After(row.IssuedAt.Add(tempPasswordTTL)) {
		return nil, apierr.New(apierr.CodeUnauthorized, "Временный пароль истёк. Запросите новый")
	}
	return row, nil
}

func (s *Service) staffSession(login string, row *StaffCredential) (Session, error) {
	m := Membership{TenantID: row.CenterID, Role: RoleTeacher, Name: row.Name, Phone: login, StaffID: &row.StaffID}
	if row.AccountID != nil {
		m.AccountID = *row.AccountID
	}
	access, refresh, err := s.tokens.IssueMembership(m)
	if err != nil {
		return Session{}, err
	}
	return Session{Login: login, Role: RoleTeacher, RoleLabel: RoleLabel(RoleTeacher), Name: row.Name,
		CenterID: &row.CenterID, CenterName: &row.CenterName, Token: access, RefreshToken: refresh}, nil
}

// ChangeOwnStaffPassword — смена пароля сотрудником из профиля (SYS-ACC-050): текущий пароль проверяется с той же
// блокировкой после серии ошибок, что и вход (BR-025); правила нового пароля — как у POST /auth/staff/password.
// Сотрудник без выданного логина — 409 (вход только по SMS-коду, пароля нет).
func (s *Service) ChangeOwnStaffPassword(ctx context.Context, staffID int64, current, newPassword string) error {
	var login string
	res := s.db.WithContext(ctx).Table("access_credentials").Select("login").Where("owner_kind = 'staff' AND owner_id = ?", staffID).Limit(1).Scan(&login)
	if res.Error != nil {
		return fmt.Errorf("auth: own credential: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return apierr.New(apierr.CodeConflict, "Вход по SMS-коду: пароля нет")
	}
	_, err := s.StaffChangePassword(ctx, ChangePasswordRequest{Login: login, Password: current, NewPassword: newPassword})
	return err
}
