-- Откат RLS на students. Роль liniya_app и гранты оставляем (безвредны, роль без логина;
-- повторный UP идемпотентно пересоздаёт политику). Удаление глобальной роли из миграции небезопасно.
DROP POLICY IF EXISTS students_tenant_isolation ON students;
ALTER TABLE students NO FORCE ROW LEVEL SECURITY;
ALTER TABLE students DISABLE ROW LEVEL SECURITY;
