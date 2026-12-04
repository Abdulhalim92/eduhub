-- Откат 0023_lot_burned.
ALTER TABLE point_lots DROP COLUMN IF EXISTS burned;
