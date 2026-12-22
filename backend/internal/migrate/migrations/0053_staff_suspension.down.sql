UPDATE staff SET status = 'active', updated_at = now() WHERE status = 'suspended';

ALTER TABLE staff DROP CONSTRAINT staff_suspended_reason_check;
ALTER TABLE staff DROP COLUMN suspended_at;
ALTER TABLE staff DROP COLUMN suspended_reason;

ALTER TABLE staff DROP CONSTRAINT staff_status_check;
ALTER TABLE staff ADD CONSTRAINT staff_status_check CHECK (status IN ('active', 'dismissed'));
