-- 0001_foundation — Основа схемы: расширение pgcrypto, роль приложения для RLS и сквозные последовательности номеров
-- документов.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Роль приложения без BYPASSRLS (ADR 0005): на путях центра приложение выполняет SET LOCAL ROLE liniya_app и
-- set_config('app.tenant_id', …), политики RLS фильтруют строки по центру. В проде логин приложения не суперпользователь
-- и состоит в liniya_app. Права на новые таблицы и последовательности выдаются по умолчанию.
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'liniya_app') THEN
        CREATE ROLE liniya_app NOLOGIN;
    END IF;
END $$;
GRANT USAGE ON SCHEMA public TO liniya_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO liniya_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO liniya_app;
GRANT liniya_app TO CURRENT_USER;

-- Номера счетов платформы INV-N.
CREATE SEQUENCE invoice_number_seq START WITH 1045;
-- Сквозные номера чеков кассы центров.
CREATE SEQUENCE receipt_no_seq START WITH 1000;
-- Номера продаж SMS-пакетов.
CREATE SEQUENCE sms_sale_seq START WITH 2050;
