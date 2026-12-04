-- Откат 0018_acquiring.
DROP TABLE IF EXISTS acquiring_unmatched;
DROP TABLE IF EXISTS acquiring_connections;
-- Возвращаем набор способов из 0017. NOT VALID — не проверяем уже существующие acq-строки.
ALTER TABLE payments DROP CONSTRAINT IF EXISTS payments_method_check;
ALTER TABLE payments ADD CONSTRAINT payments_method_check CHECK (method IN ('cash', 'pos', 'card', 'p2p')) NOT VALID;
