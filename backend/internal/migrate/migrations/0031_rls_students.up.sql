-- 0031_rls_students — инфраструктура RLS (ADR 0005), слайс 1: роль приложения без BYPASSRLS,
-- гранты и политика изоляции на представительной tenant-таблице students.
--
-- Как работает: приложение на tenant-путях открывает транзакцию, делает SET LOCAL ROLE liniya_app
-- и set_config('app.tenant_id', <центр>, true) (см. database.WithTenantTx). Под ролью без BYPASSRLS
-- политика фильтрует строки по center_id. Owner/суперпользователь RLS обходит (даже при FORCE) —
-- существующие пути не затрагиваются, политики раскатываются таблица-за-таблицей.
--
-- Прод: логин-роль приложения должна быть НЕ суперпользователем и состоять в liniya_app
-- (GRANT liniya_app TO <app_login>), чтобы SET ROLE сработал. В dev/test подключение под
-- суперпользователем и так может SET ROLE в любую роль.

DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'liniya_app') THEN
        CREATE ROLE liniya_app NOLOGIN;
    END IF;
END $$;

GRANT USAGE ON SCHEMA public TO liniya_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO liniya_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO liniya_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO liniya_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO liniya_app;
-- чтобы владелец-мигратор мог SET ROLE liniya_app и вне суперпользователя
GRANT liniya_app TO CURRENT_USER;

ALTER TABLE students ENABLE ROW LEVEL SECURITY;
ALTER TABLE students FORCE ROW LEVEL SECURITY;
CREATE POLICY students_tenant_isolation ON students
    USING (center_id = NULLIF(current_setting('app.tenant_id', true), '')::bigint)
    WITH CHECK (center_id = NULLIF(current_setting('app.tenant_id', true), '')::bigint);
