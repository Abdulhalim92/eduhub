-- 0021_payment_allocation — привязка платежа к начислению месяца (CTR-FIN-020, BR-029). Платёж гасит
-- начисление (charges.paid_diram); переплата оседает лишним остатком ученика (students.overpay_diram)
-- и не распределяется на другие месяцы. charge_id/overpay_diram на платеже нужны для корректного сторно.

ALTER TABLE students ADD COLUMN overpay_diram BIGINT NOT NULL DEFAULT 0;

ALTER TABLE payments
    ADD COLUMN charge_id     BIGINT REFERENCES charges(id),
    ADD COLUMN overpay_diram BIGINT NOT NULL DEFAULT 0;
