-- 0051_groups_branch_id_idx — индекс по филиалу группы; CONCURRENTLY, единственная команда в файле.
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_groups_branch_id ON groups (branch_id);
