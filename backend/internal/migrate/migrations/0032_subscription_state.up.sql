-- 0032_subscription_state — состояние подписки центра (BR-034): active | grace | read_only | suspended.
-- Пересчитывается планировщиком (cmd/worker) от centers.expires_at. ADR 0024: поле независимо от
-- centers.status (решение платформы); платформенный «blocked» сильнее любого состояния подписки.
-- NOT NULL с DEFAULT безопасен: существующие строки получают 'active' без переписывания таблицы.
ALTER TABLE centers ADD COLUMN subscription_state TEXT NOT NULL DEFAULT 'active';
