-- 0029_center_offer — адресное предложение смены тарифа центру (PLT-DSH, near-limit).
-- Один активный оффер на центр: ссылка на предлагаемый тариф. NULL — оффера нет.
ALTER TABLE centers ADD COLUMN offer_plan_id TEXT REFERENCES plans(id);
