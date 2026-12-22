-- 0058_lesson_started_at — время нажатия «Начать урок» (LRN-TCH-010); фактическая длительность = conducted_at - started_at.
ALTER TABLE lessons ADD COLUMN started_at TIMESTAMPTZ NULL;
