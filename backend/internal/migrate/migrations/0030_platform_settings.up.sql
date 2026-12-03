-- 0030_platform_settings — настройки платформы (ключ-значение, allow-list ключей в коде).
-- Состав настроек — допущение (Q-037), первый ключ: возраст самостоятельного входа ребёнка (BR-036).
CREATE TABLE platform_settings (
    key        TEXT PRIMARY KEY,
    value      TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
