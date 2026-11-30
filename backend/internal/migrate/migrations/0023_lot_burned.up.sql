-- 0023_lot_burned — сколько баллов лота сгорело по сроку (CTR-COI-010): отличает «сгорело» от
-- «потрачено» в аналитике. При сгорании remaining → 0, а burned += сгоревший остаток.
ALTER TABLE point_lots ADD COLUMN burned INTEGER NOT NULL DEFAULT 0;
