// Package telegram — привязка аккаунта к чату Telegram и приём вебхука бота (INT-NTF-010). Привязка:
// пользователь делится контактом с ботом → по телефону находим аккаунт → сохраняем chat_id. После
// этого notify.TelegramChannel доставляет уведомления в привязанный чат.
package telegram

import (
	"context"
	"fmt"
	"strings"
	"time"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Link — привязка аккаунта к чату Telegram.
type Link struct {
	AccountID int64     `gorm:"column:account_id;primaryKey"`
	ChatID    int64     `gorm:"column:chat_id"`
	LinkedAt  time.Time `gorm:"column:linked_at"`
}

// TableName задаёт имя таблицы для GORM.
func (Link) TableName() string { return "telegram_links" }

// AccountFinder находит аккаунт по цифрам телефона (реализует identity.Repository).
type AccountFinder func(ctx context.Context, phoneDigits string) (accountID int64, ok bool, err error)

// Repository — доступ к привязкам.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// Link привязывает аккаунт к чату: один чат — один аккаунт (прежняя привязка этого чата снимается).
func (r *Repository) Link(ctx context.Context, accountID, chatID int64) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("chat_id = ? AND account_id <> ?", chatID, accountID).Delete(&Link{}).Error; err != nil {
			return fmt.Errorf("telegram: unlink chat: %w", err)
		}
		l := Link{AccountID: accountID, ChatID: chatID, LinkedAt: time.Now().UTC()}
		return tx.Clauses(clause.OnConflict{
			Columns:   []clause.Column{{Name: "account_id"}},
			DoUpdates: clause.AssignmentColumns([]string{"chat_id", "linked_at"}),
		}).Create(&l).Error
	})
}

// ChatID возвращает чат, привязанный к аккаунту (ok=false — нет привязки).
func (r *Repository) ChatID(ctx context.Context, accountID int64) (int64, bool, error) {
	var l Link
	res := r.db.WithContext(ctx).Where("account_id = ?", accountID).Limit(1).Find(&l)
	if res.Error != nil {
		return 0, false, fmt.Errorf("telegram: chat id: %w", res.Error)
	}
	return l.ChatID, res.RowsAffected > 0, nil
}

// Service обрабатывает вебхук бота и резолвит чат для доставки.
type Service struct {
	repo    *Repository
	findAcc AccountFinder
}

// NewService создаёт сервис привязок.
func NewService(repo *Repository, finder AccountFinder) *Service {
	return &Service{repo: repo, findAcc: finder}
}

// Update — минимальная модель апдейта Bot API (нужны только чат и присланный контакт).
type Update struct {
	Message *struct {
		Chat struct {
			ID int64 `json:"id"`
		} `json:"chat"`
		Contact *struct {
			PhoneNumber string `json:"phone_number"`
		} `json:"contact"`
	} `json:"message"`
}

// HandleUpdate обрабатывает апдейт: если прислан контакт — привязывает чат к аккаунту по телефону.
// Прочие апдейты игнорируются (вебхук всегда должен отвечать успехом).
func (s *Service) HandleUpdate(ctx context.Context, u Update) error {
	if u.Message == nil || u.Message.Contact == nil {
		return nil
	}
	digits := digitsOnly(u.Message.Contact.PhoneNumber)
	if digits == "" {
		return nil
	}
	accountID, ok, err := s.findAcc(ctx, digits)
	if err != nil {
		return err
	}
	if !ok {
		return nil // контакт без аккаунта в системе — молча игнорируем
	}
	return s.repo.Link(ctx, accountID, u.Message.Chat.ID)
}

// Resolve возвращает чат аккаунта для доставки (notify.TelegramChannel).
func (s *Service) Resolve(ctx context.Context, accountID int64) (int64, bool, error) {
	return s.repo.ChatID(ctx, accountID)
}

func digitsOnly(s string) string {
	var b strings.Builder
	for _, r := range s {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	return b.String()
}
