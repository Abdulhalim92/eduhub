-- 0054_center_downgraded_at — момент автоматического перехода центра на «Старт» при неоплате (BR-034, BR-044).
ALTER TABLE centers ADD COLUMN downgraded_at TIMESTAMPTZ NULL;
