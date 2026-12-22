ALTER TABLE branch_submissions DROP COLUMN IF EXISTS branch_id;
ALTER TABLE teacher_shifts DROP COLUMN IF EXISTS branch_id;
ALTER TABLE groups DROP COLUMN IF EXISTS branch_id;
