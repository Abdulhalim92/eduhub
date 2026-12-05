ALTER TABLE connect_requests DROP COLUMN IF EXISTS processed_at;
ALTER TABLE connect_requests DROP COLUMN IF EXISTS decline_reason;
ALTER TABLE connect_requests DROP COLUMN IF EXISTS center_id;
