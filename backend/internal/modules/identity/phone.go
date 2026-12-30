package identity

import (
	"context"
	"errors"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func errPhoneTaken() error {
	return apierr.Field("Этот номер уже используется другим аккаунтом", "newPhone", "Номер занят")
}

// phoneTaken — принадлежит ли номер другому аккаунту.
func (s *Service) phoneTaken(ctx context.Context, tx *gorm.DB, accountID int64, phone string) (bool, error) {
	return s.repo.PhoneUsedByOther(ctx, tx, accountID, phone)
}

// RequestPhoneChange отправляет код на новый номер (SYS-ACC-050). Номер не меняется до подтверждения; занятый
// другим аккаунтом номер не принимается; частота запросов — как у кода входа (SYS-ACC-030, BR-025), в том числе
// по самому новому номеру, чтобы через смену номера нельзя было засыпать чужой телефон SMS.
func (s *Service) RequestPhoneChange(ctx context.Context, _ audit.Actor, accountID int64, newPhone string) error {
	norm := normalizePhone(newPhone)
	if norm == "" {
		return apierr.Field("Укажите новый номер телефона", "newPhone", "Номер обязателен")
	}
	current, err := s.repo.AccountPhone(ctx, accountID)
	if err != nil {
		return err
	}
	if current == norm {
		return apierr.Field("Это ваш текущий номер", "newPhone", "Укажите другой номер")
	}
	if taken, err := s.phoneTaken(ctx, s.db, accountID, norm); err != nil {
		return err
	} else if taken {
		return errPhoneTaken()
	}
	now := time.Now().UTC()
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		prev, err := s.repo.PhoneChangeForUpdate(ctx, tx, accountID)
		switch {
		case err != nil:
			return err
		case prev == nil:
		default:
			if prev.Attempts >= otpMaxAttempts && now.Before(prev.ExpiresAt) {
				return apierr.New(apierr.CodeLocked, "Слишком много попыток. Повторите позже")
			}
			if now.Sub(prev.RequestedAt) < otpResendWindow*time.Second {
				return apierr.New(apierr.CodeLocked, "Код уже отправлен. Повторите через минуту")
			}
		}
		recent, err := s.repo.RecentPhoneChangeTo(ctx, tx, norm, accountID, now.Add(-otpResendWindow*time.Second))
		if err != nil {
			return err
		}
		if recent {
			return apierr.New(apierr.CodeLocked, "Код уже отправлен. Повторите через минуту")
		}
		code, err := genCode()
		if err != nil {
			return err
		}
		hash, err := hashCode(code)
		if err != nil {
			return err
		}
		r := PhoneChange{AccountID: accountID, NewPhone: norm, CodeHash: hash, ExpiresAt: now.Add(otpTTLMinutes * time.Minute), RequestedAt: now}
		if err := s.repo.SavePhoneChange(ctx, tx, &r); err != nil {
			return err
		}
		return s.sms.Send(ctx, norm, code)
	})
}

// ConfirmPhoneChange меняет номер по коду с нового номера; смена пишется в аудит с маской номеров.
// Учёт неверных попыток — вне транзакции успеха, чтобы откат не обнулял счётчик (как у VerifyOtp).
func (s *Service) ConfirmPhoneChange(ctx context.Context, actor audit.Actor, accountID int64, code string) error {
	now := time.Now().UTC()
	invalid := apierr.New(apierr.CodeUnauthorized, "Неверный код")
	r, err := s.repo.PhoneChange(ctx, accountID)
	if err != nil {
		return err
	}
	if r == nil {
		return invalid
	}
	if r.Attempts >= otpMaxAttempts {
		return apierr.New(apierr.CodeLocked, "Слишком много попыток. Повторите позже")
	}
	if now.After(r.ExpiresAt) {
		return invalid
	}
	if code == "" || !checkCode(r.CodeHash, code) {
		upd := map[string]any{"attempts": r.Attempts + 1}
		if r.Attempts+1 >= otpMaxAttempts {
			upd["expires_at"] = now.Add(otpLockMinutes * time.Minute) // блокировка (BR-025)
		}
		if err := s.repo.UpdatePhoneChange(ctx, accountID, upd); err != nil {
			return err
		}
		return invalid
	}
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		old, err := s.repo.LockAccountPhone(ctx, tx, accountID)
		if err != nil {
			return err
		}
		if taken, err := s.phoneTaken(ctx, tx, accountID, r.NewPhone); err != nil {
			return err
		} else if taken {
			return errPhoneTaken()
		}
		if err := s.repo.SetAccountPhone(ctx, tx, accountID, r.NewPhone); err != nil {
			var pgErr *pgconn.PgError
			if errors.As(err, &pgErr) && pgErr.Code == "23505" {
				return errPhoneTaken()
			}
			return err
		}
		if err := s.repo.DeletePhoneChange(ctx, tx, accountID); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{Actor: actor, Action: "account.phone_changed", EntityType: "account",
			EntityID: strconv.FormatInt(accountID, 10), Before: map[string]any{"phone": maskPhone(old)},
			After: map[string]any{"phone": maskPhone(r.NewPhone)}, Reason: "Смена номера телефона с подтверждением кодом"})
	})
}
