-- 0047_revoked_tokens — отозванные refresh-токены (POST /auth/logout). Хранится только jti, не токен.
-- Записи чистит воркер по expires_at. Таблица новая — обычный CREATE INDEX без блокировок.
CREATE TABLE revoked_tokens (
    jti        TEXT PRIMARY KEY,
    revoked_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_revoked_tokens_expires_at ON revoked_tokens (expires_at);
