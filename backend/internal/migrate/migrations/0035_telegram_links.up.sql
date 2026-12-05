-- 0035_telegram_links — привязка аккаунта к чату Telegram (INT-NTF-010). Нужна для реальной доставки
-- уведомлений Telegram: пользователь делится контактом с ботом, по телефону находим аккаунт и
-- сохраняем chat_id. Один аккаунт — один чат; один чат — один аккаунт.
CREATE TABLE telegram_links (
    account_id BIGINT NOT NULL PRIMARY KEY REFERENCES accounts(id),
    chat_id    BIGINT NOT NULL,
    linked_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX uq_telegram_chat ON telegram_links (chat_id);
