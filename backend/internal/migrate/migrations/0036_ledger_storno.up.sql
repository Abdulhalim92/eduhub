-- 0036_ledger_storno — сторно ошибочного пополнения баланса (Q-033, PLT-BAL-030, BR-010): расширяем
-- допустимые типы проводок значением 'storno'. Добавление значения в CHECK безопасно — существующие
-- строки (topup, charge) остаются валидными, перезаписи таблицы нет.
ALTER TABLE ledger DROP CONSTRAINT ledger_type_check;
ALTER TABLE ledger ADD CONSTRAINT ledger_type_check CHECK (type IN ('topup', 'charge', 'storno'));
