-- 0037_center_scheduled_plan — запланированное понижение тарифа (Q-003, PLT-TRF-020): целевой
-- (более дешёвый) тариф, на который центр переключится по истечении оплаченного периода. NULL —
-- понижение не запланировано. Nullable без DEFAULT безопасно: существующие строки получают NULL.
ALTER TABLE centers ADD COLUMN scheduled_plan_id TEXT REFERENCES plans(id);
