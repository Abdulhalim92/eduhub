UPDATE branch_submissions SET branch_id = NULL WHERE branch_id IS NOT NULL;
UPDATE teacher_shifts SET branch_id = NULL WHERE branch_id IS NOT NULL;
UPDATE groups SET branch_id = NULL WHERE branch_id IS NOT NULL;
DELETE FROM branches;
