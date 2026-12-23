-- Откат 0060: прежние колонки *_diram возвращаются (BIGINT, NULL допустим, как после 0059) и заполняются
-- из *_somoni (сомони × 100, без потерь: NUMERIC(14,2)) и получают прежние DEFAULT. NOT NULL и CHECK им возвращает откат 0059.

ALTER TABLE ledger DISABLE TRIGGER trg_ledger_no_update;

DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN SELECT * FROM (VALUES
        ('plans', 'price'), ('centers', 'balance'), ('centers', 'overdraft_limit'), ('invoices', 'amount'),
        ('ledger', 'amount'), ('ledger', 'balance_after'), ('courses', 'price'), ('sms_packages', 'price'),
        ('sms_sales', 'price'), ('payments', 'amount'), ('payments', 'discount'), ('payments', 'final'),
        ('payments', 'overpay'), ('salary_schemes', 'rate'), ('salary_schemes', 'lesson_price'),
        ('salary_accruals', 'amount'), ('recurring_expenses', 'amount'), ('expenses', 'amount'),
        ('acquiring_unmatched', 'amount'), ('groups', 'price'), ('charges', 'base'), ('charges', 'total'),
        ('charges', 'paid'), ('charges', 'discount'), ('discount_rules', 'amount'), ('students', 'overpay'),
        ('topup_requests', 'amount'), ('salary_entries', 'amount'), ('salary_payouts', 'amount')
    ) AS v(t, c)
    LOOP
        EXECUTE format('ALTER TABLE %I ADD COLUMN %I BIGINT', r.t, r.c || '_diram');
        EXECUTE format('UPDATE %I SET %I = round(%I * 100)::bigint', r.t, r.c || '_diram', r.c || '_somoni');
    END LOOP;
END $$;

-- DEFAULT 0, как у колонок до удаления.
ALTER TABLE centers ALTER COLUMN balance_diram SET DEFAULT 0, ALTER COLUMN overdraft_limit_diram SET DEFAULT 0;
ALTER TABLE charges ALTER COLUMN discount_diram SET DEFAULT 0, ALTER COLUMN paid_diram SET DEFAULT 0;
ALTER TABLE courses ALTER COLUMN price_diram SET DEFAULT 0;
ALTER TABLE discount_rules ALTER COLUMN amount_diram SET DEFAULT 0;
ALTER TABLE groups ALTER COLUMN price_diram SET DEFAULT 0;
ALTER TABLE payments ALTER COLUMN discount_diram SET DEFAULT 0, ALTER COLUMN overpay_diram SET DEFAULT 0;
ALTER TABLE plans ALTER COLUMN price_diram SET DEFAULT 0;
ALTER TABLE salary_schemes ALTER COLUMN lesson_price_diram SET DEFAULT 0, ALTER COLUMN rate_diram SET DEFAULT 0;
ALTER TABLE students ALTER COLUMN overpay_diram SET DEFAULT 0;

ALTER TABLE ledger ENABLE TRIGGER trg_ledger_no_update;
