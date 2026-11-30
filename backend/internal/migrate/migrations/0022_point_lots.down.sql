-- Откат 0022_point_lots.
ALTER TABLE payments DROP CONSTRAINT IF EXISTS payments_method_check;
ALTER TABLE payments ADD CONSTRAINT payments_method_check CHECK (method IN ('cash', 'pos', 'card', 'p2p', 'acq')) NOT VALID;
ALTER TABLE cash_settings DROP COLUMN IF EXISTS coin_ttl_days;
DROP TABLE IF EXISTS point_lots;
