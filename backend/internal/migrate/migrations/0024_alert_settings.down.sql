-- Откат 0024_alert_settings.
ALTER TABLE cash_settings DROP COLUMN IF EXISTS large_reversal_somoni;
