-- 0053_staff_suspension — статус «Приостановлен» у сотрудника при выходе за лимит тарифа (BR-044, BR-023).
-- Новое значение старые строки не нарушает: CHECK добавляется NOT VALID и затем проверяется отдельно.
ALTER TABLE staff DROP CONSTRAINT staff_status_check;
ALTER TABLE staff ADD CONSTRAINT staff_status_check CHECK (status IN ('active', 'dismissed', 'suspended')) NOT VALID;
ALTER TABLE staff VALIDATE CONSTRAINT staff_status_check;

ALTER TABLE staff ADD COLUMN suspended_reason TEXT;
ALTER TABLE staff ADD COLUMN suspended_at TIMESTAMPTZ;
ALTER TABLE staff ADD CONSTRAINT staff_suspended_reason_check CHECK (suspended_reason IN ('plan_downgrade', 'plan_change'));
