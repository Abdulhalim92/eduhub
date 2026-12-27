#!/usr/bin/env python3
"""Генератор Postman-коллекции «Линия» по маршрутам Go-бэкенда.

Читает исходники backend/internal (регистрации r.GET/POST/PUT/PATCH/DELETE, роли RequireRole,
структуры тел запросов, c.Query) и собирает коллекцию Postman v2.1 с общими скриптами
pre-request и post-response из соседних файлов scripts/*.js.

Запуск из корня репозитория:  python3 docs/postman/generate.py
Результат: docs/postman/Liniya.postman_collection.json и раздел «Реестр маршрутов» в docs/tz/50-api.md
(между маркерами <!-- routes:begin --> и <!-- routes:end -->).
"""
from __future__ import annotations

import json
import os
import re
from collections import OrderedDict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "backend", "internal")
OUT_DIR = os.path.dirname(os.path.abspath(__file__))

ROUTE_RE = re.compile(r'\br\.(GET|POST|PUT|PATCH|DELETE)\(\s*"([^"]+)"\s*,([^\n]*)\)')
ROLE_VAR_RE = re.compile(r'(\w+)\s*:=\s*auth\.RequireRole\(([^)]*)\)')
FUNC_RE = re.compile(r'^func \((\w+) \*?\w+\) (\w+)\(c \*gin\.Context\)\s*\{', re.M)
REGISTER_RE = re.compile(r'^func \(\w+ \*?\w+\) (Register\w*)\(', re.M)
STRUCT_RE = re.compile(r'^type (\w+) struct \{(.*?)^\}', re.M | re.S)
FIELD_RE = re.compile(r'^\s*(\w+)\s+([\w\.\*\[\]]+(?:\{\})?)\s+`[^`]*json:"([^",]*)[^"]*"', re.M)
QUERY_RE = re.compile(r'c\.(?:Query|DefaultQuery)\("([A-Za-z_]+)"')

# Публичные регистраторы: группа без auth.Middleware (server.go).
PUBLIC_REGISTRARS = {
    ("auth", "Register"), ("identity", "RegisterPublic"), ("identity", "RegisterSelect"),
    ("catalog", "RegisterPublic"), ("signup", "RegisterPublic"), ("acquiring", "RegisterPublic"),
    ("telegram", "RegisterPublic"),
}
SELECT_REGISTRARS = {("identity", "RegisterSelect")}

ROLE_NAMES = {
    "auth.RoleSuperAdmin": "superadmin", "auth.RoleCenterAdmin": "center_admin",
    "auth.RoleStudent": "student", "auth.RoleParent": "parent", "auth.RoleTeacher": "teacher",
}

# Переменная Postman для параметра пути — по предыдущему сегменту.
PATH_VAR = {
    "centers": "centerId", "groups": "groupId", "lessons": "lessonId", "students": "studentId",
    "staff": "staffId", "tests": "testId", "invoices": "invoiceId", "courses": "courseId",
    "plans": "planId", "children": "childId", "charges": "chargeId", "payments": "paymentId",
    "shifts": "shiftId", "files": "fileId", "moderation": "submissionId", "requests": "requestId",
    "connections": "connectionId", "leads": "leadId", "rules": "ruleId", "rewards": "rewardId",
    "assets": "assetId", "issues": "issueId", "expenses": "expenseId", "packages": "packageId",
    "access": "accessId", "discounts": "discountId", "schemes": "schemeId", "notifications": "notificationId",
    "users": "userId", "modules": "moduleId", "invites": "inviteId", "recurring": "recurringId",
    "course-requests": "courseRequestId", "coin-rules": "coinRuleId", "materials": "materialId",
    "asset-issues": "assetIssueId", "discount-assignments": "discountAssignmentId",
    "discount-rules": "discountRuleId", "branches": "branchId", "guardians": "guardianAccountId",
    "connect-requests": "connectRequestId", "topup-requests": "topupRequestId",
}
# Параметры-слова (не идентификаторы): своя переменная со значением по умолчанию в окружении.
WORD_PARAMS = {"kind": "integrationKind", "key": "settingKey", "action": "leadAction", "conn": "connToken"}

FOLDER_TITLES = {
    "auth": "Auth — веб-вход, токены, сотрудник", "identity": "Identity — вход по SMS, членства",
    "centers": "Платформа — центры", "plans": "Платформа — тарифы", "billing": "Платформа — счета и смена тарифа",
    "finance": "Платформа — баланс центров", "marketplace": "Платформа — магазин методик",
    "sms": "Платформа — SMS-пакеты", "moderation": "Платформа — модерация каталога",
    "overview": "Платформа — сводка", "auditlog": "Платформа — журнал аудита", "settings": "Платформа — настройки",
    "integrations": "Платформа — интеграции центров", "signup": "Заявки на подключение",
    "cabinet": "Кабинет центра — профиль, люди, группы", "journal": "Кабинет центра — журнал",
    "cashier": "Кабинет центра — касса, начисления, баллы, зарплата", "acquiring": "Кабинет центра — эквайринг",
    "inventory": "Кабинет центра — инвентарь", "files": "Кабинет центра — файлы", "catalog": "Каталог и лиды",
    "notify": "Уведомления", "nps": "NPS", "dictionaries": "Справочники",
    "student": "Web-приложение — ученик", "parent": "Web-приложение — родитель",
    "teacher": "Web-приложение — преподаватель", "telegram": "Telegram", "server": "Служебное",
}
FOLDER_ORDER = ["server", "auth", "identity", "signup", "catalog", "overview", "centers", "plans", "billing",
                "finance", "marketplace", "sms", "moderation", "integrations", "settings", "auditlog",
                "dictionaries", "cabinet", "journal", "cashier", "acquiring", "inventory", "files", "notify",
                "nps", "student", "parent", "teacher", "telegram"]


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def go_files(pkg_dir: str):
    for name in sorted(os.listdir(pkg_dir)):
        if name.endswith(".go") and not name.endswith("_test.go"):
            yield os.path.join(pkg_dir, name)


def package_dirs():
    for base, dirs, files in os.walk(SRC):
        if any(f.endswith(".go") and not f.endswith("_test.go") for f in files):
            yield base


# ---------- структуры тел запросов ----------
STRUCTS: dict[str, dict[str, OrderedDict]] = {}  # pkg -> type -> fields


def parse_fields(body: str) -> OrderedDict:
    fields = OrderedDict()
    for _name, typ, tag in FIELD_RE.findall(body):
        if tag and tag != "-":
            fields[tag] = typ
    return fields


def load_structs():
    for d in package_dirs():
        pkg = os.path.basename(d)
        for p in go_files(d):
            for name, body in STRUCT_RE.findall(read(p)):
                STRUCTS.setdefault(pkg, {})[name] = parse_fields(body)


def example(tag: str, typ: str, pkg: str, depth: int = 0):
    t = typ.lstrip("*")
    low = tag.lower()
    if t.startswith("[]"):
        inner = example(tag, t[2:], pkg, depth + 1)
        return [inner] if inner is not None else []
    if t in ("string",):
        if "phone" in low:
            return "+992 90 123 45 67"
        if "period" in low:
            return "{{period}}"
        if "date" in low or low.endswith("on") or low in ("from", "to"):
            return "{{today}}"
        if "password" in low:
            return "Demo12345"
        if "login" in low:
            return "demo_login"
        if "method" in low:
            return "cash"
        if "reason" in low:
            return "Причина действия"
        if "token" in low:
            return "{{refreshToken}}"
        return "Пример"
    if t == "money.Somoni":
        return 150.50  # сомони с точностью до дирама (BR-027): не более двух знаков
    if t in ("int", "int64", "int32", "uint", "float64"):
        if low.endswith("id"):
            var = {"centerid": "centerId", "groupid": "groupId", "studentid": "studentId", "lessonid": "lessonId",
                   "teacherid": "staffId", "staffid": "staffId", "courseid": "courseId", "ruleid": "ruleId",
                   "tenantid": "centerId", "chargeid": "chargeId"}.get(low)
            return "{{" + var + "}}" if var else 1
        if "points" in low or "coin" in low:
            return 10
        if "amount" in low or "price" in low or "diram" in low or "somoni" in low:
            return 100
        return 1
    if t == "bool":
        return False
    if t in ("time.Time",):
        return "{{todayIso}}"
    if t in ("json.RawMessage", "any", "interface{}", "map[string]any", "map[string]string"):
        return {}
    if depth > 3:
        return None
    ref_pkg, ref = (t.split(".", 1) if "." in t else (pkg, t))
    fields = STRUCTS.get(ref_pkg, {}).get(ref)
    if fields is None:
        return None
    return {k: example(k, v, ref_pkg, depth + 1) for k, v in fields.items()}


def func_bodies(src: str):
    out = {}
    starts = [(m.group(2), m.start(), m.end()) for m in FUNC_RE.finditer(src)]
    for i, (name, s, e) in enumerate(starts):
        end = starts[i + 1][1] if i + 1 < len(starts) else len(src)
        out[name] = src[e:end]
    return out


def body_for(handler_body: str, pkg: str):
    if not re.search(r'(ShouldBindJSON|bindJSON|BindJSON|BindOptionalJSON)\(', handler_body):
        return None
    m = re.search(r'var (\w+) struct \{(.*?)\n\t\}', handler_body, re.S)
    if m:
        return {k: example(k, v, pkg) for k, v in parse_fields(m.group(2)).items()}
    m = re.search(r'var (\w+) ([\w\.]+)\b', handler_body) or re.search(r'(\w+) := ([\w\.]+)\{\}', handler_body)
    if m:
        typ = m.group(2)
        ex = example("body", typ, pkg)
        if isinstance(ex, dict):
            return ex
    return {}


# ---------- маршруты ----------
def collect_routes():
    routes = []
    for d in package_dirs():
        pkg = os.path.basename(d)
        bodies, role_vars, registrars = {}, {}, []
        srcs = {p: read(p) for p in go_files(d)}
        for src in srcs.values():
            bodies.update(func_bodies(src))
        for p, src in srcs.items():
            for var, args in ROLE_VAR_RE.findall(src):
                role_vars[var] = [ROLE_NAMES.get(a.strip(), a.strip()) for a in args.split(",") if a.strip()]
            reg_spans = [(m.group(1), m.start()) for m in REGISTER_RE.finditer(src)]
            for m in ROUTE_RE.finditer(src):
                method, path, rest = m.group(1), m.group(2), m.group(3)
                registrar = None
                for name, pos in reg_spans:
                    if pos < m.start():
                        registrar = name
                parts = [x.strip() for x in rest.split(",") if x.strip()]
                handler = parts[-1] if parts else ""
                hname = handler.split(".")[-1]
                roles = []
                for mw in parts[:-1]:
                    if mw in role_vars:
                        roles += role_vars[mw]
                # Встроенный auth.RequireRole(a, b) разрезан split(",") на части — роли ищем по всей строке middleware.
                mw_src = rest[: rest.rfind(handler)] if handler else rest
                roles += [ROLE_NAMES.get(a, a) for a in re.findall(r'auth\.Role\w+', mw_src)]
                hb = bodies.get(hname, "")
                public = (pkg, registrar) in PUBLIC_REGISTRARS or pkg == "server"
                routes.append({
                    "pkg": pkg, "method": method, "path": path, "handler": hname, "roles": roles,
                    "public": public, "select": (pkg, registrar) in SELECT_REGISTRARS,
                    "body": body_for(hb, pkg) if method in ("POST", "PUT", "PATCH") else None,
                    "query": sorted(set(QUERY_RE.findall(hb))), "file": os.path.relpath(p, ROOT),
                })
    return routes


def pm_path(path: str):
    segs, variables = [], []
    raw = path.strip("/").split("/")
    for i, s in enumerate(raw):
        if s.startswith(":"):
            name = s[1:]
            prev = raw[i - 1] if i else ""
            if name in WORD_PARAMS:
                var = WORD_PARAMS[name]
            else:
                # Смысл короткого параметра (:rid, :aid, :lid) задаёт предыдущий сегмент пути.
                var = PATH_VAR.get(prev) or {"gid": "groupId", "lid": "lessonId", "sid": "studentId",
                                             "tid": "testId", "fid": "fileId"}.get(name, "id" if name == "id" else name + "Id")
            segs.append(":" + name)
            variables.append({"key": name, "value": "{{" + var + "}}"})
        else:
            segs.append(s)
    return segs, variables


IDEMPOTENT_HINT = ("pay", "top-up", "plan-change", "points", "payments", "reverse", "refund", "accrue",
                   "sales", "invoice", "charges", "salary", "expenses")


def make_item(rt):
    segs, variables = pm_path(rt["path"])
    raw = "{{baseUrl}}/" + "/".join(segs)
    query = [{"key": q, "value": "", "disabled": True} for q in rt["query"]]
    headers = [{"key": "Content-Type", "value": "application/json"}] if rt["body"] is not None else []
    if rt["method"] in ("POST", "PUT", "PATCH") and any(h in rt["path"] for h in IDEMPOTENT_HINT):
        headers.append({"key": "Idempotency-Key", "value": "{{idempotencyKey}}"})
    who = "публичный" if rt["public"] else ("роли: " + ", ".join(rt["roles"]) if rt["roles"] else "любая авторизованная роль")
    if rt["select"]:
        who = "токен выбора членства (selectToken)"
    desc = f"{who}. Обработчик `{rt['handler']}` — `{rt['file']}`."
    req = OrderedDict([
        ("method", rt["method"]),
        ("header", headers),
        ("url", OrderedDict([("raw", raw + ("?" + "&".join(q + "=" for q in rt["query"]) if rt["query"] else "")),
                              ("host", ["{{baseUrl}}"]), ("path", segs),
                              ("query", query), ("variable", variables)])),
        ("description", desc),
    ])
    if rt["public"]:
        req["auth"] = {"type": "noauth"}
    elif rt["select"]:
        req["auth"] = {"type": "bearer", "bearer": [{"key": "token", "value": "{{selectToken}}", "type": "string"}]}
    if rt["body"] is not None:
        req["body"] = {"mode": "raw", "raw": json.dumps(rt["body"], ensure_ascii=False, indent=2),
                       "options": {"raw": {"language": "json"}}}
    name = f"{rt['method']} {rt['path']}"
    return OrderedDict([("name", name), ("request", req), ("response", [])])


def script(name: str):
    with open(os.path.join(OUT_DIR, "scripts", name), encoding="utf-8") as f:
        return f.read().splitlines()


def flows():
    """Готовые сценарии входа с захватом токенов (выполнять по порядку)."""
    def req(name, method, path, body, auth="noauth", tests=None, desc=""):
        it = OrderedDict([("name", name), ("request", OrderedDict([
            ("method", method),
            ("header", [{"key": "Content-Type", "value": "application/json"}]),
            ("url", {"raw": "{{baseUrl}}" + path, "host": ["{{baseUrl}}"], "path": path.strip("/").split("/")}),
            ("auth", {"type": "noauth"} if auth == "noauth" else
             {"type": "bearer", "bearer": [{"key": "token", "value": auth, "type": "string"}]}),
            ("body", {"mode": "raw", "raw": json.dumps(body, ensure_ascii=False, indent=2),
                      "options": {"raw": {"language": "json"}}}),
            ("description", desc),
        ])), ("response", [])])
        if tests:
            it["event"] = [{"listen": "test", "script": {"type": "text/javascript", "exec": tests}}]
        return it
    return OrderedDict([
        ("name", "00 · Сценарии входа (запускать первыми)"),
        ("description", "Вход под демо-учётками из backend/README.md (раздел «Демо-доступ»). Токены сохраняются "
                        "в переменные окружения автоматически (общий post-response скрипт)."),
        ("item", [
            req("Веб: SuperAdmin (demo_admin)", "POST", "/auth/login",
                {"login": "{{adminLogin}}", "password": "{{demoPassword}}"},
                desc="Сохраняет accessToken/refreshToken."),
            req("Веб: администратор центра (demo_center)", "POST", "/auth/login",
                {"login": "{{centerLogin}}", "password": "{{demoPassword}}"}),
            req("Преподаватель: логин и пароль (demo_teacher)", "POST", "/auth/staff/login",
                {"login": "{{teacherLogin}}", "password": "{{demoPassword}}"}),
            req("SMS: запросить код", "POST", "/auth/otp/request", {"phone": "{{phone}}"},
                desc="Код в dev пишется в лог api: docker compose logs api | grep 'otp (dev stub)'. "
                     "Вставьте его в переменную окружения otpCode."),
            req("SMS: подтвердить код", "POST", "/auth/otp/verify", {"phone": "{{phone}}", "code": "{{otpCode}}"},
                desc="Одно членство — сразу токены; несколько — selectToken и список memberships "
                     "(первое сохраняется в tenantId/role)."),
            req("SMS: выбрать членство", "POST", "/auth/membership", {"tenantId": "{{tenantId}}", "role": "{{role}}"},
                auth="{{selectToken}}", desc="Нужен selectToken из предыдущего шага."),
            req("Обновить токены", "POST", "/auth/refresh", {"refreshToken": "{{refreshToken}}"}),
            req("Выйти (отозвать refresh-токен)", "POST", "/auth/logout", {"refreshToken": "{{refreshToken}}"},
                tests=["pm.test('204 No Content', () => pm.response.to.have.status(204));",
                       "pm.environment.unset('accessToken'); pm.environment.unset('refreshToken');"]),
        ]),
    ])


API_DOC = os.path.join(ROOT, "docs", "tz", "50-api.md")
BEGIN, END = "<!-- routes:begin -->", "<!-- routes:end -->"


def access_label(rt):
    if rt["select"]:
        return "токен выбора членства"
    if rt["public"]:
        return "публичный"
    return ", ".join(rt["roles"]) if rt["roles"] else "любая авторизованная роль"


def write_api_registry(unique, ordered):
    """Реестр маршрутов в docs/tz/50-api.md между маркерами (перезаписывается целиком)."""
    by_pkg = {}
    for rt in unique:
        by_pkg.setdefault(rt["pkg"], []).append(rt)
    out = [BEGIN, "", f"Всего маршрутов: {len(unique)}. Пути — как в коде; `:param` — параметр пути.", ""]
    for p in ordered:
        out += [f"#### {FOLDER_TITLES.get(p, p)}", "", "| Метод | Путь | Доступ |", "|:--|:--|:--|"]
        for rt in sorted(by_pkg[p], key=lambda r: (r["path"], r["method"])):
            out.append(f"| `{rt['method']}` | `{rt['path']}` | {access_label(rt)} |")
        out.append("")
    out.append(END)
    text = read(API_DOC)
    if BEGIN not in text or END not in text:
        raise SystemExit(f"В {API_DOC} нет маркеров {BEGIN} / {END}")
    head, rest = text.split(BEGIN, 1)
    _, tail = rest.split(END, 1)
    with open(API_DOC, "w", encoding="utf-8") as f:
        f.write(head + "\n".join(out) + tail)


def main():
    load_structs()
    routes = collect_routes()
    # /health из server.go
    srv = read(os.path.join(SRC, "server", "server.go"))
    for m in re.finditer(r'r\.(GET)\("(/health)"', srv):
        routes.append({"pkg": "server", "method": "GET", "path": "/health", "handler": "health", "roles": [],
                       "public": True, "select": False, "body": None, "query": [], "file": "backend/internal/server/server.go"})
    seen, unique = set(), []
    for rt in routes:
        key = (rt["method"], rt["path"])
        if key not in seen:
            seen.add(key)
            unique.append(rt)
    folders = OrderedDict()
    for rt in sorted(unique, key=lambda r: (r["path"], r["method"])):
        folders.setdefault(rt["pkg"], []).append(make_item(rt))
    ordered = [p for p in FOLDER_ORDER if p in folders] + sorted(p for p in folders if p not in FOLDER_ORDER)
    items = [flows()] + [OrderedDict([("name", FOLDER_TITLES.get(p, p)), ("item", folders[p])]) for p in ordered]
    coll = OrderedDict([
        ("info", OrderedDict([
            ("name", "Линия — Backend API"),
            ("description", "Сгенерировано docs/postman/generate.py по маршрутам backend/internal. "
                            f"Маршрутов: {len(unique)}. Авторизация по умолчанию — Bearer {{{{accessToken}}}}; "
                            "публичные маршруты помечены noauth. Общие скрипты: scripts/pre-request.js, "
                            "scripts/post-response.js."),
            ("schema", "https://schema.getpostman.com/json/collection/v2.1.0/collection.json"),
        ])),
        ("auth", {"type": "bearer", "bearer": [{"key": "token", "value": "{{accessToken}}", "type": "string"}]}),
        ("event", [
            {"listen": "prerequest", "script": {"type": "text/javascript", "exec": script("pre-request.js")}},
            {"listen": "test", "script": {"type": "text/javascript", "exec": script("post-response.js")}},
        ]),
        ("item", items),
    ])
    out = os.path.join(OUT_DIR, "Liniya.postman_collection.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(coll, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"routes: {len(unique)}, folders: {len(folders)}, bodies: {sum(1 for r in unique if r['body'])} -> {out}")
    write_api_registry(unique, ordered)
    print(f"registry -> {API_DOC}")


if __name__ == "__main__":
    main()
