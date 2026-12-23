-- 0060_drop_money_diram_columns — удаление прежних денежных колонок *_diram (BIGINT, дирамы).
-- Шаг 3 из 3 переименования по migrations.md: 0059 добавила *_somoni NUMERIC(14,2) и перенесла значения,
-- код переключён на *_somoni и *_diram не читает и не пишет. DROP COLUMN меняет только метаданные
-- (без перезаписи таблиц); триггер ledger запрещает UPDATE/DELETE строк, а не ALTER TABLE.

ALTER TABLE plans DROP COLUMN price_diram;
ALTER TABLE centers DROP COLUMN balance_diram, DROP COLUMN overdraft_limit_diram;
ALTER TABLE invoices DROP COLUMN amount_diram;
ALTER TABLE ledger DROP COLUMN amount_diram, DROP COLUMN balance_after_diram;
ALTER TABLE courses DROP COLUMN price_diram;
ALTER TABLE sms_packages DROP COLUMN price_diram;
ALTER TABLE sms_sales DROP COLUMN price_diram;
ALTER TABLE payments DROP COLUMN amount_diram, DROP COLUMN discount_diram, DROP COLUMN final_diram, DROP COLUMN overpay_diram;
ALTER TABLE salary_schemes DROP COLUMN rate_diram, DROP COLUMN lesson_price_diram;
ALTER TABLE salary_accruals DROP COLUMN amount_diram;
ALTER TABLE recurring_expenses DROP COLUMN amount_diram;
ALTER TABLE expenses DROP COLUMN amount_diram;
ALTER TABLE acquiring_unmatched DROP COLUMN amount_diram;
ALTER TABLE groups DROP COLUMN price_diram;
ALTER TABLE charges DROP COLUMN base_diram, DROP COLUMN total_diram, DROP COLUMN paid_diram, DROP COLUMN discount_diram;
ALTER TABLE discount_rules DROP COLUMN amount_diram;
ALTER TABLE students DROP COLUMN overpay_diram;
ALTER TABLE topup_requests DROP COLUMN amount_diram;
ALTER TABLE salary_entries DROP COLUMN amount_diram;
ALTER TABLE salary_payouts DROP COLUMN amount_diram;
