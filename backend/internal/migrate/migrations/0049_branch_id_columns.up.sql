-- 0049_branch_id_columns — ссылка на филиал в группах, сменах и заявках на публикацию.
-- Nullable-колонки без DEFAULT — только метаданные, без перезаписи таблиц; заполняет 0050.
ALTER TABLE groups ADD COLUMN branch_id BIGINT REFERENCES branches(id);
ALTER TABLE teacher_shifts ADD COLUMN branch_id BIGINT REFERENCES branches(id);
ALTER TABLE branch_submissions ADD COLUMN branch_id BIGINT REFERENCES branches(id);
