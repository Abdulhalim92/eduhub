#!/usr/bin/env python3
"""Пересборка docs/db/schema.md и docs/db/schema.html по фактической схеме PostgreSQL.

Что делает:
1. создаёт временную базу в контейнере PostgreSQL стека, применяет к ней все миграции
   backend/internal/migrate/migrations/*.up.sql по порядку (рабочая база не затрагивается);
2. снимает схему из каталога PostgreSQL (таблицы, поля, ключи, CHECK, индексы, RLS, триггеры);
3. дополняет её назначениями таблиц и описаниями полей из descriptions.py;
4. пишет schema.md (gen_md.py) и schema.html (template.html), удаляет временную базу.

Запуск из корня репозитория (нужен запущенный контейнер базы стека):
    python3 docs/db/tools/build.py
Переменные окружения: DB_CONTAINER (по умолчанию eduhub-db-1), DB_USER (eduhub).

Новая таблица или поле без описания в descriptions.py — ошибка со списком недостающего.
"""
from __future__ import annotations

import datetime
import glob
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MIGR = os.path.join(ROOT, "backend", "internal", "migrate", "migrations")
OUT_MD = os.path.join(ROOT, "docs", "db", "schema.md")
OUT_HTML = os.path.join(ROOT, "docs", "db", "schema.html")
CONTAINER = os.environ.get("DB_CONTAINER", "eduhub-db-1")
USER = os.environ.get("DB_USER", "eduhub")
TMPDB = "schema_snapshot_tmp"

DOMAINS = {
    "Платформа и тарифы": "centers plans platform_settings center_profiles center_integrations managers sms_packages sms_sales branch_submissions branches",
    "Идентификация и доступ": "users accounts account_files phone_change_requests memberships otp_codes login_attempts access_credentials telegram_links connect_requests revoked_tokens",
    "Люди центра": "students student_guardians staff staff_invites",
    "Каталог и маркетплейс": "courses course_access course_permissions course_requests catalog_leads nps_responses ratings",
    "Учёба и журнал": "groups rooms schedule_exceptions lessons attendance tests test_attempts test_submissions homeworks homework_submissions homework_submission_files material_visibility material_views material_reminders lesson_stories lesson_story_reactions files notifications",
    "Деньги: счета и платежи": "ledger invoices invoice_events payments charges transfer_requests lesson_balances topup_requests discount_rules discount_assignments acquiring_connections acquiring_unmatched acquiring_intents idempotency_keys",
    "Касса и расходы": "cash_settings cash_shifts expenses recurring_expenses assets asset_issues",
    "Зарплата": "salary_schemes salary_accruals salary_entries salary_payouts staff_payout_methods",
    "Баллы и награды": "coin_rules coin_rule_grants rewards reward_orders point_grants point_lots group_point_budgets student_achievements",
    "Сообщения": "dialogs messages dialog_reads",
    "Аудит": "audit_log support_sessions",
}

INTROSPECT = r"""
with t as (
  select c.oid, c.relname, c.relrowsecurity rls
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind in ('r','p') and c.relname<>'schema_migrations'
)
select json_agg(json_build_object(
  'name', t.relname, 'rls', t.rls,
  'columns', (select json_agg(json_build_object(
      'name', a.attname, 'type', format_type(a.atttypid,a.atttypmod),
      'notnull', a.attnotnull, 'default', pg_get_expr(d.adbin,d.adrelid)) order by a.attnum)
    from pg_attribute a left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum
    where a.attrelid=t.oid and a.attnum>0 and not a.attisdropped),
  'constraints', (select json_agg(json_build_object('name',co.conname,'type',co.contype,
      'def', pg_get_constraintdef(co.oid),
      'cols',(select json_agg(a.attname order by k.ord) from unnest(co.conkey) with ordinality k(n,ord)
              join pg_attribute a on a.attrelid=t.oid and a.attnum=k.n),
      'ref', case when co.contype='f' then co.confrelid::regclass::text end) order by co.contype, co.conname)
    from pg_constraint co where co.conrelid=t.oid),
  'indexes', (select json_agg(pg_get_indexdef(i.indexrelid) order by pg_get_indexdef(i.indexrelid))
    from pg_index i where i.indrelid=t.oid
      and not exists (select 1 from pg_constraint co where co.conindid=i.indexrelid)),
  'policies', (select json_agg(json_build_object('name',p.polname,'cmd',p.polcmd,
      'using',pg_get_expr(p.polqual,p.polrelid),'check',pg_get_expr(p.polwithcheck,p.polrelid)))
    from pg_policy p where p.polrelid=t.oid),
  'triggers', (select json_agg(tg.tgname order by tg.tgname) from pg_trigger tg where tg.tgrelid=t.oid and not tg.tgisinternal)
) order by t.relname) from t;
"""


def psql(db: str, sql: str | None = None, stdin: str | None = None, quiet=True) -> str:
    cmd = ["docker", "exec", "-i", CONTAINER, "psql", "-U", USER, "-d", db, "-v", "ON_ERROR_STOP=1", "-At"]
    if quiet:
        cmd.append("-q")
    if sql is not None:
        cmd += ["-c", sql]
    r = subprocess.run(cmd, input=stdin, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"psql ({db}) failed: {r.stderr.strip()[:2000]}")
    return r.stdout


def migrations() -> list[str]:
    files = sorted(glob.glob(os.path.join(MIGR, "*.up.sql")))
    if not files:
        raise SystemExit(f"нет миграций в {MIGR}")
    return files


def snapshot() -> tuple[list, int]:
    files = migrations()
    psql("postgres", f"DROP DATABASE IF EXISTS {TMPDB}")
    psql("postgres", f"CREATE DATABASE {TMPDB}")
    try:
        for f in files:
            # каждая миграция — отдельный вызов: CREATE INDEX CONCURRENTLY не работает внутри транзакции
            psql(TMPDB, stdin=open(f, encoding="utf-8").read())
        data = json.loads(psql(TMPDB, INTROSPECT))
    finally:
        psql("postgres", f"DROP DATABASE IF EXISTS {TMPDB}")
    last = int(os.path.basename(files[-1]).split("_", 1)[0])
    return data, last


def created_altered() -> tuple[dict, dict]:
    created, altered = {}, {}
    for f in migrations():
        mig = os.path.basename(f)[: -len(".up.sql")]
        sql = open(f, encoding="utf-8").read()
        for m in re.findall(r"create table(?: if not exists)? ([a-z_]+)", sql, re.I):
            created.setdefault(m.lower(), mig)
        for m in re.findall(r"alter table(?: if exists)?(?: only)? ([a-z_]+)", sql, re.I):
            altered.setdefault(m.lower(), set()).add(mig)
    return created, altered


def findings(T: list) -> list[dict]:
    """Расхождения фактической схемы с правилами docs/tz/20-data-model.md. [[t]] — ссылка на таблицу."""
    center_tables = [t for t in T if any(c[0] in ("center_id", "tenant_id") for c in t["cols"])]
    rls = [t["n"] for t in T if t["rls"]]
    pols = [p["name"] for t in T for p in t["pol"]]
    no_rls = [t for t in center_tables if not t["rls"]]
    composite_fk = [f for t in T for f in t["fk"] if len(f["cols"]) > 1]
    id_big = [t["n"] for t in T if any(c[0] == "id" and c[4] and c[1] == "bigint" for c in t["cols"])]
    id_text = [t["n"] for t in T if any(c[0] == "id" and c[4] and c[1] == "text" for c in t["cols"])]
    no_id = [t["n"] for t in T if not any(c[0] == "id" and c[4] for c in t["cols"])]
    with_center = [t["n"] for t in T if any(c[0] == "center_id" for c in t["cols"])]
    with_tenant = [t["n"] for t in T if any(c[0] == "tenant_id" for c in t["cols"])]
    somoni = [(t["n"], c[0], c[1]) for t in T for c in t["cols"] if c[0].endswith("_somoni")]
    somoni_bad = [f"{n}.{c} {ty}" for n, c, ty in somoni if ty != "numeric(14,2)"]
    diram = [(t["n"], c[0]) for t in T for c in t["cols"] if c[0].endswith("_diram")]
    diram_nn = [f"{n}.{c}" for t in T for n, c in [(t["n"], x[0]) for x in t["cols"] if x[0].endswith("_diram") and x[2]]]
    pts = [f"{t['n']}.{c[0]}" for t in T for c in t["cols"]
           if c[1] == "integer" and (c[0] in ("coin", "points", "remaining", "amount") and t["n"] in
                                     ("point_grants", "point_lots", "group_point_budgets", "students"))]
    trg = {t["n"]: t["trg"] for t in T if t["n"] in ("ledger", "audit_log")}
    tl = lambda names: ", ".join(f"[[{n}]]" for n in names)
    code = lambda names: ", ".join(f"`{n}`" for n in names)
    out = []
    out.append({
        "rule": "RLS на каждой таблице центра, тест на таблицу без политики",
        "t": f"RLS включён на {len(rls)} из {len(center_tables)} таблиц центра",
        "body": f"RLS есть у {tl(rls) or 'ни одной таблицы'} (политики {code(pols)}). У остальных {len(no_rls)} таблиц с колонкой центра изоляция держится на условиях `WHERE` в репозиториях.",
        "ok": not no_rls,
    })
    out.append({
        "rule": "Составные ключи (`tenant_id`, `id`)",
        "t": "Составных внешних ключей нет" if not composite_fk else f"Составных внешних ключей: {len(composite_fk)}",
        "body": "База не мешает связать строку с объектом другого центра: изоляция обеспечивается кодом." if not composite_fk else "Часть связей защищена составными ключами.",
        "ok": False,
    })
    out.append({
        "rule": "Идентификаторы UUID v7",
        "t": "Ключи bigint, а не UUID",
        "body": f"`id bigint` (identity) у {len(id_big)} таблиц, `text` у {len(id_text)} ({tl(id_text)}); у {len(no_id)} таблиц ключ без колонки `id`.",
        "ok": False,
    })
    out.append({
        "rule": "Колонка центра `tenant_id`",
        "t": "Центр хранится в center_id",
        "body": f"`center_id` в {len(with_center)} таблицах; `tenant_id` в {tl(with_tenant)}.",
        "ok": False,
    })
    money_body = f"{len(somoni)} колонок `*_somoni`"
    money_body += " — все `numeric(14,2)`, как требует `BR-027`." if not somoni_bad else f"; не `numeric(14,2)`: {code(somoni_bad)}."
    if diram:
        money_body += (f" Прежние колонки `*_diram` (`bigint`, дирамы; {len(diram)} шт.) оставлены на переходный период: код их не читает и не пишет, "
                       f"удаляются отдельной миграцией.")
        if diram_nn:
            money_body += f" С `NOT NULL` остались: {code(diram_nn)}."
    out.append({
        "rule": "Деньги `NUMERIC(14,2)` в сомони, суффикс `_somoni`",
        "t": "Деньги в сомони NUMERIC(14,2)" if not somoni_bad else "Не все деньги в NUMERIC(14,2)",
        "body": money_body,
        "ok": not somoni_bad and not diram,
    })
    out.append({
        "rule": "Баллы — целые числа",
        "t": "Баллы целыми числами",
        "body": f"`integer` в {code(pts)}." if pts else "Баллы хранятся целыми числами.",
        "ok": True,
    })
    out.append({
        "rule": "Финансовые журналы только на добавление",
        "t": "Неизменяемость журналов соблюдена",
        "body": f"Триггеры [[ledger]] ({code(trg.get('ledger', []))}) и [[audit_log]] ({code(trg.get('audit_log', []))}) запрещают изменение; у `audit_log` хеш-цепочка sha256.",
        "ok": True,
    })
    return out


def build() -> None:
    sys.path.insert(0, HERE)
    import descriptions as DSC  # noqa: E402

    raw, last = snapshot()
    created, altered = created_altered()
    t2d = {t: d for d, names in DOMAINS.items() for t in names.split()}
    missing = []
    tables = []
    for t in raw:
        n = t["name"]
        if n not in t2d:
            missing.append(f"домен: таблица {n} не отнесена ни к одному домену (DOMAINS в build.py)")
        if n not in DSC.TABLES:
            missing.append(f"назначение: таблица {n} (TABLES в descriptions.py)")
        cons = t["constraints"] or []
        pk = next((c["cols"] for c in cons if c["type"] == "p"), [])
        fks = [{"cols": c["cols"], "ref": c["ref"], "def": c["def"]} for c in cons if c["type"] == "f"]
        fkcol = {f["cols"][0]: f["ref"] for f in fks if len(f["cols"]) == 1}
        cks = [{"n": c["name"], "def": c["def"]} for c in cons if c["type"] == "c"]
        enums = {}
        for c in cks:
            for col, arr in re.findall(r"\(?(\w+) = ANY \(\(?ARRAY\[(.*?)\]", c["def"]):
                enums[col] = re.findall(r"'([^']*)'", arr)
        cols = []
        for c in t["columns"]:
            desc = DSC.COLS.get(f"{n}.{c['name']}") or DSC.COMMON.get(c["name"])
            if not desc:
                missing.append(f"поле: {n}.{c['name']} (COLS в descriptions.py)")
            cols.append([c["name"], c["type"], c["notnull"], c["default"], c["name"] in pk,
                         fkcol.get(c["name"]), desc or "", enums.get(c["name"], [])])
        p, r = DSC.TABLES.get(n, ("", ""))
        tables.append({
            "n": n, "d": t2d.get(n, ""), "m": created.get(n),
            "alt": sorted(altered.get(n, set()) - {created.get(n)}),
            "rls": t["rls"], "pol": t["policies"] or [], "trg": t["triggers"] or [],
            "cols": cols, "fk": fks, "uq": [c["def"] for c in cons if c["type"] == "u"],
            "ck": cks, "ix": t["indexes"] or [], "p": p, "r": r,
        })
    if missing:
        raise SystemExit("Не хватает описаний (" + str(len(missing)) + "):\n" + "\n".join(missing))

    data = {
        "generated": datetime.date.today().isoformat(), "migration": last,
        "domains": list(DOMAINS), "tables": tables, "findings": findings(tables),
    }
    tmp = os.path.join(HERE, ".schema-data.json")
    json.dump(data, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    try:
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "gen_md.py"), tmp, OUT_MD], check=True)
        payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
        html = open(os.path.join(HERE, "template.html"), encoding="utf-8").read().replace("__DATA__", payload)
        open(OUT_HTML, "w", encoding="utf-8").write(html)
    finally:
        os.remove(tmp)
    print(f"migration {last:04d}: {len(tables)} tables, {sum(len(t['cols']) for t in tables)} columns -> {OUT_MD}, {OUT_HTML}")


if __name__ == "__main__":
    build()
