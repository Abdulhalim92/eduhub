"""Сценарии коллекции: цепочки запросов в порядке работы с платформой.

Каждый шаг выполняется токеном своей роли и сохраняет идентификаторы созданных объектов в переменные
окружения scn*, следующие шаги берут их оттуда. Сценарии рассчитаны на запуск по порядку (01 → 08) на свежей
базе после сида; папку «00 · Подготовка» генератор собирает отдельно (generate.py, flows()).

Формат шага:
    name    — название в Postman;
    role    — ключ из roles.TOKEN_VARS или "public";
    method, path — путь с переменными {{...}};
    body    — тело (dict) или None;
    query   — query-параметры (dict);
    save    — {переменная: JS-выражение над ответом `b`};
    expect  — допустимые коды ответа (по умолчанию [200]);
    pre     — строки pre-request скрипта шага;
    desc    — пояснение: зачем шаг и что проверить.
"""
from __future__ import annotations

import json
import re
from collections import OrderedDict

from roles import ROLE_TITLES, TOKEN_VARS

GROUP_BODY = {"name": "Сценарий · группа {{$timestamp}}", "course": "Математика", "branch": "{{demoBranchName}}",
              "teacherId": "{{teacherStaffId}}", "roomId": "{{scnRoomId}}",
              "schedule": "{{scnSchedule}}", "startTime": "08:00", "durationMin": 60,
              "hwPoints": 10, "visitPoints": 10, "examDay": 1, "examPoints": 10, "capacity": 12, "price": 300,
              "startsAt": "{{today}}", "endsAt": "2027-06-30", "status": "active"}

PHONE_PRE = "pm.environment.set('{var}', '+99293' + String(Date.now()).slice(-7));"

SCENARIOS = [
    {
        "name": "01 · Платформа: подключение нового центра",
        "desc": "Заявка центра с сайта → SuperAdmin одобряет её и выдаёт логин владельца → центру выставляется счёт "
                "и пополняется баланс. Создаёт центр scnCenterId.",
        "steps": [
            {"name": "Заявка на подключение (сайт)", "role": "public", "method": "POST",
             "path": "/signup/connect-request",
             "pre": [PHONE_PRE.format(var="scnSignupPhone")],
             "body": {"centerName": "Центр «Сценарий {{$timestamp}}»", "city": "Душанбе", "direction": "Математика",
                      "ownerName": "Фаррух Назаров", "phone": "{{scnSignupPhone}}", "email": "owner@example.com",
                      "comment": "Хотим подключиться", "consent": True},
             "save": {"scnSignupNumber": "b.number"},
             "desc": "Публичный запрос без токена. В ответе — номер заявки (REQ-…)."},
            {"name": "Очередь заявок (SuperAdmin)", "role": "superadmin", "method": "GET",
             "path": "/signup/connect-requests",
             "save": {"scnSignupId": "(b.items || []).find(x => x.number === pm.environment.get('scnSignupNumber')).id"},
             "desc": "Находит заявку из предыдущего шага по номеру и сохраняет её id."},
            {"name": "Одобрить заявку: центр и логин владельца", "role": "superadmin", "method": "POST",
             "path": "/signup/connect-requests/{{scnSignupId}}/approve",
             "body": {"name": "Центр «Сценарий {{$timestamp}}»", "adminLogin": "owner_{{$timestamp}}"},
             "save": {"scnCenterId": "b.center.id"},
             "desc": "Создаёт центр и учётку владельца; временный пароль — в ответе (показывается один раз)."},
            {"name": "Карточка нового центра", "role": "superadmin", "method": "GET", "path": "/centers/{{scnCenterId}}"},
            {"name": "Пополнить баланс центра", "role": "superadmin", "method": "POST",
             "path": "/centers/{{scnCenterId}}/balance/top-up",
             "body": {"method": "Безнал (Р/С)", "reference": "PP-{{$timestamp}}", "receivedAmount": 5000,
                      "receivedOn": "{{today}}", "comment": "Предоплата за подключение", "confirmed": True},
             "desc": "Деньги — сомони с двумя знаками (BR-027). Пишется в журнал аудита."},
            {"name": "Сменить тариф с оплатой с баланса", "role": "superadmin", "method": "POST",
             "path": "/centers/{{scnCenterId}}/plan-change",
             "body": {"planId": "basic", "reason": "Центр выбрал платный тариф", "payFromBalance": True,
                      "deferPayment": False, "deferConfirmed": False, "acceptSuspension": False},
             "save": {"scnInvoiceId": "b.invoice.id"},
             "desc": "Новый центр подключается на бесплатном тарифе. Апгрейд выставляет счёт и сразу оплачивает его "
                     "с баланса (пополнен шагом выше); ответ — mode=paid и оплаченный счёт."},
            {"name": "Счёт: карточка", "role": "superadmin", "method": "GET", "path": "/billing/invoices/{{scnInvoiceId}}"},
        ],
    },
    {
        "name": "02 · Центр: настройка",
        "desc": "Владелец демо-центра ({{centerId}}) в филиале demoBranchId (там работают демо-администратор и кассир) заводит аудиторию, группу с демо-преподавателем, правило баллов, "
                "награду, скидку и схему зарплаты. Создаёт scnRoomId, scnGroupId, scnRewardId.",
        "steps": [
            {"name": "Аудитория в филиале", "role": "center_admin", "method": "POST", "path": "/centers/{{centerId}}/rooms",
             "body": {"branchId": "{{demoBranchId}}", "name": "Аудитория {{$timestamp}}", "capacity": 12},
             "save": {"scnRoomId": "b.id"}},
            {"name": "Группа с демо-преподавателем", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/groups",
             "pre": ["// набор дней, в который входит сегодняшний день (Asia/Dushanbe, UTC+5): урок начинается только по расписанию",
                     "const wd = new Date(Date.now() + 5 * 3600 * 1000).getUTCDay();",
                     "pm.environment.set('scnSchedule', wd === 0 || wd === 6 ? 'Сб, Вс' : 'Пн–Пт');"],
             "body": GROUP_BODY,
             "save": {"scnGroupId": "b.id"},
             "desc": "Дни занятий — готовый набор («Пн–Пт» или «Сб, Вс»), в который входит сегодняшний день, чтобы "
                     "урок можно было начать в сценарии 04. Преподаватель — demo_teacher (teacherStaffId)."},
            {"name": "Правило баллов", "role": "center_admin", "method": "POST", "path": "/centers/{{centerId}}/coin-rules",
             "body": {"name": "Отличная посещаемость", "scope": "group", "threshold": 80, "coin": 10, "active": True},
             "save": {"scnCoinRuleId": "b.id"}},
            {"name": "Награда в каталоге", "role": "center_admin", "method": "POST", "path": "/centers/{{centerId}}/rewards",
             "body": {"name": "Блокнот центра", "category": "Мерч", "price": 5, "status": "active",
                      "description": "Фирменный блокнот", "imageFileId": None, "remaining": 10, "unlimited": False},
             "save": {"scnRewardId": "b.id"}},
            {"name": "Правило скидки", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/discount-rules",
             "body": {"name": "Скидка 10%", "kind": "percent", "percent": 10, "amount": 0,
                      "validUntil": "2027-06-30T00:00:00+05:00"},
             "save": {"scnDiscountRuleId": "b.id"}},
            {"name": "Бюджет баллов группы", "role": "center_admin", "method": "PUT",
             "path": "/centers/{{centerId}}/groups/{{scnGroupId}}/point-budget", "body": {"period": "week", "amount": 100},
             "desc": "Без бюджета преподаватель не может начислять баллы группе."},
            {"name": "Схема зарплаты преподавателя группы", "role": "center_admin", "method": "PUT",
             "path": "/centers/{{centerId}}/salary/schemes",
             "body": {"teacherId": "{{teacherStaffId}}", "groupId": "{{scnGroupId}}", "type": "fixed", "rate": 1500,
                      "percent": 0, "lessonPrice": 0}},
        ],
    },
    {
        "name": "03 · Центр: ученики и начисления",
        "desc": "Лид → «связались» → новый ученик в группу; демо-ученик (вход по SMS) тоже добавляется в группу, "
                "чтобы кабинеты ученика и родителя видели данные сценария. В конце — начисления месяца.",
        "steps": [
            {"name": "Лид: заявка на пробный урок", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/leads", "pre": [PHONE_PRE.format(var="scnLeadPhone")],
             "body": {"name": "Самира Каримова", "parentName": "Дилноза Каримова", "phone": "{{scnLeadPhone}}",
                      "groupId": "{{scnGroupId}}", "source": "call", "note": "Звонок"},
             "save": {"scnLeadId": "b.id"},
             "desc": "Без даты пробного урока лид создаётся в статусе «Новый»; с trialDate — сразу «Записан на пробный»."},
            {"name": "Лид: связались", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/leads/{{scnLeadId}}/contact", "body": {}},
            {"name": "Лид: записан на пробный", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/leads/{{scnLeadId}}/trial",
             "body": {"groupId": "{{scnGroupId}}", "trialDate": "{{today}}"}},
            {"name": "Лид: пришёл на пробный", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/leads/{{scnLeadId}}/came", "body": {}},
            {"name": "Лид: зачислить", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/leads/{{scnLeadId}}/enroll", "body": {},
             "save": {"scnLeadStudentId": "b.studentId"},
             "desc": "Создаёт ученика и аккаунт родителя по телефону лида (CTR-CRM-010). Воронка: новый → связались → "
                     "записан на пробный → пришёл → зачислен (отказ — action decline с причиной)."},
            {"name": "Новый ученик в группу", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/students", "pre": [PHONE_PRE.format(var="scnStudentPhone")],
             "body": {"name": "Самира Каримова", "phone": "{{scnStudentPhone}}", "login": "student_{{$timestamp}}",
                      "groupId": "{{scnGroupId}}", "birthDate": "2012-05-14"},
             "save": {"scnStudentId": "b.student.id"},
             "desc": "Прямое добавление ученика без воронки лидов."},
            {"name": "Демо-ученик в группу сценария", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/groups/{{scnGroupId}}/students", "body": {"studentId": "{{studentId}}"},
             "desc": "Демо-ученик входит по SMS (папка 00): его кабинет используется в сценарии 05."},
            {"name": "Состав группы", "role": "center_admin", "method": "GET",
             "path": "/centers/{{centerId}}/groups/{{scnGroupId}}"},
            {"name": "Начисления за месяц", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/charges/generate", "body": {"period": "{{period}}"},
             "desc": "Создаёт начисления месяца ученикам групп (повтор не дублирует)."},
        ],
    },
    {
        "name": "04 · Преподаватель: урок",
        "desc": "demo_teacher начинает сегодняшний урок группы сценария, отмечает учеников, пишет тему, начисляет "
                "баллы, публикует историю, задаёт ДЗ и тест, заканчивает урок. Отметки — только в окне урока (BR-046).",
        "steps": [
            {"name": "Мои группы", "role": "teacher", "method": "GET", "path": "/me/teacher/groups"},
            {"name": "Начать урок", "role": "teacher", "method": "POST",
             "path": "/me/teacher/groups/{{scnGroupId}}/lessons/start", "body": {"date": "{{today}}"},
             "save": {"scnLessonId": "b.id"}},
            {"name": "Отметки посещаемости", "role": "teacher", "method": "PUT",
             "path": "/me/teacher/lessons/{{scnLessonId}}/attendance",
             "body": {"entries": [{"studentId": "{{studentId}}", "status": "present", "tags": "Активен на уроке",
                                   "comment": "Хорошо решал задачи у доски"},
                                  {"studentId": "{{scnStudentId}}", "status": "present"}]}},
            {"name": "Тема урока", "role": "teacher", "method": "PUT", "path": "/me/teacher/lessons/{{scnLessonId}}/topic",
             "body": {"topic": "Дроби: сложение и вычитание", "courseItemId": None}},
            {"name": "Баллы ученику", "role": "teacher", "method": "POST",
             "path": "/me/teacher/groups/{{scnGroupId}}/points",
             "body": {"studentId": "{{studentId}}", "amount": 10, "reason": "Активность на уроке",
                      "lessonId": "{{scnLessonId}}"}},
            {"name": "История урока", "role": "teacher", "method": "PUT", "path": "/me/teacher/lessons/{{scnLessonId}}/story",
             "body": {"text": "Сегодня разобрали сложение дробей и решили задачи у доски."},
             "save": {"scnStoryId": "b.id"}},
            {"name": "Домашнее задание", "role": "teacher", "method": "POST",
             "path": "/me/teacher/groups/{{scnGroupId}}/homeworks",
             "body": {"title": "Дроби: упражнения 1–5", "body": "Решить упражнения 1–5 со с. 42", "mode": "online",
                      "deadline": "2027-06-01T18:00:00+05:00", "lessonId": "{{scnLessonId}}", "acceptLate": True},
             "save": {"scnHomeworkId": "b.id"}},
            {"name": "Тест", "role": "teacher", "method": "POST", "path": "/me/teacher/tests",
             "body": {"groupId": "{{scnGroupId}}", "lessonId": "{{scnLessonId}}", "title": "Дроби: проверка",
                      "isExam": False, "deadline": "2027-06-01T18:00:00+05:00",
                      "questions": [{"type": "single", "text": "1/2 + 1/4 = ?", "options": ["2/6", "3/4"],
                                     "correct": 1}]},
             "save": {"scnTestId": "b.id"}},
            {"name": "Закончить урок", "role": "teacher", "method": "POST",
             "path": "/me/teacher/lessons/{{scnLessonId}}/finish"},
        ],
    },
    {
        "name": "05 · Ученик: кабинет",
        "desc": "Демо-ученик (вход по SMS в папке 00) видит расписание, сдаёт ДЗ и тест сценария 04, реагирует на "
                "историю урока, обменивает баллы на награду (два заказа: один выдаётся в 07, второй отменяется в 08).",
        "steps": [
            {"name": "Расписание", "role": "student", "method": "GET", "path": "/me/schedule",
             "query": {"from": "{{today}}", "to": "{{today}}"}},
            {"name": "Домашние задания", "role": "student", "method": "GET", "path": "/me/homeworks"},
            {"name": "Сдать ДЗ", "role": "student", "method": "POST", "path": "/me/homeworks/{{scnHomeworkId}}/submit",
             "body": {"text": "Решения упражнений 1–5", "fileIds": []}},
            {"name": "Тест: вопросы", "role": "student", "method": "GET", "path": "/me/tests/{{scnTestId}}"},
            {"name": "Тест: ответы", "role": "student", "method": "POST", "path": "/me/tests/{{scnTestId}}/submit",
             "body": {"answers": [1]}},
            {"name": "Реакция на историю урока", "role": "student", "method": "PUT",
             "path": "/me/stories/{{scnStoryId}}/reaction", "body": {"reaction": "like"}},
            {"name": "Баллы и история", "role": "student", "method": "GET", "path": "/me/points"},
            {"name": "Обменять баллы на награду (заказ 1)", "role": "student", "method": "POST",
             "path": "/me/rewards/{{scnRewardId}}/redeem", "save": {"scnRewardOrderId": "b.id"}},
            {"name": "Обменять баллы на награду (заказ 2)", "role": "student", "method": "POST",
             "path": "/me/rewards/{{scnRewardId}}/redeem", "save": {"scnRewardOrder2Id": "b.id"}},
            {"name": "Оценка урока", "role": "student", "method": "POST", "path": "/me/ratings",
             "body": {"objectKind": "lesson", "objectId": "{{scnLessonId}}", "stars": 5, "comment": "Понятно объяснили"}},
        ],
    },
    {
        "name": "06 · Родитель: кабинет",
        "desc": "Демо-родитель (вход по SMS в папке 00) смотрит детей и финансы и подаёт заявку о переводе за месяц "
                "по группе сценария; заявку подтверждает кассир в 07.",
        "steps": [
            {"name": "Мои дети", "role": "parent", "method": "GET", "path": "/me/children"},
            {"name": "Финансы ребёнка", "role": "parent", "method": "GET", "path": "/me/children/{{childId}}/finance"},
            {"name": "Начисления ребёнка", "role": "parent", "method": "GET", "path": "/me/children/{{childId}}/charges"},
            {"name": "Заявка о переводе", "role": "parent", "method": "POST",
             "path": "/me/children/{{childId}}/transfer-requests",
             "body": {"groupId": "{{scnGroupId}}", "period": "{{period}}", "amount": 100, "txNo": "SCN-{{$timestamp}}",
                      "cardLast4": "4417", "transferredOn": "{{today}}", "screenshotFileId": None},
             "save": {"scnTransferId": "b.id"}},
            {"name": "Оценка урока родителем", "role": "parent", "method": "POST",
             "path": "/me/children/{{childId}}/ratings",
             "body": {"objectKind": "lesson", "objectId": "{{scnLessonId}}", "stars": 4, "comment": "Ребёнку понравилось"}},
        ],
    },
    {
        "name": "07 · Деньги центра",
        "desc": "Кассир открывает смену, принимает оплату нового ученика, подтверждает заявку родителя о переводе и "
                "закрывает смену; владелец проводит расход, начисление и выплату зарплаты, выдаёт награду.",
        "steps": [
            {"name": "Открыть кассовую смену", "role": "cashier", "method": "POST",
             "path": "/centers/{{centerId}}/cash/shifts", "body": {}, "save": {"scnShiftId": "b.id"}},
            {"name": "Оплата наличными", "role": "cashier", "method": "POST", "path": "/centers/{{centerId}}/payments",
             "body": {"studentId": "{{scnStudentId}}", "groupId": "{{scnGroupId}}", "purpose": "Оплата за месяц",
                      "amount": 300, "method": "cash", "lessons": 0, "discountCoin": 0, "period": "{{period}}"},
             "save": {"scnPaymentId": "b.id"}},
            {"name": "Подтвердить заявку о переводе", "role": "cashier", "method": "POST",
             "path": "/centers/{{centerId}}/transfer-requests/{{scnTransferId}}/confirm"},
            {"name": "Закрыть смену", "role": "cashier", "method": "POST",
             "path": "/centers/{{centerId}}/cash/shifts/{{scnShiftId}}/close", "body": {}},
            {"name": "Расход центра", "role": "center_admin", "method": "POST", "path": "/centers/{{centerId}}/expenses",
             "body": {"category": "Канцелярия", "amount": 120.5, "note": "Маркеры и бумага", "spentOn": "{{today}}"},
             "save": {"scnExpenseId": "b.id"}},
            {"name": "Премия преподавателю", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/salary/entries",
             "body": {"teacherId": "{{teacherStaffId}}", "kind": "bonus", "amount": 200, "period": "{{period}}",
                      "reason": "Открытый урок"}},
            {"name": "Выплата зарплаты", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/salary/payouts",
             "body": {"teacherId": "{{teacherStaffId}}", "period": "{{period}}", "amount": 200, "method": "cash",
                      "txNo": "", "receiptNote": "Выдано наличными", "proofFileId": None}},
            {"name": "Выдать награду (заказ 1)", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/reward-orders/{{scnRewardOrderId}}/issue"},
        ],
    },
    {
        "name": "08 · Отмены и удаления",
        "desc": "Отмена и удаление только объектов, созданных в 01–07: отмена второго заказа награды с возвратом баллов, "
                "снятие реакции, исключение нового ученика из группы, архивация группы, блокировка центра из сценария 01.",
        "steps": [
            {"name": "Отменить заказ награды (заказ 2)", "role": "center_admin", "method": "POST",
             "path": "/centers/{{centerId}}/reward-orders/{{scnRewardOrder2Id}}/cancel",
             "body": {"reason": "Ученик передумал"}},
            {"name": "Снять реакцию с истории", "role": "student", "method": "DELETE",
             "path": "/me/stories/{{scnStoryId}}/reaction"},
            {"name": "Исключить нового ученика из группы", "role": "center_admin", "method": "DELETE",
             "path": "/centers/{{centerId}}/groups/{{scnGroupId}}/students/{{scnStudentId}}"},
            {"name": "Архивировать группу сценария", "role": "center_admin", "method": "PATCH",
             "path": "/centers/{{centerId}}/groups/{{scnGroupId}}", "body": {**GROUP_BODY, "status": "archived"},
             "desc": "PATCH принимает группу целиком. Архив освобождает время преподавателя: повторный прогон сценариев "
                     "создаст новую группу в тот же час."},
            {"name": "Заблокировать центр сценария 01", "role": "superadmin", "method": "POST",
             "path": "/centers/{{scnCenterId}}/status", "body": {"status": "blocked", "reason": "Тестовый центр"}},
        ],
    },
]

# Переменные окружения, которые заполняют сценарии (генератор добавляет их в описание; окружение — пустыми).
SCENARIO_VARS = sorted({v for sc in SCENARIOS for st in sc["steps"] for v in st.get("save", {})}
                       | {"scnSignupPhone", "scnLeadPhone", "scnStudentPhone", "scnSchedule"})


def _url(path: str, query: dict | None):
    segs = path.strip("/").split("/")
    url = OrderedDict([("raw", "{{baseUrl}}" + path), ("host", ["{{baseUrl}}"]), ("path", segs)])
    if query:
        url["query"] = [{"key": k, "value": v} for k, v in query.items()]
        url["raw"] += "?" + "&".join(f"{k}={v}" for k, v in query.items())
    return url


def _test_script(step) -> list[str]:
    expect = step.get("expect", [200, 201, 204])
    lines = [
        f"pm.test('Код ответа {'/'.join(map(str, expect))}', () => pm.expect(pm.response.code).to.be.oneOf({expect}));",
    ]
    if step.get("save"):
        lines += ["let b = {}; try { b = pm.response.json() || {}; } catch (e) { b = {}; }",
                  "if (pm.response.code < 300) {"]
        for var, expr in step["save"].items():
            lines += [
                f"    try {{ const v = {expr}; pm.environment.set('{var}', String(v));",
                f"          pm.test('Сохранено {var}', () => pm.expect(v).to.not.be.undefined); }}",
                f"    catch (e) {{ pm.test('Сохранено {var}', () => {{ throw e; }}); }}",
            ]
        lines += ["}"]
    return lines


def _description(step) -> str:
    who = "без токена" if step["role"] == "public" else f"{ROLE_TITLES[step['role']]} (`{{{{{TOKEN_VARS[step['role']]}}}}}`)"
    parts = [f"Выполняется как: {who}."]
    if step.get("desc"):
        parts.append(step["desc"])
    if step.get("save"):
        parts.append("Сохраняет: " + ", ".join(f"`{v}`" for v in step["save"]) + ".")
    return " ".join(parts)


def scenario_item(step):
    req = OrderedDict([("method", step["method"]), ("header", [{"key": "Content-Type", "value": "application/json"}]),
                       ("url", _url(step["path"], step.get("query")))])
    if step["role"] == "public":
        req["auth"] = {"type": "noauth"}
    else:
        req["auth"] = {"type": "bearer", "bearer": [{"key": "token", "value": "{{" + TOKEN_VARS[step["role"]] + "}}",
                                                     "type": "string"}]}
    if step.get("body") is not None:
        raw = json.dumps(step["body"], ensure_ascii=False, indent=2)
        raw = re.sub(r'"(\{\{(?:\w+Id)\}\})"', r"\1", raw)  # идентификаторы — числами
        req["body"] = {"mode": "raw", "raw": raw, "options": {"raw": {"language": "json"}}}
    req["description"] = _description(step)
    events = [{"listen": "test", "script": {"type": "text/javascript", "exec": _test_script(step)}}]
    if step.get("pre"):
        events.insert(0, {"listen": "prerequest", "script": {"type": "text/javascript", "exec": step["pre"]}})
    return OrderedDict([("name", step["name"]), ("request", req), ("response", []), ("event", events)])


def scenario_folders():
    out = []
    for sc in SCENARIOS:
        items = []
        for i, st in enumerate(sc["steps"], 1):
            it = scenario_item(st)
            it["name"] = f"{i:02d}. {st['name']}"
            items.append(it)
        out.append(OrderedDict([("name", sc["name"]), ("description", sc["desc"]), ("item", items)]))
    return out
