#!/usr/bin/env python3
"""Запись примеров ответов для Postman-коллекции «Линия» с живого локального стека.

Прогоняет каждый запрос коллекции (Liniya.postman_collection.json) против docker compose стека
под демо-учётками разных ролей и сохраняет реальные ответы в docs/postman/examples.json:

  * 401 — без токена (для закрытых маршрутов);
  * 403 — под ролью, которой маршрут не разрешён, и владельцем чужого центра (/centers/:id);
  * 404 — с несуществующим идентификатором в пути;
  * 400 — с пустым телом {} (для запросов с телом);
  * успешный (или фактический) ответ под разрешённой ролью с примером тела.

Затем generate.py подмешивает examples.json в коллекцию.

ВНИМАНИЕ: мутации меняют dev-базу. После записи базу пересоздают и заполняют сидом заново.
Скрипт работает только с локальным адресом (127.0.0.1 / localhost).

Запуск из корня репозитория:
    python3 docs/postman/record_examples.py [--base-url http://127.0.0.1:8080]
    python3 docs/postman/generate.py
"""
from __future__ import annotations

import argparse
import http.client
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from collections import OrderedDict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roles import ROLE_TITLES, SUCCESS_ORDER, success_role  # noqa: E402

OUT_DIR = os.path.dirname(os.path.abspath(__file__))
COLLECTION = os.path.join(OUT_DIR, "Liniya.postman_collection.json")
ENVIRONMENT = os.path.join(OUT_DIR, "Liniya.local.postman_environment.json")
EXAMPLES = os.path.join(OUT_DIR, "examples.json")

DB_CONTAINER = "eduhub-db-1"
API_CONTAINER = "eduhub-api-1"
DEMO_PASSWORD = "Demo12345"
MISSING_ID = "999999999"
OTHER_CENTER = "2"

APP_ROLES = ["student", "parent", "teacher"]
STAFF_ROLES = ["cashier", "admin", "center_admin", "superadmin"]

# Маршруты, успешный вызов которых ломает дальнейшую запись (сессии, пароли демо-учёток):
# выполняются последними.
LAST_RE = re.compile(r"password|logout|sessions|credentials|/block|/suspend|/dismiss|/revoke|DELETE")


# ---------------------------------------------------------------- HTTP

class Response:
    def __init__(self, code: int, ctype: str, body: bytes):
        self.code, self.ctype, self.body = code, ctype, body


def http_call(base: str, method: str, path: str, token: str | None, body: str | None,
              query: dict | None = None) -> Response:
    url = base + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = body.encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Accept", "application/json")
    req.add_header("X-Request-Id", "postman-record-" + uuid.uuid4().hex[:12])
    if data is not None:
        req.add_header("Content-Type", "application/json")
    if method in ("POST", "PUT", "PATCH", "DELETE"):
        req.add_header("Idempotency-Key", str(uuid.uuid4()))
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return Response(r.status, r.headers.get("Content-Type", ""), r.read())
    except urllib.error.HTTPError as e:
        return Response(e.code, e.headers.get("Content-Type", ""), e.read())


def as_json(resp: Response):
    try:
        return json.loads(resp.body or b"null")
    except ValueError:
        return None


# ---------------------------------------------------------------- DB

def sql(query: str) -> str:
    out = subprocess.run(["docker", "exec", DB_CONTAINER, "psql", "-U", "eduhub", "-d", "eduhub", "-Atc", query],
                         capture_output=True, text=True, check=False)
    return out.stdout.strip().split("\n")[0].strip() if out.returncode == 0 else ""


# ---------------------------------------------------------------- sessions

class Sessions:
    """Токены демо-учёток по ролям; перелогин при отозванном токене."""

    PHONES = {"admin": "+992900000007", "cashier": "+992900000008",
              "student": "+992900000001", "parent": "+992900000002"}

    def __init__(self, base: str):
        self.base = base
        self.tokens: dict[str, str] = {}
        self.refresh: dict[str, str] = {}
        self.select_token: str | None = None

    def login(self, role: str) -> str | None:
        if role == "superadmin":
            r = http_call(self.base, "POST", "/auth/login", None,
                          json.dumps({"login": "demo_admin", "password": DEMO_PASSWORD}))
        elif role == "center_admin":
            r = http_call(self.base, "POST", "/auth/login", None,
                          json.dumps({"login": "demo_center", "password": DEMO_PASSWORD}))
        elif role == "teacher":
            r = http_call(self.base, "POST", "/auth/staff/login", None,
                          json.dumps({"login": "demo_teacher", "password": DEMO_PASSWORD}))
        else:
            r = self.otp_login(self.PHONES[role], role)
        body = as_json(r) or {}
        sess = body.get("session") if isinstance(body.get("session"), dict) else body
        if r.code == 200 and sess.get("token"):
            self.tokens[role] = sess["token"]
            if sess.get("refreshToken"):
                self.refresh[role] = sess["refreshToken"]
            return sess["token"]
        print(f"  ! вход {role}: {r.code} {r.body[:200]!r}", file=sys.stderr)
        return None

    def otp_login(self, phone: str, role: str) -> Response:
        since = time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(time.time() - 2))
        http_call(self.base, "POST", "/auth/otp/request", None, json.dumps({"phone": phone}))
        code = None
        for _ in range(20):
            logs = subprocess.run(["docker", "logs", "--since", since, API_CONTAINER],
                                  capture_output=True, text=True).stdout + \
                subprocess.run(["docker", "logs", "--since", since, API_CONTAINER],
                               capture_output=True, text=True).stderr
            tail = phone[-2:]
            for line in logs.splitlines():
                if "otp (dev stub)" in line:
                    try:
                        rec = json.loads(line)
                    except ValueError:
                        continue
                    if str(rec.get("phone", "")).endswith(tail):
                        code = str(rec.get("code"))
            if code:
                break
            time.sleep(0.3)
        r = http_call(self.base, "POST", "/auth/otp/verify", None, json.dumps({"phone": phone, "code": code}))
        body = as_json(r) or {}
        if r.code == 200 and body.get("selectToken"):
            self.select_token = body["selectToken"]
            r = http_call(self.base, "POST", "/auth/membership", body["selectToken"],
                          json.dumps({"tenantId": 1, "role": role}))
        return r

    def token(self, role: str) -> str | None:
        return self.tokens.get(role) or self.login(role)


# ---------------------------------------------------------------- IDs

ID_SQL = {
    "centerId": "select 1",
    "groupId": "select id from groups where center_id=1 and teacher_id=1 and status='active' order by id limit 1",
    "lessonId": "select id from lessons where center_id=1 and teacher_id=1 and date<=current_date order by date desc, id desc limit 1",
    "studentId": "select 1",
    "childId": "select student_id from student_guardians where account_id=(select id from accounts where phone='+992900000002') order by student_id limit 1",
    "staffId": "select 1",
    "testId": "select id from tests where center_id=1 order by id limit 1",
    "invoiceId": "select id from invoices where center_id=1 order by (status='pending') desc, id desc limit 1",
    "courseId": "select id from courses where owner_center_id is null and status='published' order by id limit 1",
    "planId": "select id from plans where active order by id limit 1",
    "chargeId": "select id from charges where center_id=1 and student_id=1 order by id desc limit 1",
    "submissionId": "select id from branch_submissions order by (status='pending') desc, id limit 1",
    "requestId": "select id from course_requests order by (status='pending') desc, id limit 1",
    "fileId": "select f.id from files f where f.center_id=1 and f.status='uploaded' and f.student_id is null order by f.id desc limit 1",
    "paymentId": "select id from payments where center_id=1 and student_id=1 order by id desc limit 1",
    "shiftId": "select id from cash_shifts where center_id=1 order by id desc limit 1",
    "assetId": "select id from assets where center_id=1 order by id limit 1",
    "assetIssueId": "select id from asset_issues where center_id=1 order by (status='issued') desc, id limit 1",
    "leadId": "select id from catalog_leads where center_id=1 order by id desc limit 1",
    "courseRequestId": "select id from course_requests where center_id=1 order by (status='pending') desc, id limit 1",
    "coinRuleId": "select id from coin_rules where center_id=1 order by id limit 1",
    "materialId": "select 3", "moduleId": "select 1",
    "discountAssignmentId": "select id from discount_assignments where center_id=1 order by (status='active') desc, id limit 1",
    "ruleId": "select id from discount_rules where center_id=1 and status='active' order by id limit 1",
    "discountRuleId": "select id from discount_rules where center_id=1 order by id limit 1",
    "branchId": "select id from branches where center_id=1 order by is_main, id limit 1",
    "guardianAccountId": "select account_id from student_guardians where student_id=1 order by id limit 1",
    "rewardId": "select id from rewards where center_id=1 order by id limit 1",
    "rewardOrderId": "select id from reward_orders where center_id=1 and status='pending' order by id limit 1",
    "recurringId": "select id from recurring_expenses where center_id=1 order by active desc, id limit 1",
    "expenseId": "select id from expenses where center_id=1 order by id desc limit 1",
    "packageId": "select id from sms_packages order by id limit 1",
    "accessId": "select id from course_access order by id limit 1",
    "inviteId": "select id from staff_invites where center_id=1 order by (status='pending') desc, id limit 1",
    "connectRequestId": "select id from connect_requests where status='new' order by id limit 1",
    "topupRequestId": "select id from topup_requests order by (status='pending') desc, id limit 1",
    "homeworkId": "select h.id from homeworks h join students s on s.group_id=h.group_id where s.id=1 order by h.id desc limit 1",
    "homeworkSubmissionId": "select hs.id from homework_submissions hs join homeworks h on h.id=hs.homework_id where h.group_id in (select id from groups where teacher_id=1) order by hs.id desc limit 1",
    "chatId": "select id from dialogs where account_a=1 or account_b=1 order by id limit 1",
    "roomId": "select id from rooms where center_id=1 order by id limit 1",
    "scheduleExceptionId": "select id from schedule_exceptions where center_id=1 order by id desc limit 1",
    "transferRequestId": "select id from transfer_requests where center_id=1 and status='pending' order by id limit 1",
    "paymentIntentId": "select id from acquiring_intents where student_id=(" + "select student_id from student_guardians where account_id=(select id from accounts where phone='+992900000002') order by student_id limit 1) order by id desc limit 1",
    "storyId": "select ls.id from lesson_stories ls join lessons l on l.id=ls.lesson_id join students s on s.group_id=l.group_id where s.id=1 order by ls.id desc limit 1",
}

# Контекстные значения: (шаблон пути, переменная) -> SQL.
CONTEXT_SQL = [
    (r"^/me/children/", "chargeId", "select id from charges where student_id=(select student_id from student_guardians where account_id=(select id from accounts where phone='+992900000002') order by student_id limit 1) order by (paid_somoni<total_somoni) desc, id desc limit 1"),
    (r"^/me/children/", "paymentId", "select id from payments where student_id=(select student_id from student_guardians where account_id=(select id from accounts where phone='+992900000002') order by student_id limit 1) order by id desc limit 1"),
    (r"^/me/children/", "transferRequestId", "select id from transfer_requests where parent_account_id=(select id from accounts where phone='+992900000002') order by (status='pending') desc, id desc limit 1"),
    (r"^/me/teacher/courses", "courseId", "select id from courses where owner_staff_id=1 order by id limit 1"),
    (r"^/centers/:id/courses", "courseId", "select 14"),
    (r"^/courses/:id/lessons/", "lessonId", "select 2"),
    (r"^/courses/", "courseId", "select 14"),
    (r"^/billing/", "invoiceId", "select id from invoices where status='pending' order by id limit 1"),
    (r"^/me/teacher/homeworks/", "homeworkId", "select h.id from homeworks h join groups g on g.id=h.group_id where g.teacher_id=1 and exists(select 1 from homework_submissions hs where hs.homework_id=h.id) order by h.id limit 1"),
    (r"^/me/teacher/homeworks/.*/review", "studentId", "select hs.student_id from homework_submissions hs join homeworks h on h.id=hs.homework_id join groups g on g.id=h.group_id where g.teacher_id=1 order by hs.id limit 1"),
    (r"^/me/teacher/homeworks/.*/files/", "fileId", "select hsf.file_id from homework_submission_files hsf order by hsf.submission_id desc limit 1"),
    (r"^/marketplace/requests/", "requestId", "select id from course_requests order by (status='pending') desc, id limit 1"),
]


class IDs:
    def __init__(self, env_values: dict):
        self.env = env_values
        self.cache: dict[str, str] = {}

    def value(self, var: str, path: str) -> str:
        for pattern, v, q in CONTEXT_SQL:
            if v == var and re.search(pattern, path):
                key = f"{var}@{pattern}"
                if key not in self.cache:
                    self.cache[key] = sql(q) or self.base(var)
                return self.cache[key]
        return self.base(var)

    def base(self, var: str) -> str:
        if var not in self.cache:
            got = sql(ID_SQL[var]) if var in ID_SQL else ""
            self.cache[var] = got or str(self.env.get(var, "1") or "1")
        return self.cache[var]


# ---------------------------------------------------------------- sanitizing

JWT_RE = re.compile(r"eyJ[\w-]+\.[\w-]+\.[\w-]+")
PHONE_RE = re.compile(r"\+992(\d{2})\d{5}(\d{2})")
SECRET_KEYS = {"token", "accessToken", "refreshToken", "selectToken", "password", "tempPassword",
               "temporaryPassword", "secret", "webhookSecret", "otp", "otpCode"}


def sanitize(value, depth=0):
    if isinstance(value, dict):
        return OrderedDict((k, "<скрыто>" if k in SECRET_KEYS and isinstance(v, str) and v else sanitize(v, depth + 1))
                           for k, v in value.items())
    if isinstance(value, list):
        return [sanitize(v, depth + 1) for v in value[:3]]
    if isinstance(value, str):
        value = JWT_RE.sub("<jwt>", value)
        value = PHONE_RE.sub(lambda m: f"+992{m.group(1)}*****{m.group(2)}", value)
        return value if len(value) <= 400 else value[:400] + "…"
    return value


GENERATED_PHONE_RE = re.compile(r"\+99293\d{7}")


def sanitize_request(raw: str) -> str:
    """Тело запроса в примере: токены и пароль — переменными окружения, сгенерированные телефоны — шаблоном."""
    raw = JWT_RE.sub("{{refreshToken}}", raw)
    raw = raw.replace(DEMO_PASSWORD, "{{demoPassword}}")
    return GENERATED_PHONE_RE.sub("+992930000001", raw)


def example_body(resp: Response) -> tuple[str, str]:
    ct = resp.ctype.split(";")[0].strip().lower()
    if resp.code == 204 or not resp.body:
        return "", "text"
    if ct == "application/json":
        data = as_json(resp)
        return json.dumps(sanitize(data), ensure_ascii=False, indent=2), "json"
    if ct.startswith("text/"):
        return PHONE_RE.sub("+992** ***** **", JWT_RE.sub("<jwt>", resp.body.decode(errors="replace")[:2000])), "text"
    return f"<двоичный ответ {ct or 'application/octet-stream'}, {len(resp.body)} байт>", "text"


# ---------------------------------------------------------------- request bodies

# Явные тела для запросов, где пример по структуре не годится.
BODY_OVERRIDES = {
    "POST /auth/login": {"login": "demo_admin", "password": DEMO_PASSWORD},
    "POST /auth/staff/login": {"login": "demo_teacher", "password": DEMO_PASSWORD},
    "POST /auth/otp/request": {"phone": "+992900000001"},
    "PUT /centers/:id/grade-scale": {"scale": 5},
}

# Поля конкретных запросов: допустимые значения перечислений (CHECK-ограничения схемы и проверки сервисов).
ROUTE_FIELDS = {
    "POST /centers/:id/groups": {"schedule": "Пн, Чт", "startTime": "18:30", "status": "active",
                                 "startsAt": "{{today}}", "endsAt": "2027-06-30", "teacherId": 2, "roomId": None},
    "PATCH /centers/:id/groups/:gid": {"schedule": "Пн, Ср, Пт", "status": "active", "startsAt": "2026-09-01",
                                       "endsAt": "2027-06-30", "roomId": None},
    "POST /centers/:id/rewards": {"category": "Мерч", "status": "active", "imageFileId": None},
    "PATCH /centers/:id/rewards/:rid": {"category": "Мерч", "status": "active", "imageFileId": None},
    "POST /centers/:id/coin-rules": {"scope": "group", "threshold": 80, "active": True},
    "PATCH /centers/:id/coin-rules/:crid": {"scope": "group", "threshold": 80, "active": True},
    "PATCH /centers/:id/rooms/:rid": {"status": "active"},
    "PATCH /centers/:id/students/:sid/status": {"status": "active"},
    "POST /centers/:id/leads": {"source": "call"},
    "POST /centers/:id/schedule/exceptions": {"kind": "holiday", "date": "2027-01-08", "dateTo": None,
                                              "groupId": None, "branchId": None, "newDate": None,
                                              "newStartTime": None, "substituteTeacherId": None},
    "POST /centers/:id/staff": {"role": "teacher"},
    "POST /centers/:id/staff/invites": {"role": "teacher", "branchId": None},
    "POST /centers/:id/access": {"kind": "student", "id": 4, "login": "demo_student4"},
    "POST /moderation/:id/decision": {"decision": "published", "desc": None, "gps": None, "gpsConfirmed": True},
    "POST /marketplace/requests/:id/process": {"action": "reject"},
    "POST /marketplace/courses/:id/grants": {"centerId": 3, "mode": "granted"},
    "POST /me/ratings": {"objectKind": "center", "objectId": 1, "stars": 5},
    "POST /me/children/:sid/ratings": {"objectKind": "center", "objectId": 1, "stars": 5},
    "POST /centers/:id/discount-rules": {"kind": "percent", "percent": 10, "amount": 0, "validUntil": "2027-06-30T00:00:00+05:00"},
    "POST /centers/:id/tests": {"lessonId": None, "questions": [{"type": "single", "text": "2 + 2 = ?", "options": ["3", "4"], "correct": 1}]},
    "POST /me/teacher/tests": {"lessonId": None, "questions": [{"type": "single", "text": "2 + 2 = ?", "options": ["3", "4"], "correct": 1}]},
    "POST /centers/:id/tests/:tid/submit": {"answers": [1]},
    "POST /me/tests/:tid/submit": {"answers": [1]},
    "POST /centers/:id/branches": {"city": "Душанбе", "district": "Сино", "address": "ул. Айни, 45",
                                   "phone": "+992900000099", "gps": {"lat": 38.5598, "lng": 68.787},
                                   "desc": {"ru": "Новый филиал центра с тремя аудиториями и библиотекой",
                                            "tj": "Филиали нави марказ бо се синфхона ва китобхона",
                                            "en": "New branch with three classrooms and a library"}},
    "POST /centers/:id/balance/top-up": {"method": "Безнал (Р/С)", "confirmed": True, "receivedOn": "{{today}}",
                                         "reference": "PP-2026-0001"},
    "POST /signup/connect-request": {"consent": True},
    "POST /me/children/:sid/photo": {"contentType": "image/jpeg"},
    "POST /me/profile/avatar": {"contentType": "image/jpeg"},
    "PUT /settings/:key": {"value": "8"},
    "PUT /centers/:id/manager": {"manager": "Нигора Р."},
    "PUT /me/teacher/lessons/:id/topic": {"courseItemId": None, "topic": "Дроби: сложение и вычитание"},
    "POST /me/children/:sid/charges/:cid/pay-online": {"amount": 1},
    "POST /centers/:id/groups/:gid/points": {"amount": 5},
    "POST /me/teacher/groups/:id/points": {"amount": 5},
    "POST /centers/:id/lessons/:lid/substitute": {"teacherId": 2},
    "POST /centers/:id/salary/payouts": {"proofFileId": None},
    "POST /centers/:id/plan-change": {"planId": "pro"},
    "POST /centers/offers": {"planId": "basic"},
    "POST /sms/sales": {"packageId": "sms500", "mode": "bonus"},
    "POST /centers": {"name": "Демо центр Рекорд", "planId": "start"},
    "PUT /centers/:id/groups/:gid/course": {"courseId": 14},
    "PUT /me/teacher/groups/:id/course": {"courseId": 7},
    "POST /me/teacher/groups/:id/homeworks": {"mode": "online", "deadline": "2027-01-15T18:00:00+05:00", "acceptLate": True, "lessonId": "sql:select id from lessons where group_id=(select id from groups where center_id=1 and teacher_id=1 and status='active' order by id limit 1) order by date desc limit 1"},
    "POST /centers/:id/students/:sid/transfer-debt": {"fromGroupId": 1, "toGroupId": "sql:select id from groups where center_id=1 and status='active' and id<>1 order by id limit 1"},
    "POST /me/chats": {"accountId": 3},
    "POST /me/teacher/homeworks/:hid/submissions/:sid/review": {"passed": None, "grade": 5, "comment": "Хорошая работа"},
    "PUT /me/teacher/lessons/:id/attendance": {"entries": [{"studentId": "sql:select s.id from students s where s.group_id=(select group_id from lessons where id=(select id from lessons where center_id=1 and teacher_id=1 and date<=current_date order by date desc, id desc limit 1)) order by s.id limit 1", "status": "present"}]},
}

# Поля, которые генератор заполнил неподходящим значением.
FIELD_FIXES = {
    "startTime": "10:00", "newStartTime": "11:00", "startsAt": None, "endsAt": None,
    "cardLast4": "4417", "email": "demo@example.com", "contentType": "application/pdf",
    "description": "Пример описания", "direction": "Математика", "reason": "Пример причины",
    "relation": "mother", "reaction": "like", "decision": "approve", "phone": "+992900000099",
    "newPhone": "+992900000098", "phone_number": "+992900000099", "scale": 5, "stars": 5,
    "sizeBytes": 1024, "durationMin": 60, "capacity": 12, "percent": 10, "threshold": 80,
    "txNo": "TX-0001", "reference": "REF-0001", "paymentUrl": "https://pay.example.com/checkout",
    "login": "demo_new_user", "adminLogin": "demo_new_admin", "code": "1234", "tags": "демо",
    "language": "ru",
}


def resolve_sql(v):
    """Значения вида «sql:SELECT …» подставляются из демо-базы (в том числе во вложенных полях)."""
    if isinstance(v, str) and v.startswith("sql:"):
        got = sql(v[4:])
        return int(got) if got.isdigit() else got
    if isinstance(v, dict):
        return {k: resolve_sql(x) for k, x in v.items()}
    if isinstance(v, list):
        return [resolve_sql(x) for x in v]
    return v


def unique_value(key: str):
    tag = uuid.uuid4().hex[:6]
    if key in ("login", "adminLogin"):
        return f"demo_{tag}"
    return "+99293" + str(int(tag, 16) % 10_000_000).zfill(7)


def fix_fields(data):
    if isinstance(data, dict):
        out = OrderedDict()
        for k, v in data.items():
            if k in ("login", "adminLogin", "phone", "newPhone"):
                out[k] = unique_value(k)
            elif k in FIELD_FIXES:
                fix = FIELD_FIXES[k]
                if fix is None:
                    if k in ("startsAt", "endsAt"):
                        fix = time.strftime("%Y-%m-%d")
                out[k] = fix
            else:
                out[k] = fix_fields(v)
        return out
    if isinstance(data, list):
        return [fix_fields(v) for v in data]
    return data


def apply_hints(payload: str | None, err) -> str | None:
    """По ошибке 400 с fields подставляет первое допустимое значение («a | b»)."""
    if not payload or not isinstance(err, dict) or not isinstance(err.get("fields"), dict):
        return None
    try:
        data = json.loads(payload)
    except ValueError:
        return None
    if not isinstance(data, dict):
        return None
    changed = False
    for field, hint in err["fields"].items():
        if not isinstance(hint, str) or " | " not in hint:
            continue
        first = hint.split(" | ")[0].strip().strip("«»\"'")
        val = int(first) if first.isdigit() else first
        if data.get(field) != val:
            data[field] = val
            changed = True
    return json.dumps(data, ensure_ascii=False, indent=2) if changed else None


# ---------------------------------------------------------------- recording

def parse_access(desc: str) -> tuple[str, list[str]]:
    if desc.startswith("публичный"):
        return "public", []
    if desc.startswith("токен выбора"):
        return "select", []
    m = re.match(r"роли: ([^.]*)\.", desc)
    if m:
        roles = [r.strip() for r in m.group(1).split(",")]
        if "owner" in roles and "center_admin" not in roles:
            roles.append("center_admin")
        return "roles", roles
    return "any", []


def query_defaults() -> dict:
    """Значения обязательных параметров запроса (иначе обработчик отвечает 400)."""
    return {"from": time.strftime("%Y-%m-01"), "to": time.strftime("%Y-%m-%d", time.localtime(time.time() + 30 * 86400)),
            "period": time.strftime("%Y-%m"), "address": "Душанбе, проспект Рудаки, 10"}


# Параметры с форматом, отличным от умолчания (from/to — месяцы, а не даты).
QUERY_OVERRIDES = {
    "GET /me/teacher/income-certificate": {"from": "2026-10", "to": "2026-12"},
    "GET /me/teacher/salary/months": {"from": "2026-10", "to": "2026-12"},
}


def item_query(item) -> dict:
    keys = {q["key"] for q in item["request"]["url"].get("query", [])}
    out = {k: v for k, v in query_defaults().items() if k in keys}
    out.update(QUERY_OVERRIDES.get(item["name"], {}))
    return out


class Recorder:
    def __init__(self, base: str):
        self.base = base
        env = json.load(open(ENVIRONMENT, encoding="utf-8"))
        self.env = {v["key"]: v.get("value", "") for v in env["values"]}
        self.sessions = Sessions(base)
        self.ids = IDs(self.env)
        self.examples: dict[str, list] = {}
        self.stats: dict[str, int] = {}
        self.no_success: list[str] = []
        self.server_errors: list[str] = []
        self.last_values: dict[str, str] = {}

    # --- request helpers

    def resolve_path(self, item, overrides: dict | None = None) -> str:
        path = "/" + "/".join(item["request"]["url"]["path"])
        tmpl = path
        self.last_values = {}
        for v in item["request"]["url"].get("variable", []):
            var = v["value"].strip("{}")
            val = (overrides or {}).get(v["key"]) or self.ids.value(var, tmpl)
            self.last_values[v["key"]] = str(val)
            path = path.replace(":" + v["key"], urllib.parse.quote(str(val)), 1)
        return path

    def resolve_body(self, raw: str | None, name: str = "") -> str | None:
        if raw is None:
            return None
        if name in BODY_OVERRIDES:
            raw = json.dumps(BODY_OVERRIDES[name], ensure_ascii=False)
        # идентификаторы — числами, а не строками
        raw = re.sub(r'"\{\{(\w+Id|centerId)\}\}"', lambda m: self.ids.base(m.group(1)) if m.group(1) in ID_SQL else m.group(0), raw)
        raw = raw.replace('"{{period}}"', '"' + time.strftime("%Y-%m") + '"')

        def sub(m):
            name = m.group(1)
            if name == "demoPassword":
                return DEMO_PASSWORD
            if name == "today":
                return time.strftime("%Y-%m-%d")
            if name == "todayIso":
                return time.strftime("%Y-%m-%dT18:00:00+05:00", time.localtime(time.time() + 7 * 86400))
            if name == "refreshToken":
                return self.sessions.refresh.get("superadmin", "")
            if name in ID_SQL:
                return self.ids.base(name)
            return str(self.env.get(name, ""))
        raw = re.sub(r"\{\{(\w+)\}\}", sub, raw)
        try:
            data = json.loads(raw)
        except ValueError:
            return raw
        if name not in BODY_OVERRIDES:
            data = fix_fields(data)
            if isinstance(data, dict) and name in ROUTE_FIELDS:
                for k, v in ROUTE_FIELDS[name].items():
                    if v == "{{today}}":
                        v = time.strftime("%Y-%m-%d")
                    data[k] = resolve_sql(v)
        return json.dumps(data, ensure_ascii=False, indent=2)

    def call(self, item, role: str | None, overrides=None, body: str | None = "__default__", token=None):
        req = item["request"]
        method = req["method"]
        tmpl = "/" + "/".join(req["url"]["path"])
        path = self.resolve_path(item, overrides)
        raw = (req.get("body") or {}).get("raw")
        payload = self.resolve_body(raw, item["name"]) if body == "__default__" else body
        tok = token if token is not None else (self.sessions.token(role) if role else None)
        query = item_query(item)
        resp = http_call(self.base, method, path, tok, payload, query)
        if resp.code == 401 and role and token is None:
            # токен мог быть отозван предыдущим запросом (выход, смена пароля) — перелогин и повтор
            self.sessions.tokens.pop(role, None)
            tok = self.sessions.token(role)
            resp = http_call(self.base, method, path, tok, payload, query)
        if (req.get("auth") or {}).get("type") == "noauth":
            time.sleep(1.05)  # публичная группа ограничена 60 запросами в минуту
        return resp, payload

    def save(self, item, label: str, resp: Response, payload, overrides=None, noauth=False):
        req = item["request"]
        if resp.code >= 500:
            # ошибка сервера — не пример поведения API, а дефект: только в отчёт
            self.server_errors.append(f"{item['name']} ({label}) → {resp.code}")
            return
        body, lang = example_body(resp)
        url = json.loads(json.dumps(req["url"]))
        # в примере — фактические значения пути, с которыми получен ответ
        for v in url.get("variable", []):
            if overrides and v["key"] in overrides:
                v["value"] = overrides[v["key"]]
            elif v["key"] in self.last_values:
                v["value"] = self.last_values[v["key"]]
        q = item_query(item)
        have = {qp["key"] for qp in url.get("query", [])}
        url.setdefault("query", []).extend({"key": k, "value": "", "disabled": True} for k in q if k not in have)
        for qp in url.get("query", []):
            if qp["key"] in q:
                qp["value"], qp["disabled"] = q[qp["key"]], False
        if q:
            base_raw = url["raw"].split("?")[0]
            url["raw"] = base_raw + "?" + "&".join(f"{qp['key']}={qp['value']}" for qp in url.get("query", [])
                                                  if not qp.get("disabled"))
        orig = OrderedDict([("method", req["method"]), ("header", req.get("header", [])), ("url", url)])
        if noauth:
            orig["auth"] = {"type": "noauth"}
        if payload is not None:
            orig["body"] = {"mode": "raw", "raw": payload if payload != "{}" else "{}",
                            "options": {"raw": {"language": "json"}}}
            orig["body"]["raw"] = sanitize_request(orig["body"]["raw"])
        status = http.client.responses.get(resp.code, "")
        ex = OrderedDict([
            ("name", f"{resp.code} — {label}"),
            ("originalRequest", orig),
            ("status", status),
            ("code", resp.code),
            ("_postman_previewlanguage", lang),
            ("header", [{"key": "Content-Type", "value": resp.ctype or "application/json"}] if resp.body else []),
            ("cookie", []),
            ("body", body),
        ])
        lst = self.examples.setdefault(item["name"], [])
        if not any(e["name"] == ex["name"] for e in lst):
            lst.append(ex)
        self.stats[str(resp.code)] = self.stats.get(str(resp.code), 0) + 1

    # --- phases

    def negatives(self, item):
        req = item["request"]
        tmpl = "/" + "/".join(req["url"]["path"])
        kind, roles = parse_access(req.get("description", ""))
        has_body = req.get("body") is not None
        id_vars = [v["key"] for v in req["url"].get("variable", [])
                   if v["value"] not in ("{{centerId}}", "{{integrationKind}}", "{{settingKey}}",
                                          "{{leadAction}}", "{{connToken}}")]

        if kind != "public":
            resp, payload = self.call(item, None, token="")
            self.save(item, "без токена", resp, payload, noauth=True)
        if kind == "roles":
            denied_app = next((r for r in APP_ROLES if r not in roles), None)
            denied_staff = next((r for r in STAFF_ROLES if r not in roles), None)
            for r in (denied_app, denied_staff):
                if r:
                    resp, payload = self.call(item, r)
                    self.save(item, f"{ROLE_TITLES[r]} (нет прав)", resp, payload)
        allowed = roles if kind == "roles" else (SUCCESS_ORDER if kind == "any" else [])
        role = success_role(tmpl, allowed) if allowed else None
        if tmpl.startswith("/centers/:id") and "center_admin" in allowed:
            resp, payload = self.call(item, "center_admin", overrides={"id": OTHER_CENTER})
            self.save(item, "владелец чужого центра", resp, payload, overrides={"id": OTHER_CENTER})
        if id_vars and (role or kind == "public"):
            ov = {k: MISSING_ID for k in id_vars}
            resp, payload = self.call(item, role, overrides=ov)
            self.save(item, "несуществующий идентификатор" + (f" ({ROLE_TITLES[role]})" if role else ""),
                      resp, payload, overrides=ov)
        if has_body and (role or kind == "public"):
            resp, payload = self.call(item, role, body="{}")
            self.save(item, "пустое тело" + (f" ({ROLE_TITLES[role]})" if role else ""), resp, payload)

    def success(self, item):
        req = item["request"]
        tmpl = "/" + "/".join(req["url"]["path"])
        kind, roles = parse_access(req.get("description", ""))
        if kind == "select":
            if not self.sessions.select_token:
                return
            resp, payload = self.call(item, None, token=self.sessions.select_token)
            self.save(item, "токен выбора членства", resp, payload)
            return
        allowed = roles if kind == "roles" else (SUCCESS_ORDER if kind == "any" else [])
        role = success_role(tmpl, allowed) if allowed else None
        resp, payload = self.call(item, role)
        for _ in range(3):
            hinted = apply_hints(payload, as_json(resp)) if resp.code == 400 else None
            if not hinted:
                break
            resp, payload = self.call(item, role, body=hinted)
        label = ROLE_TITLES[role] if role else "публичный запрос"
        self.save(item, label, resp, payload)
        # второй разрешённый тип пользователя для общих маршрутов (/centers/:id — SuperAdmin)
        if kind == "roles" and role == "center_admin" and "superadmin" in roles and req["method"] == "GET":
            resp, payload = self.call(item, "superadmin")
            self.save(item, "SuperAdmin без режима поддержки" if resp.code == 403 else ROLE_TITLES["superadmin"],
                      resp, payload)

    def write_environment_ids(self):
        """Идентификаторы демо-данных — значения по умолчанию переменных пути в окружении."""
        env = json.load(open(ENVIRONMENT, encoding="utf-8"))
        for v in env["values"]:
            if v["key"] in ID_SQL and v["key"] in self.ids.cache:
                v["value"] = self.ids.cache[v["key"]]
        with open(ENVIRONMENT, "w", encoding="utf-8") as f:
            json.dump(env, f, ensure_ascii=False, indent=2)
            f.write("\n")

    def run(self, only: str | None = None):
        coll = json.load(open(COLLECTION, encoding="utf-8"))
        items = []

        # примеры пишутся только для справочника API (папка 99); сценарии и выход — без примеров
        reference = next(f for f in coll["item"] if f["name"].startswith("99"))
        for sub in reference["item"]:
            if sub["name"] != "Выход":
                items.extend(sub["item"])
        if only:
            items = [i for i in items if re.search(only, i["name"])]
        for role in SUCCESS_ORDER:
            if not self.sessions.token(role):
                raise SystemExit(f"не удалось войти под ролью {role}")
        print(f"запросов: {len(items)}; фаза 1 — ошибки и права")
        for n, it in enumerate(items, 1):
            self.negatives(it)
            if n % 50 == 0:
                print(f"  {n}/{len(items)}")
        reads = [i for i in items if i["request"]["method"] == "GET"]
        writes = [i for i in items if i["request"]["method"] != "GET"]
        writes.sort(key=lambda i: (bool(LAST_RE.search(i["name"])), not i["name"].endswith("/start")))
        print(f"фаза 2 — успешные чтения ({len(reads)})")
        for it in reads:
            self.success(it)
        print(f"фаза 3 — мутации ({len(writes)})")
        for it in writes:
            self.success(it)
        order = {"2": 0, "4": 1, "5": 2}
        for k in self.examples:
            self.examples[k].sort(key=lambda e: (order.get(str(e["code"])[0], 3), e["code"]))
        if only and os.path.exists(EXAMPLES):
            old = json.load(open(EXAMPLES, encoding="utf-8"))
            old.update(self.examples)
            self.examples = old
        # Список без успешного ответа — по итоговому набору (дозапись --only не затирает общую картину).
        success_labels = set(ROLE_TITLES.values()) | {"публичный запрос", "токен выбора членства"}
        self.no_success = []
        for name, exs in self.examples.items():
            main = [e for e in exs if e["name"].split(" — ", 1)[1] in success_labels]
            if main and not any(200 <= e["code"] < 300 for e in main):
                first = main[0]
                code = ""
                try:
                    code = json.loads(first["body"]).get("code", "")
                except (ValueError, AttributeError):
                    pass
                self.no_success.append(f"{name} → {first['code']} {code}".rstrip())
        with open(EXAMPLES, "w", encoding="utf-8") as f:
            json.dump(OrderedDict(sorted(self.examples.items())), f, ensure_ascii=False, indent=1)
            f.write("\n")
        self.write_environment_ids()
        print("коды ответов:", dict(sorted(self.stats.items())))
        print(f"примеров: {sum(len(v) for v in self.examples.values())} в {len(self.examples)} запросах -> {EXAMPLES}")
        print(f"без успешного ответа: {len(self.no_success)}; ошибок сервера: {len(self.server_errors)}")
        report = os.path.join(OUT_DIR, "examples_report.txt")
        with open(report, "w", encoding="utf-8") as f:
            f.write("Запросы, для которых успешный ответ на демо-данных не получен (фактический код):\n")
            f.write("\n".join(sorted(self.no_success)) + "\n")
            f.write("\nОшибки сервера (5xx), в примеры не включены:\n")
            f.write("\n".join(sorted(self.server_errors) or ["нет"]) + "\n")
        print(f"отчёт -> {report}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--base-url", default="http://127.0.0.1:8080")
    ap.add_argument("--only", help="регулярное выражение по имени запроса (дозапись в examples.json)")
    args = ap.parse_args()
    host = urllib.parse.urlparse(args.base_url).hostname
    if host not in ("127.0.0.1", "localhost"):
        raise SystemExit("запись разрешена только против локального стека")
    Recorder(args.base_url.rstrip("/")).run(args.only)


if __name__ == "__main__":
    main()
