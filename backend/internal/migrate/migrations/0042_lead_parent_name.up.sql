-- 0042_lead_parent_name — отдельное имя родителя в заявке (Q-036, CTR-CRM-010): раздельные ФИО ученика
-- (name) и родителя (parent_name); телефон заявки — контакт родителя. NOT NULL DEFAULT '' безопасно
-- для существующих строк. При зачислении parent_name становится именем аккаунта родителя.
ALTER TABLE catalog_leads ADD COLUMN parent_name TEXT NOT NULL DEFAULT '';
