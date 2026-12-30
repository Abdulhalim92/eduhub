package messaging

import (
	"context"
	"log/slog"
	"strconv"
	"strings"
	"unicode/utf8"

	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/filestore"
	"gorm.io/gorm"
)

// Notifier — уведомление о новом сообщении (без текста).
type Notifier interface {
	Notify(ctx context.Context, r notify.Request) (notify.NotificationDTO, error)
}

// Service — личные сообщения.
type Service struct {
	repo   *Repository
	store  filestore.Storage
	notify Notifier
	idem   *idempotency.Store
}

// NewService создаёт сервис сообщений.
func NewService(repo *Repository, store filestore.Storage, n Notifier, idem *idempotency.Store) *Service {
	return &Service{repo: repo, store: store, notify: n, idem: idem}
}

// Contacts — возможные собеседники аккаунта.
func (s *Service) Contacts(ctx context.Context, accountID int64) ([]ContactDTO, error) {
	rows, err := s.repo.Contacts(ctx, accountID)
	if err != nil {
		return nil, err
	}
	order := []int64{}
	byID := map[int64]*ContactDTO{}
	for _, r := range rows {
		c, ok := byID[r.AccountID]
		if !ok {
			c = &ContactDTO{AccountID: r.AccountID}
			byID[r.AccountID] = c
			order = append(order, r.AccountID)
		}
		c.Roles = append(c.Roles, RoleDTO{Role: r.Role, CenterID: r.CenterID, CenterName: r.CenterName})
	}
	peers, err := s.peers(ctx, order)
	if err != nil {
		return nil, err
	}
	out := make([]ContactDTO, 0, len(order))
	for _, id := range order {
		c := byID[id]
		p := peers[id]
		c.Name, c.AvatarURL = p.Name, p.AvatarURL
		out = append(out, *c)
	}
	return out, nil
}

// canChat — есть ли общий центр с собеседником (BR-049).
func (s *Service) canChat(ctx context.Context, tx *gorm.DB, a, b int64) (bool, error) {
	if a == b {
		return false, nil
	}
	return s.repo.SharesCenter(ctx, tx, a, b)
}

// peers — имя и фото собеседников; фото — только взрослых: у ученика со своим входом фото в чате не
// показывается (BR-050).
func (s *Service) peers(ctx context.Context, ids []int64) (map[int64]PeerDTO, error) {
	out := map[int64]PeerDTO{}
	if len(ids) == 0 {
		return out, nil
	}
	rows, err := s.repo.Peers(ctx, ids)
	if err != nil {
		return nil, err
	}
	for _, r := range rows {
		p := PeerDTO{AccountID: r.ID, Name: r.Name}
		if r.AvatarKey != "" && !r.IsStudent {
			if u, err := s.store.DownloadURL(r.AvatarKey); err == nil {
				p.AvatarURL = &u
			}
		}
		out[r.ID] = p
	}
	return out, nil
}

// Open находит или создаёт диалог с собеседником; без общего центра — 404 (человек «не найден»).
func (s *Service) Open(ctx context.Context, accountID, peerID int64) (DialogDTO, error) {
	ok, err := s.canChat(ctx, s.repo.DB(), accountID, peerID)
	if err != nil {
		return DialogDTO{}, err
	}
	if !ok {
		return DialogDTO{}, apierr.NotFound("Собеседник не найден")
	}
	id, err := s.repo.UpsertDialog(ctx, min(accountID, peerID), max(accountID, peerID))
	if err != nil {
		return DialogDTO{}, err
	}
	return s.dialog(ctx, accountID, id)
}

// participant возвращает собеседника, если аккаунт — участник диалога; иначе 404 (не раскрываем чужие диалоги).
func (s *Service) participant(ctx context.Context, tx *gorm.DB, accountID, dialogID int64) (int64, error) {
	peer, found, err := s.repo.DialogPeer(ctx, tx, accountID, dialogID)
	if err != nil {
		return 0, err
	}
	if !found {
		return 0, apierr.NotFound("Диалог не найден")
	}
	return peer, nil
}

// Dialogs — диалоги аккаунта, свежие сверху.
func (s *Service) Dialogs(ctx context.Context, accountID int64) ([]DialogDTO, error) {
	ids, err := s.repo.DialogIDs(ctx, accountID)
	if err != nil {
		return nil, err
	}
	out := make([]DialogDTO, 0, len(ids))
	for _, id := range ids {
		d, err := s.dialog(ctx, accountID, id)
		if err != nil {
			return nil, err
		}
		out = append(out, d)
	}
	return out, nil
}

func (s *Service) dialog(ctx context.Context, accountID, dialogID int64) (DialogDTO, error) {
	peer, err := s.participant(ctx, s.repo.DB(), accountID, dialogID)
	if err != nil {
		return DialogDTO{}, err
	}
	out := DialogDTO{ID: dialogID}
	if out.Unread, err = s.repo.Unread(ctx, accountID, dialogID); err != nil {
		return DialogDTO{}, err
	}
	last, err := s.repo.LastMessage(ctx, dialogID)
	if err != nil {
		return DialogDTO{}, err
	}
	if last != nil {
		m := messageToDTO(*last, accountID)
		out.LastMessage = &m
	}
	peers, err := s.peers(ctx, []int64{peer})
	if err != nil {
		return DialogDTO{}, err
	}
	out.Peer = peers[peer]
	return out, nil
}

// UnreadTotal — непрочитанные сообщения во всех диалогах аккаунта.
func (s *Service) UnreadTotal(ctx context.Context, accountID int64) (int64, error) {
	return s.repo.UnreadTotal(ctx, accountID)
}

// Messages — сообщения диалога по курсору; только участникам.
func (s *Service) Messages(ctx context.Context, accountID, dialogID int64, q MessagesQuery) (MessagesListResponse, error) {
	if _, err := s.participant(ctx, s.repo.DB(), accountID, dialogID); err != nil {
		return MessagesListResponse{}, err
	}
	limit := q.Limit
	if limit <= 0 {
		limit = defaultLimit
	}
	limit = min(limit, maxLimit)
	rows, err := s.repo.Messages(ctx, dialogID, q.Before, q.After, limit+1)
	if err != nil {
		return MessagesListResponse{}, err
	}
	asc := q.After > 0
	out := MessagesListResponse{Items: make([]MessageDTO, 0, len(rows)), HasMore: len(rows) > limit}
	if out.HasMore {
		rows = rows[:limit]
	}
	for i := range rows {
		r := rows[i]
		if !asc {
			r = rows[len(rows)-1-i]
		}
		out.Items = append(out.Items, messageToDTO(r, accountID))
	}
	return out, nil
}

// Send отправляет текст (вложений нет, BR-049). Общий центр проверяется при каждой отправке; частота — не больше
// 30 сообщений в минуту (Q-051), проверка сериализована блокировкой строки аккаунта отправителя; повтор с тем же
// Idempotency-Key возвращает прежнее сообщение. Получатель получает уведомление без текста.
func (s *Service) Send(ctx context.Context, accountID, dialogID int64, text, idemKey string) (MessageDTO, error) {
	text = strings.TrimSpace(text)
	if text == "" || utf8.RuneCountInString(text) > maxTextRunes {
		return MessageDTO{}, apierr.Field("Сообщение — от 1 до 4000 знаков", "text", "От 1 до 4000 знаков")
	}
	var peer int64
	scope := "messaging.send:" + strconv.FormatInt(accountID, 10)
	msg, err := idempotency.Do(ctx, s.repo.DB(), s.idem, scope, idemKey, func(tx *gorm.DB) (MessageDTO, error) {
		var err error
		if peer, err = s.participant(ctx, tx, accountID, dialogID); err != nil {
			return MessageDTO{}, err
		}
		if ok, err := s.canChat(ctx, tx, accountID, peer); err != nil {
			return MessageDTO{}, err
		} else if !ok {
			return MessageDTO{}, apierr.New(apierr.CodeForbidden, "Нет общего центра с собеседником: отправка недоступна")
		}
		if err := s.repo.LockSender(ctx, tx, accountID); err != nil {
			return MessageDTO{}, err
		}
		recent, err := s.repo.SentLastMinute(ctx, tx, accountID)
		if err != nil {
			return MessageDTO{}, err
		}
		if recent >= ratePerMinute {
			return MessageDTO{}, apierr.New(apierr.CodeLocked, "Слишком много сообщений. Подождите минуту")
		}
		m, err := s.repo.InsertMessage(ctx, tx, dialogID, accountID, text)
		if err != nil {
			return MessageDTO{}, err
		}
		if err := s.repo.MarkRead(ctx, tx, accountID, dialogID, m.ID); err != nil {
			return MessageDTO{}, err
		}
		return messageToDTO(m, accountID), nil
	})
	if err != nil {
		return MessageDTO{}, err
	}
	if peer != 0 {
		s.alert(ctx, accountID, peer, msg.ID)
	}
	return msg, nil
}

// alert — уведомление получателю: только имя отправителя, без текста; ошибка доставки не отменяет отправку.
func (s *Service) alert(ctx context.Context, from, to, messageID int64) {
	if s.notify == nil {
		return
	}
	peers, err := s.peers(ctx, []int64{from})
	if err != nil {
		slog.ErrorContext(ctx, "messaging: sender name", "message_id", messageID, "err", err)
		return
	}
	if _, err := s.notify.Notify(ctx, notify.Request{EventKey: "chat_message:" + strconv.FormatInt(messageID, 10), AccountID: to,
		Channel: "log", Template: "chat.message", Data: map[string]string{"from": peers[from].Name}}); err != nil {
		slog.ErrorContext(ctx, "messaging: notify", "message_id", messageID, "err", err)
	}
}

// MarkRead отмечает все сообщения диалога прочитанными; счётчик обнуляется.
func (s *Service) MarkRead(ctx context.Context, accountID, dialogID int64) error {
	if _, err := s.participant(ctx, s.repo.DB(), accountID, dialogID); err != nil {
		return err
	}
	last, err := s.repo.LastMessageID(ctx, dialogID)
	if err != nil {
		return err
	}
	return s.repo.MarkRead(ctx, s.repo.DB(), accountID, dialogID, last)
}
