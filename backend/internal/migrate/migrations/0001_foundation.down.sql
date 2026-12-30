-- Роль liniya_app общая для кластера и права по умолчанию не удаляются: их используют другие базы кластера.
-- Расширение pgcrypto тоже остаётся.
DROP SEQUENCE IF EXISTS sms_sale_seq;
DROP SEQUENCE IF EXISTS receipt_no_seq;
DROP SEQUENCE IF EXISTS invoice_number_seq;
