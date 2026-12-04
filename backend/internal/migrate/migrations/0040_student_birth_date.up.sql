-- 0040_student_birth_date — дата рождения ученика (Q-037, BR-036): нужна для возрастного гейта
-- самостоятельного входа ребёнка (child_self_login_age). Nullable без DEFAULT — безопасно для
-- существующих строк (NULL = дата рождения не указана, гейт к ним не применяется).
ALTER TABLE students ADD COLUMN birth_date DATE;
