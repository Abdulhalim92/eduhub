-- 0028_audit_chain — тампер-эвидентная хеш-цепочка журнала аудита (ADR 0007, SYS-AUD, NFR-SEC-020).
-- Каждая строка связывается с предыдущей: hash = sha256(prev_hash || канонический payload).
-- Добавление сериализуется транзакционным advisory-lock, поэтому цепочка не ветвится при гонках.
-- Хеширование живёт только в БД (единая канонизация для записи и проверки).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

ALTER TABLE audit_log ADD COLUMN prev_hash TEXT NOT NULL DEFAULT '';
ALTER TABLE audit_log ADD COLUMN hash TEXT NOT NULL DEFAULT '';

-- Канонический payload строки (неизменяемое содержимое) для хеширования.
CREATE OR REPLACE FUNCTION audit_payload(
    p_id BIGINT, p_at TIMESTAMPTZ, p_actor_name TEXT, p_actor_role TEXT,
    p_ip TEXT, p_device TEXT, p_action TEXT, p_entity_type TEXT,
    p_entity_id TEXT, p_entity_name TEXT, p_before JSONB, p_after JSONB, p_reason TEXT
) RETURNS TEXT AS $$
    SELECT concat_ws('|',
        p_id::text,
        to_char(p_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US'),
        coalesce(p_actor_name, ''), coalesce(p_actor_role, ''),
        coalesce(p_ip, ''), coalesce(p_device, ''),
        coalesce(p_action, ''), coalesce(p_entity_type, ''),
        coalesce(p_entity_id, ''), coalesce(p_entity_name, ''),
        coalesce(p_before::text, ''), coalesce(p_after::text, ''),
        coalesce(p_reason, '')
    );
$$ LANGUAGE sql IMMUTABLE;

-- BEFORE INSERT: связать новую строку с последней. Advisory-lock сериализует добавления
-- (одна глобальная цепочка; при появлении scope/центра ключ можно шардировать).
CREATE OR REPLACE FUNCTION audit_log_chain() RETURNS trigger AS $$
DECLARE
    prev TEXT;
BEGIN
    PERFORM pg_advisory_xact_lock(4096123);
    SELECT hash INTO prev FROM audit_log ORDER BY id DESC LIMIT 1;
    IF prev IS NULL THEN
        prev := '';
    END IF;
    NEW.prev_hash := prev;
    NEW.hash := encode(digest(prev || audit_payload(
        NEW.id, NEW.at, NEW.actor_name, NEW.actor_role, NEW.ip, NEW.device,
        NEW.action, NEW.entity_type, NEW.entity_id, NEW.entity_name, NEW.before, NEW.after, NEW.reason
    ), 'sha256'), 'hex');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_log_chain
    BEFORE INSERT ON audit_log
    FOR EACH ROW EXECUTE FUNCTION audit_log_chain();

-- Связать уже имеющиеся строки (на пустой таблице — no-op). Триггер неизменяемости временно снят.
ALTER TABLE audit_log DISABLE TRIGGER trg_audit_log_no_update;
DO $$
DECLARE
    r   RECORD;
    prv TEXT := '';
BEGIN
    FOR r IN SELECT * FROM audit_log ORDER BY id LOOP
        UPDATE audit_log SET
            prev_hash = prv,
            hash = encode(digest(prv || audit_payload(
                r.id, r.at, r.actor_name, r.actor_role, r.ip, r.device,
                r.action, r.entity_type, r.entity_id, r.entity_name, r.before, r.after, r.reason
            ), 'sha256'), 'hex')
        WHERE id = r.id;
        SELECT hash INTO prv FROM audit_log WHERE id = r.id;
    END LOOP;
END $$;
ALTER TABLE audit_log ENABLE TRIGGER trg_audit_log_no_update;

-- Проверка целостности цепочки: пересчёт по порядку id. broken_id = первая расходящаяся строка.
CREATE OR REPLACE FUNCTION audit_verify() RETURNS TABLE(ok BOOLEAN, checked BIGINT, broken_id BIGINT) AS $$
DECLARE
    r        RECORD;
    prv      TEXT := '';
    expected TEXT;
    cnt      BIGINT := 0;
BEGIN
    FOR r IN SELECT * FROM audit_log ORDER BY id LOOP
        cnt := cnt + 1;
        expected := encode(digest(prv || audit_payload(
            r.id, r.at, r.actor_name, r.actor_role, r.ip, r.device,
            r.action, r.entity_type, r.entity_id, r.entity_name, r.before, r.after, r.reason
        ), 'sha256'), 'hex');
        IF r.prev_hash <> prv OR r.hash <> expected THEN
            RETURN QUERY SELECT false, cnt, r.id;
            RETURN;
        END IF;
        prv := r.hash;
    END LOOP;
    RETURN QUERY SELECT true, cnt, NULL::BIGINT;
END;
$$ LANGUAGE plpgsql;
