-- 0019_group_price — цена группы (CTR-GRP-010, BR-028): база для начислений ученикам (CTR-FIN-050).
-- Деньги — BIGINT в дирамах (money.md). 0 — цена не задана (месячная задача такие группы пропускает).
ALTER TABLE groups ADD COLUMN price_diram BIGINT NOT NULL DEFAULT 0;
