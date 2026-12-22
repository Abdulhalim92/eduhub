-- 0052_teacher_shifts_branch_id_idx — индекс по филиалу смены; CONCURRENTLY, единственная команда в файле.
CREATE INDEX CONCURRENTLY IF NOT EXISTS idx_teacher_shifts_branch_id ON teacher_shifts (branch_id);
