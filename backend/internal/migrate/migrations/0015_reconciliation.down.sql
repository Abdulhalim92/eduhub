-- Откат 0015_reconciliation. Метаданные сверки, проводки не затрагиваются.
ALTER TABLE payments
    DROP COLUMN IF EXISTS recorded_by,
    DROP COLUMN IF EXISTS reconciled_at,
    DROP COLUMN IF EXISTS reconciled_by,
    DROP COLUMN IF EXISTS self_reconciled;
