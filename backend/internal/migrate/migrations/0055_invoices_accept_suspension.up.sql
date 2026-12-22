-- 0055_invoices_accept_suspension — подтверждение приостановки сверх лимита при смене тарифа (BR-008, BR-044).
ALTER TABLE invoices ADD COLUMN accept_suspension BOOLEAN NOT NULL DEFAULT FALSE;
