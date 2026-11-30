-- 0017_p2p — приём оплаты переводом на кошелёк/карту сотрудника (CTR-FIN-060, BR-033).
-- Кассир вносит платёж с номером транзакции, последними 4 цифрами карты/кошелька и датой перевода.
-- Храним только маску (last4), не полный номер карты (security.md). Номер транзакции уникален в
-- пределах центра (BR-033) — частичный уникальный индекс как страховка от гонок.

-- Расширяем допустимые способы оплаты (в 0009 было cash/pos/card).
ALTER TABLE payments DROP CONSTRAINT IF EXISTS payments_method_check;
ALTER TABLE payments ADD CONSTRAINT payments_method_check CHECK (method IN ('cash', 'pos', 'card', 'p2p'));

ALTER TABLE payments
    ADD COLUMN tx_no      TEXT NOT NULL DEFAULT '',
    ADD COLUMN card_last4 TEXT NOT NULL DEFAULT '',
    ADD COLUMN paid_at    TIMESTAMPTZ;

CREATE UNIQUE INDEX uq_payment_tx ON payments (center_id, tx_no) WHERE tx_no <> '';
