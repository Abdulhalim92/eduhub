-- Откат хеш-цепочки журнала аудита.
DROP TRIGGER IF EXISTS trg_audit_log_chain ON audit_log;
DROP FUNCTION IF EXISTS audit_log_chain();
DROP FUNCTION IF EXISTS audit_verify();
DROP FUNCTION IF EXISTS audit_payload(BIGINT, TIMESTAMPTZ, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, JSONB, TEXT);
ALTER TABLE audit_log DROP COLUMN IF EXISTS hash;
ALTER TABLE audit_log DROP COLUMN IF EXISTS prev_hash;
-- Расширение pgcrypto не удаляем: оно безвредно и может использоваться иным кодом.
