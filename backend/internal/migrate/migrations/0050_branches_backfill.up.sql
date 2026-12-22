-- 0050_branches_backfill — филиалы из текстовых названий (заявки, группы, смены) и проставление branch_id.
-- Ключ — (center_id, lower(trim(name))). Главный: филиал самой ранней заявки, иначе самой ранней группы,
-- иначе самой ранней смены; центр, у которого уже есть главный, второго не получает. Идемпотентно.
WITH src AS (
    SELECT center_id, btrim(branch, E' \t\r\n') AS name, created_at AS ts, 1 AS prio, id FROM branch_submissions
    UNION ALL
    SELECT center_id, btrim(branch, E' \t\r\n'), created_at, 2, id FROM groups
    UNION ALL
    SELECT center_id, btrim(branch, E' \t\r\n'), started_at, 3, id FROM teacher_shifts
),
src_ne AS (
    SELECT * FROM src WHERE name <> ''
),
main_pick AS (
    SELECT DISTINCT ON (center_id) center_id, lower(name) AS lname
    FROM src_ne
    ORDER BY center_id, prio, ts, id
),
names AS (
    SELECT DISTINCT ON (center_id, lower(name))
           center_id, name, lower(name) AS lname,
           min(ts) OVER (PARTITION BY center_id, lower(name)) AS first_ts
    FROM src_ne
    ORDER BY center_id, lower(name), prio, ts, id
)
INSERT INTO branches (center_id, name, is_main, created_at, updated_at)
SELECT n.center_id, n.name,
       (m.lname = n.lname AND NOT EXISTS (SELECT 1 FROM branches b WHERE b.center_id = n.center_id AND b.is_main)),
       n.first_ts, n.first_ts
FROM names n
JOIN main_pick m ON m.center_id = n.center_id
ORDER BY n.center_id, (m.lname = n.lname) DESC, n.first_ts, n.lname
ON CONFLICT DO NOTHING;

UPDATE groups t SET branch_id = b.id
FROM branches b
WHERE t.branch_id IS NULL AND b.center_id = t.center_id AND lower(b.name) = lower(btrim(t.branch, E' \t\r\n'));

UPDATE teacher_shifts t SET branch_id = b.id
FROM branches b
WHERE t.branch_id IS NULL AND b.center_id = t.center_id AND lower(b.name) = lower(btrim(t.branch, E' \t\r\n'));

UPDATE branch_submissions t SET branch_id = b.id
FROM branches b
WHERE t.branch_id IS NULL AND b.center_id = t.center_id AND lower(b.name) = lower(btrim(t.branch, E' \t\r\n'));
