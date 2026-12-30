package messaging

import (
	"context"
	"fmt"

	"gorm.io/gorm"
)

// Repository — доступ к данным сообщений.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий сообщений.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// Contacts — роли людей с общим центром для аккаунта (без самого аккаунта).
func (r *Repository) Contacts(ctx context.Context, accountID int64) ([]contactRow, error) {
	var rows []contactRow
	if err := r.db.WithContext(ctx).Raw(contactsSQL+`
		SELECT c.account_id, c.center_id, c.role, ce.name AS center_name FROM c JOIN centers ce ON ce.id = c.center_id
		 WHERE c.account_id <> @a ORDER BY c.account_id, c.center_id, c.role`, map[string]any{"a": accountID}).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("messaging: contacts: %w", err)
	}
	return rows, nil
}

// SharesCenter — у аккаунтов a и b есть общий центр (BR-049).
func (r *Repository) SharesCenter(ctx context.Context, tx *gorm.DB, a, b int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Raw(contactsSQL+` SELECT count(*) FROM c WHERE account_id = @b`, map[string]any{"a": a, "b": b}).Scan(&n).Error; err != nil {
		return false, fmt.Errorf("messaging: can chat: %w", err)
	}
	return n > 0, nil
}

// Peers — имя и ключ фото аккаунтов. Имя — из профиля, иначе из карточки сотрудника или ученика.
func (r *Repository) Peers(ctx context.Context, ids []int64) ([]peerRow, error) {
	var rows []peerRow
	if err := r.db.WithContext(ctx).Raw(`
		SELECT a.id,
		       COALESCE(NULLIF(a.display_name, ''), (SELECT name FROM staff WHERE account_id = a.id ORDER BY id LIMIT 1),
		                (SELECT name FROM students WHERE account_id = a.id ORDER BY id LIMIT 1), 'Пользователь') AS name,
		       COALESCE((SELECT f.storage_key FROM account_files f WHERE f.id = a.avatar_file_id AND f.status = 'uploaded'), '') AS avatar_key,
		       EXISTS (SELECT 1 FROM students WHERE account_id = a.id) AS is_student
		  FROM accounts a WHERE a.id IN ?`, ids).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("messaging: peers: %w", err)
	}
	return rows, nil
}

// UpsertDialog находит или создаёт диалог пары (a < b); возвращает id.
func (r *Repository) UpsertDialog(ctx context.Context, a, b int64) (int64, error) {
	var id int64
	if err := r.db.WithContext(ctx).Raw(`INSERT INTO dialogs (account_a, account_b) VALUES (?, ?)
		ON CONFLICT (account_a, account_b) DO UPDATE SET account_a = EXCLUDED.account_a RETURNING id`, a, b).Scan(&id).Error; err != nil {
		return 0, fmt.Errorf("messaging: open: %w", err)
	}
	return id, nil
}

// DialogPeer — собеседник аккаунта в диалоге; found=false — аккаунт не участник.
func (r *Repository) DialogPeer(ctx context.Context, tx *gorm.DB, accountID, dialogID int64) (int64, bool, error) {
	var d struct {
		A int64 `gorm:"column:account_a"`
		B int64 `gorm:"column:account_b"`
	}
	res := tx.WithContext(ctx).Table("dialogs").Select("account_a, account_b").
		Where("id = ? AND (account_a = ? OR account_b = ?)", dialogID, accountID, accountID).Limit(1).Scan(&d)
	if res.Error != nil {
		return 0, false, fmt.Errorf("messaging: dialog: %w", res.Error)
	}
	if res.RowsAffected == 0 {
		return 0, false, nil
	}
	if d.A == accountID {
		return d.B, true, nil
	}
	return d.A, true, nil
}

// DialogIDs — диалоги аккаунта с сообщениями, свежие сверху.
func (r *Repository) DialogIDs(ctx context.Context, accountID int64) ([]int64, error) {
	var ids []int64
	if err := r.db.WithContext(ctx).Raw(`SELECT id FROM dialogs WHERE (account_a = @a OR account_b = @a) AND last_message_at IS NOT NULL
		ORDER BY last_message_at DESC, id DESC`, map[string]any{"a": accountID}).Scan(&ids).Error; err != nil {
		return nil, fmt.Errorf("messaging: dialogs: %w", err)
	}
	return ids, nil
}

// Unread — непрочитанные аккаунтом сообщения диалога.
func (r *Repository) Unread(ctx context.Context, accountID, dialogID int64) (int64, error) {
	var n int64
	if err := r.db.WithContext(ctx).Raw(`SELECT `+unreadExpr+` FROM dialogs d WHERE d.id = @d`,
		map[string]any{"a": accountID, "d": dialogID}).Scan(&n).Error; err != nil {
		return 0, fmt.Errorf("messaging: unread: %w", err)
	}
	return n, nil
}

// LastMessage — последнее сообщение диалога; nil — сообщений нет.
func (r *Repository) LastMessage(ctx context.Context, dialogID int64) (*messageRow, error) {
	var last []messageRow
	if err := r.db.WithContext(ctx).Table("messages").Where("dialog_id = ?", dialogID).Order("id DESC").Limit(1).Scan(&last).Error; err != nil {
		return nil, fmt.Errorf("messaging: last message: %w", err)
	}
	if len(last) == 0 {
		return nil, nil
	}
	return &last[0], nil
}

// UnreadTotal — непрочитанные сообщения во всех диалогах аккаунта.
func (r *Repository) UnreadTotal(ctx context.Context, accountID int64) (int64, error) {
	var n int64
	if err := r.db.WithContext(ctx).Raw(`SELECT COALESCE(sum(`+unreadExpr+`), 0) FROM dialogs d WHERE d.account_a = @a OR d.account_b = @a`,
		map[string]any{"a": accountID}).Scan(&n).Error; err != nil {
		return 0, fmt.Errorf("messaging: unread total: %w", err)
	}
	return n, nil
}

// Messages — до limit сообщений диалога: after > 0 — новее id по возрастанию, before > 0 — старше id по убыванию,
// иначе последние по убыванию.
func (r *Repository) Messages(ctx context.Context, dialogID, before, after int64, limit int) ([]messageRow, error) {
	q := r.db.WithContext(ctx).Table("messages").Where("dialog_id = ?", dialogID)
	switch {
	case after > 0:
		q = q.Where("id > ?", after).Order("id ASC")
	case before > 0:
		q = q.Where("id < ?", before).Order("id DESC")
	default:
		q = q.Order("id DESC")
	}
	var rows []messageRow
	if err := q.Limit(limit).Scan(&rows).Error; err != nil {
		return nil, fmt.Errorf("messaging: messages: %w", err)
	}
	return rows, nil
}

// LockSender блокирует строку аккаунта отправителя: проверка частоты сериализуется.
func (r *Repository) LockSender(ctx context.Context, tx *gorm.DB, accountID int64) error {
	if err := tx.WithContext(ctx).Exec(`SELECT 1 FROM accounts WHERE id = ? FOR UPDATE`, accountID).Error; err != nil {
		return fmt.Errorf("messaging: lock sender: %w", err)
	}
	return nil
}

// SentLastMinute — сообщения отправителя за последнюю минуту.
func (r *Repository) SentLastMinute(ctx context.Context, tx *gorm.DB, accountID int64) (int64, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("messages").Where("sender_account_id = ? AND created_at > now() - interval '1 minute'", accountID).Count(&n).Error; err != nil {
		return 0, fmt.Errorf("messaging: rate: %w", err)
	}
	return n, nil
}

// InsertMessage сохраняет сообщение и обновляет время последнего сообщения диалога.
func (r *Repository) InsertMessage(ctx context.Context, tx *gorm.DB, dialogID, senderID int64, text string) (messageRow, error) {
	var m messageRow
	if err := tx.WithContext(ctx).Raw(`INSERT INTO messages (dialog_id, sender_account_id, text) VALUES (?, ?, ?)
		RETURNING id, dialog_id, sender_account_id, text, created_at`, dialogID, senderID, text).Scan(&m).Error; err != nil {
		return m, fmt.Errorf("messaging: insert: %w", err)
	}
	if err := tx.WithContext(ctx).Exec(`UPDATE dialogs SET last_message_at = ? WHERE id = ?`, m.CreatedAt, dialogID).Error; err != nil {
		return m, fmt.Errorf("messaging: touch dialog: %w", err)
	}
	return m, nil
}

// MarkRead сдвигает отметку прочтения аккаунта до upTo (не назад).
func (r *Repository) MarkRead(ctx context.Context, tx *gorm.DB, accountID, dialogID, upTo int64) error {
	if err := tx.WithContext(ctx).Exec(`INSERT INTO dialog_reads (dialog_id, account_id, last_read_message_id) VALUES (?, ?, ?)
		ON CONFLICT (dialog_id, account_id) DO UPDATE SET last_read_message_id = GREATEST(dialog_reads.last_read_message_id, EXCLUDED.last_read_message_id)`,
		dialogID, accountID, upTo).Error; err != nil {
		return fmt.Errorf("messaging: mark read: %w", err)
	}
	return nil
}

// LastMessageID — id последнего сообщения диалога (0 — сообщений нет).
func (r *Repository) LastMessageID(ctx context.Context, dialogID int64) (int64, error) {
	var last int64
	if err := r.db.WithContext(ctx).Table("messages").Select("COALESCE(max(id), 0)").Where("dialog_id = ?", dialogID).Scan(&last).Error; err != nil {
		return 0, fmt.Errorf("messaging: last id: %w", err)
	}
	return last, nil
}
