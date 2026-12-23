-- 0059_money_somoni_columns — деньги в сомони с точностью до дирама (BR-027): новые колонки *_somoni NUMERIC(14,2).
-- Шаг expand/migrate: значения переносятся точно (дирамы / 100). Старые *_diram остаются для отката
-- (NOT NULL и CHECK сняты, чтобы код, который их не пишет, мог вставлять строки); удаление — отдельным релизом.
-- ledger защищён триггером от UPDATE: на время переноса он отключается (как в 0028_audit_chain).

ALTER TABLE ledger DISABLE TRIGGER trg_ledger_no_update;

DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN SELECT * FROM (VALUES
        ('plans', 'price', true, '>= 0'),
        ('centers', 'balance', true, ''),
        ('centers', 'overdraft_limit', true, '>= 0'),
        ('invoices', 'amount', false, '>= 0'),
        ('ledger', 'amount', false, ''),
        ('ledger', 'balance_after', false, ''),
        ('courses', 'price', true, '>= 0'),
        ('sms_packages', 'price', false, '>= 0'),
        ('sms_sales', 'price', false, ''),
        ('payments', 'amount', false, '>= 0'),
        ('payments', 'discount', true, ''),
        ('payments', 'final', false, '>= 0'),
        ('payments', 'overpay', true, ''),
        ('salary_schemes', 'rate', true, ''),
        ('salary_schemes', 'lesson_price', true, ''),
        ('salary_accruals', 'amount', false, ''),
        ('recurring_expenses', 'amount', false, '> 0'),
        ('expenses', 'amount', false, '> 0'),
        ('acquiring_unmatched', 'amount', false, ''),
        ('groups', 'price', true, ''),
        ('charges', 'base', false, ''),
        ('charges', 'total', false, ''),
        ('charges', 'paid', true, ''),
        ('charges', 'discount', true, ''),
        ('discount_rules', 'amount', true, ''),
        ('students', 'overpay', true, ''),
        ('topup_requests', 'amount', false, '> 0'),
        ('salary_entries', 'amount', false, '> 0'),
        ('salary_payouts', 'amount', false, '')
    ) AS v(t, c, has_default, chk)
    LOOP
        EXECUTE format('ALTER TABLE %I ADD COLUMN %I NUMERIC(14,2)', r.t, r.c || '_somoni');
        EXECUTE format('UPDATE %I SET %I = %I::numeric / 100', r.t, r.c || '_somoni', r.c || '_diram');
        EXECUTE format('ALTER TABLE %I ALTER COLUMN %I SET NOT NULL', r.t, r.c || '_somoni');
        IF r.has_default THEN
            EXECUTE format('ALTER TABLE %I ALTER COLUMN %I SET DEFAULT 0', r.t, r.c || '_somoni');
        END IF;
        IF r.chk <> '' THEN
            EXECUTE format('ALTER TABLE %I ADD CONSTRAINT %I CHECK (%I %s)',
                r.t, r.t || '_' || r.c || '_somoni_check', r.c || '_somoni', r.chk);
            EXECUTE format('ALTER TABLE %I DROP CONSTRAINT IF EXISTS %I', r.t, r.t || '_' || r.c || '_diram_check');
        END IF;
        EXECUTE format('ALTER TABLE %I ALTER COLUMN %I DROP NOT NULL', r.t, r.c || '_diram');
    END LOOP;
END $$;

ALTER TABLE ledger ENABLE TRIGGER trg_ledger_no_update;

-- Порог «крупного» сторно: целые сомони → NUMERIC(14,2) (таблица маленькая, перезапись безопасна).
ALTER TABLE cash_settings ALTER COLUMN large_reversal_somoni TYPE NUMERIC(14,2);
