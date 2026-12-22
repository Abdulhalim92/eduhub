-- 0056_staff_account — связь сотрудника с аккаунтом по телефону (вход преподавателя, SYS-ACC-010).
ALTER TABLE staff ADD COLUMN account_id BIGINT NULL REFERENCES accounts(id);
