-- 0044_connect_requests_review — рассмотрение заявок на подключение у SuperAdmin (PLT-CTR-070, админская
-- сторона). Обработанную заявку связываем с созданным центром (center_id), для отклонённой храним причину.
-- Колонки nullable/с DEFAULT — безопасно для zero-downtime.
ALTER TABLE connect_requests ADD COLUMN center_id BIGINT;
ALTER TABLE connect_requests ADD COLUMN decline_reason TEXT NOT NULL DEFAULT '';
ALTER TABLE connect_requests ADD COLUMN processed_at TIMESTAMPTZ;
