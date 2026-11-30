-- 0024_alert_settings — порог крупного сторно (CTR-SET-010): сторно на сумму ≥ порога поднимает
-- сигнал security.alert (SYS-AUD-040). 0 — сигнал выключен. В сомони.
ALTER TABLE cash_settings ADD COLUMN large_reversal_somoni INTEGER NOT NULL DEFAULT 1000;
