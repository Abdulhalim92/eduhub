-- 0015_reconciliation — сверка платежей центра (CTR-FIN-070, BR-040). Сверка — отдельное измерение
-- поверх статуса платежа, статусы (paid/refunded) не трогаем. recorded_by фиксирует автора платежа
-- (uid), по нему определяется самосверка; reconciled_by/at — кто и когда сверил; self_reconciled —
-- пометка самосверки. Авторы хранятся как uid без FK (как актор в audit_log).

ALTER TABLE payments
    ADD COLUMN recorded_by     BIGINT,
    ADD COLUMN reconciled_at   TIMESTAMPTZ,
    ADD COLUMN reconciled_by   BIGINT,
    ADD COLUMN self_reconciled BOOLEAN NOT NULL DEFAULT FALSE;
