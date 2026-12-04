-- Откат 0021_payment_allocation.
ALTER TABLE payments
    DROP COLUMN IF EXISTS charge_id,
    DROP COLUMN IF EXISTS overpay_diram;
ALTER TABLE students DROP COLUMN IF EXISTS overpay_diram;
