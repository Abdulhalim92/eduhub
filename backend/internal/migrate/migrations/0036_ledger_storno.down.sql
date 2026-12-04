-- Откат: сузить тип проводок обратно до topup|charge. NOT VALID — существующие строки (возможные
-- storno-проводки, append-only, BR-010) не проверяются и остаются историей, но новые storno
-- запрещены. Так откат не падает при наличии storno-строк и не удаляет денежные проводки.
ALTER TABLE ledger DROP CONSTRAINT ledger_type_check;
ALTER TABLE ledger ADD CONSTRAINT ledger_type_check CHECK (type IN ('topup', 'charge')) NOT VALID;
