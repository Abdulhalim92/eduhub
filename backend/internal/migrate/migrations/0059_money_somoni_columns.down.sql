-- Откат 0059: значения возвращаются в *_diram (сомони × 100), NOT NULL и CHECK восстанавливаются, новые колонки удаляются.
-- Дробные дирамы невозможны (NUMERIC(14,2)), потерь нет; порог cash_settings округляется до целых сомони.

ALTER TABLE cash_settings ALTER COLUMN large_reversal_somoni TYPE INTEGER USING round(large_reversal_somoni)::integer;

ALTER TABLE ledger DISABLE TRIGGER trg_ledger_no_update;

DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN SELECT * FROM (VALUES
        ('plans', 'price', '>= 0'),
        ('centers', 'balance', ''),
        ('centers', 'overdraft_limit', '>= 0'),
        ('invoices', 'amount', '>= 0'),
        ('ledger', 'amount', ''),
        ('ledger', 'balance_after', ''),
        ('courses', 'price', '>= 0'),
        ('sms_packages', 'price', '>= 0'),
        ('sms_sales', 'price', ''),
        ('payments', 'amount', '>= 0'),
        ('payments', 'discount', ''),
        ('payments', 'final', '>= 0'),
        ('payments', 'overpay', ''),
        ('salary_schemes', 'rate', ''),
        ('salary_schemes', 'lesson_price', ''),
        ('salary_accruals', 'amount', ''),
        ('recurring_expenses', 'amount', '> 0'),
        ('expenses', 'amount', '> 0'),
        ('acquiring_unmatched', 'amount', ''),
        ('groups', 'price', ''),
        ('charges', 'base', ''),
        ('charges', 'total', ''),
        ('charges', 'paid', ''),
        ('charges', 'discount', ''),
        ('discount_rules', 'amount', ''),
        ('students', 'overpay', ''),
        ('topup_requests', 'amount', '> 0'),
        ('salary_entries', 'amount', '> 0'),
        ('salary_payouts', 'amount', '')
    ) AS v(t, c, chk)
    LOOP
        EXECUTE format('UPDATE %I SET %I = round(%I * 100)::bigint', r.t, r.c || '_diram', r.c || '_somoni');
        EXECUTE format('ALTER TABLE %I ALTER COLUMN %I SET NOT NULL', r.t, r.c || '_diram');
        IF r.chk <> '' THEN
            EXECUTE format('ALTER TABLE %I ADD CONSTRAINT %I CHECK (%I %s)',
                r.t, r.t || '_' || r.c || '_diram_check', r.c || '_diram', r.chk);
        END IF;
        EXECUTE format('ALTER TABLE %I DROP COLUMN %I', r.t, r.c || '_somoni');
    END LOOP;
END $$;

ALTER TABLE ledger ENABLE TRIGGER trg_ledger_no_update;
