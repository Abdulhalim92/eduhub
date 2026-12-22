-- 0057_staff_account_idx — индекс по аккаунту сотрудника; CONCURRENTLY, единственная команда в файле.
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_staff_account_id ON staff (account_id);
