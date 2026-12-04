-- Откат 0017_p2p.
DROP INDEX IF EXISTS uq_payment_tx;
ALTER TABLE payments
    DROP COLUMN IF EXISTS tx_no,
    DROP COLUMN IF EXISTS card_last4,
    DROP COLUMN IF EXISTS paid_at;
-- Возвращаем строгий набор способов. NOT VALID — не проверяем уже существующие p2p-строки
-- (откат убирает p2p-реквизиты; новые p2p-платежи при этом запрещены).
ALTER TABLE payments DROP CONSTRAINT IF EXISTS payments_method_check;
ALTER TABLE payments ADD CONSTRAINT payments_method_check CHECK (method IN ('cash', 'pos', 'card')) NOT VALID;
