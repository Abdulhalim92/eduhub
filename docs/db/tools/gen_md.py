import json, re, sys
from collections import Counter, OrderedDict

src, out = sys.argv[1], sys.argv[2]
D = json.load(open(src))
T = D['tables']
by = {t['n']: t for t in T}
dom_of = {t['n']: t['d'] for t in T}
domains = D['domains']

TYPE = {
    'bigint': 'bigint', 'integer': 'int', 'text': 'text', 'boolean': 'bool', 'jsonb': 'jsonb',
    'date': 'date', 'timestamp with time zone': 'timestamptz', 'double precision': 'float8', 'bytea': 'bytea',
}
def mtype(t):
    return TYPE.get(t, re.sub(r'\W+', '_', t))

def md(s):
    return str(s).replace('|', '\\|').replace('\n', ' ')

def slug(s):
    s = s.lower()
    s = re.sub(r'[^\w\s-]', '', s)
    return re.sub(r'\s+', '-', s.strip())

nCols = sum(len(t['cols']) for t in T)
nFk = sum(len(t['fk']) for t in T)
L = []
w = L.append

w('# Схема базы данных')
w('')
w(f'Фактическая схема PostgreSQL бэкенда (`backend/`) после миграции `{D["migration"]:04d}`: {len(T)} таблиц, {nCols} полей, {nFk} внешних ключей. '
  'Снимок снят с локальной базы, в которой применены все миграции, поэтому учитывает и `CREATE TABLE`, и последующие `ALTER`.')
w('')
w('- Источник правды — миграции `backend/internal/migrate/migrations/`. Этот документ их не заменяет; после новой миграции его пересобирают командой `python3 docs/db/tools/build.py` (временная база, рабочая не затрагивается).')
w('- Целевая модель данных описана в `docs/tz/20-data-model.md`; расхождения с ней собраны в разделе [«Расхождения с моделью данных ТЗ»](#расхождения-с-моделью-данных-тз).')
w('- Назначения таблиц и описания полей составлены по комментариям миграций. Описания с пометкой *(по названию)* выведены из имени поля, в миграциях они не прокомментированы.')
w('- Допустимые значения полей взяты из CHECK-ограничений базы.')
w(f'- Интерактивная версия с поиском: [`schema.html`](schema.html).')
w('')

# ---------- findings
w('## Расхождения с моделью данных ТЗ')
w('')
w('| Правило в `20-data-model.md` | Фактическая схема |')
w('|:--|:--|')
for fd in D['findings']:
    w(f"| {md(fd['rule'])} | {md(re.sub(r'\[\[(\w+)\]\]', r'`\1`', fd['body']))} |")
w('')

# ---------- domain overview flowchart
w('## Домены и связи между ними')
w('')
w('Блоки — домены (группировка по назначению, в базе её нет), стрелки — внешние ключи из одного домена в другой с их количеством. '
  'Ключи на `centers` (центр-владелец записи) учтены в стрелках к домену «Платформа и тарифы».')
w('')
did = {d: f'D{i}' for i, d in enumerate(domains)}
edges = Counter()
for t in T:
    for f in t['fk']:
        a, b = dom_of[t['n']], dom_of.get(f['ref'])
        if b and a != b:
            edges[(a, b)] += 1
w('```mermaid')
w('flowchart LR')
for d in domains:
    cnt = sum(1 for t in T if t['d'] == d)
    w(f'    {did[d]}["{d}<br/>{cnt} табл."]')
for (a, b), c in sorted(edges.items(), key=lambda x: (domains.index(x[0][0]), domains.index(x[0][1]))):
    w(f'    {did[a]} -->|{c}| {did[b]}')
w('```')
w('')

# ---------- TOC
w('## Содержание')
w('')
for d in domains:
    items = [t for t in T if t['d'] == d]
    w(f'- [{d}](#{slug(d)}): ' + ', '.join(f'[`{t["n"]}`](#{slug(t["n"])})' for t in items))
w('')

# ---------- per domain
def card(a, b_cols_unique, nullable):
    # a: from table side many; returns relation token
    left = '||' if not nullable else '|o'
    right = 'o|' if b_cols_unique else 'o{'
    return left + '--' + right

def fk_is_unique(t, cols):
    cols = list(cols)
    pk = [c[0] for c in t['cols'] if c[4]]
    if pk == cols:
        return True
    for u in t['uq']:
        m = re.match(r'UNIQUE \((.*)\)', u)
        if m and [x.strip() for x in m.group(1).split(',')] == cols:
            return True
    for ix in t['ix']:
        if 'UNIQUE' in ix and ' WHERE ' not in ix:
            m = re.search(r'\((.*)\)$', ix)
            if m and [x.strip() for x in m.group(1).split(',')] == cols:
                return True
    return False

for d in domains:
    items = [t for t in T if t['d'] == d]
    w(f'## {d}')
    w('')
    rels, ext = [], OrderedDict()
    hidden = 0
    for t in items:
        for f in t['fk']:
            if f['ref'] == 'centers' and d != 'Платформа и тарифы':
                hidden += 1
                continue
            col = f['cols'][0]
            c = next(c for c in t['cols'] if c[0] == col)
            nullable = not c[2]
            rel = card(None, fk_is_unique(t, f['cols']), nullable)
            rels.append(f'    {f["ref"]} {rel} {t["n"]} : "{", ".join(f["cols"])}"')
            if dom_of.get(f['ref']) != d:
                ext[f['ref']] = True
    w('```mermaid')
    w('erDiagram')
    for t in items:
        w(f'    {t["n"]} {{')
        for c in t['cols']:
            keys = []
            if c[4]: keys.append('PK')
            if c[5]: keys.append('FK')
            if keys:
                w(f'        {mtype(c[1])} {c[0]} {",".join(keys)}')
        if not any(c[4] or c[5] for c in t['cols']):
            w(f'        {mtype(t["cols"][0][1])} {t["cols"][0][0]}')
        w('    }')
    w('\n'.join(rels)) if rels else None
    w('```')
    w('')
    notes = []
    if hidden:
        notes.append(f'связи `center_id`/`tenant_id` → `centers` ({hidden}) не показаны')
    if ext:
        notes.append('таблицы из других доменов показаны без полей: ' + ', '.join(f'[`{x}`](#{slug(x)})' for x in ext))
    if notes:
        w('На схеме ' + '; '.join(notes) + '. В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.')
    else:
        w('В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.')
    w('')

    for t in items:
        w(f'### {t["n"]}')
        w('')
        w(t['p'])
        w('')
        meta = [f'Требования: {t["r"]}', f'создана в `{t["m"]}`']
        if t['alt']:
            meta.append('изменена в ' + ', '.join(f'`{m}`' for m in t['alt']))
        if t['rls']:
            meta.append('RLS включён')
        if t['trg']:
            meta.append('триггеры ' + ', '.join(f'`{g}`' for g in t['trg']))
        w('· '.join(meta) + '.')
        w('')
        w('| Поле | Тип | Ключ | Описание |')
        w('|:--|:--|:--|:--|')
        for c in t['cols']:
            key = []
            if c[4]: key.append('PK')
            if c[5]: key.append(f'FK → [`{c[5]}`](#{slug(c[5])})')
            if c[2] and not c[4]: key.append('NOT NULL')
            desc = md(c[6]).replace('(по названию)', '*(по названию)*')
            if c[7]:
                desc += ' Значения: ' + ', '.join(f'`{v}`' for v in c[7]) + '.'
            if c[3]:
                desc += f' По умолчанию: `{md(c[3])}`.'
            w(f'| `{c[0]}` | `{c[1]}` | {"<br>".join(key)} | {desc} |')
        w('')
        rev = [(x['n'], f['cols']) for x in T for f in x['fk'] if f['ref'] == t['n']]
        extra = []
        if rev:
            extra.append('**Ссылаются сюда:** ' + ', '.join(f'[`{n}`](#{slug(n)}) ({", ".join(cs)})' for n, cs in rev))
        ddl = []
        for u in t['uq']:
            ddl.append(u)
        for c in t['ck']:
            ddl.append(f'{c["n"]}: {c["def"]}')
        for ix in t['ix']:
            ddl.append(ix)
        for p in t['pol']:
            ddl.append(f'POLICY {p["name"]} USING {p["using"]}' + (f' WITH CHECK {p["check"]}' if p['check'] else ''))
        for e in extra:
            w(e)
            w('')
        if ddl:
            w('<details><summary>Ограничения и индексы</summary>')
            w('')
            w('```sql')
            for x in ddl:
                w(x)
            w('```')
            w('')
            w('</details>')
            w('')

open(out, 'w').write('\n'.join(L).rstrip() + '\n')
print('ok', len(L), 'lines')
