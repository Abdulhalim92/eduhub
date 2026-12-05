-- 0034_center_integrations — пер-центровые тумблеры интеграций (PLT-CTR-040). Платформа (SuperAdmin)
-- включает/выключает интеграцию для каждого центра. Креды самих шлюзов — в конфиге окружения
-- (security.md), здесь только признак включения. Отсутствие строки = выключено.
CREATE TABLE center_integrations (
    center_id  BIGINT NOT NULL REFERENCES centers(id),
    kind       TEXT NOT NULL CHECK (kind IN ('sms', 'telegram', 'push', 'acquiring')),
    enabled    BOOLEAN NOT NULL DEFAULT false,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (center_id, kind)
);
