# 50. API

Контракт API определяется требованиями спецификации (`docs/spec/src/`), а не интерфейсами клиентов. Файл описывает фактический API бэкенда (`backend/`) и синхронизирован с кодом:

- раздел «Реестр маршрутов» — полный список реализованных маршрутов с правами доступа; он генерируется из исходников (`python3 docs/postman/generate.py`) и вручную не правится;
- разделы с описаниями методов поясняют правила и поля; пути в них — фактические. Метод из требований, которого в коде нет, помечен **«Не реализовано»**;
- сверка документа с кодом — `python3 docs/postman/check_api_sync.py` (расхождений по реализованным маршрутам быть не должно).

Расхождение между кодом и требованием решается правкой спецификации (`Q-…`), а не молча в коде. Описание для клиентов — Postman-коллекция `docs/postman/` (OpenAPI не ведётся).

## Соглашения

| Тема | Правило |
|:--|:--|
| Базовый путь | Маршруты сервера — от корня (`/centers/…`, `/me/…`), без версии в пути. Веб-клиенты обращаются через прокси `/api/` (nginx и Vite снимают префикс) |
| Формат | JSON, UTF-8, ключи `camelCase`, даты и время ISO 8601 UTC, календарные даты `ГГГГ-ММ-ДД`, период месяца `ГГГГ-ММ` |
| Деньги | Сомони (1 сомони = 100 дирамов) с точностью до дирама, не более двух знаков после запятой; доли дирама при процентах округляются по математическим правилам (0,005 → 0,01) (`BR-027`). В ответах сумма — число с двумя знаками (`900.00`, `297.50`); в запросах принимается число или строка (`52`, `52.5`, `"52.50"`), больше двух знаков — `400 VALIDATION`. В базе — `NUMERIC(14,2)`. Допущение: веб-кабинеты (`frontend/`, `webapp/`) пока показывают и вводят только целые сомони |
| Аутентификация | `Authorization: Bearer <access>`. Публичные: `POST /auth/login`, `/auth/staff/*`, `/auth/otp/*`, `/auth/refresh`, `/auth/logout`, `/catalog/*` (кроме управления лидами), `/signup/connect-requests` (создание), вебхуки `/acquiring/webhooks/*` и Telegram, `/health`. Токен выбора членства принимается только `POST /auth/membership` |
| Центр | Маршруты кабинета центра — `/centers/{id}/…`; для ролей центра идентификатор обязан совпасть с центром токена. Маршруты `/me/…` берут центр, ученика, родителя и сотрудника только из токена |
| Идемпотентность | Заголовок `Idempotency-Key` принимают денежные мутации (оплата баллами, начисление баллов, платежи, пополнение и сторно баланса, смена тарифа, SMS, вебхук эквайринга). Допущение: ключ необязателен, тело повтора не сравнивается |
| Списки | Пагинация `page`, `pageSize` и итог `total` есть у списков центров, учеников и пользователей центра, заявок на подключение, SMS-продаж и журнала аудита; остальные списки отдаются целиком. Фильтры — в query |
| Ошибки | Единый формат ниже |
| Язык | Заголовок `Accept-Language: ru|tg` разрешён (CORS) и учитывается вместе с языком профиля |
| Корреляция | Заголовок `X-Request-Id` принимается (или создаётся сервером), возвращается в ответе и попадает в логи |
| Ограничение частоты | Публичные маршруты — 60 запросов в минуту с IP, вебхук эквайринга — 300, Telegram — 120; превышение — `429 LOCKED` |

## Формат ошибки

Тело ответа с ошибкой:

```json
{
  "code": "VALIDATION",
  "message": "Проверьте данные центра",
  "fields": { "phone": "Телефон: +992 и 9 цифр" }
}
```

`fields` — только для ошибок по полям; ключ равен имени поля запроса. Идентификатор запроса — в заголовке `X-Request-Id`.

| Код | HTTP | Когда |
|:--|:--|:--|
| `VALIDATION` | 400 | Поле не прошло проверку (поле в `fields`) |
| `UNAUTHORIZED` | 401 | Нет токена, токен истёк, неверный тип токена, отозванный refresh-токен, неверный логин или пароль |
| `FORBIDDEN` | 403 | Роль не даёт права, центр заблокирован или в режиме «только чтение», сотрудник приостановлен или уволен |
| `NOT_FOUND` | 404 | Нет объекта или он принадлежит другому центру либо другому преподавателю (без раскрытия) |
| `CONFLICT` | 409 | Нарушено бизнес-правило: неверный статус, занятое значение, повтор с ключом идемпотентности, который ещё выполняется |
| `LIMIT_EXCEEDED` | 409 | Превышен лимит тарифа: загрузка файла при занятом объёме хранилища сверх лимита (`BR-044`) или сверх квоты центра |
| `POINTS_INSUFFICIENT` | 409 | Не хватает активных баллов (`BR-030`) |
| `TX_DUPLICATE` | 409 | Номер транзакции перевода уже использован в центре (`BR-033`) |
| `SELF_RECONCILE` | 409 | Попытка сверить свой платёж без подтверждения (`BR-040`) |
| `LOCKED` | 429 | Вход заблокирован после пяти неудач подряд или превышен лимит частоты |
| `INTERNAL` | 500 | Внутренняя ошибка без деталей |

Не реализовано: `IDEMPOTENCY_MISMATCH` (повтор ключа с другим телом).

## Методы платформы и центра по требованиям

Источник — требования `PLT-…` и `CTR-…` спецификации. Полный список путей — в «Реестре маршрутов».

| Модуль | Методы (REST) |
|:--|:--|
| `tenancy`, `analytics` | `GET /centers`, `POST /centers`, `GET /centers/{id}`, `GET /centers/activity`, `GET /centers/expiring`, `GET /centers/churn`, `GET /centers/name-available`, `GET /centers/{id}/profile`, `GET /centers/{id}/people`, `PUT /centers/{id}/manager`, `POST /centers/{id}/contact`, `POST /centers/remind`, `GET /dictionaries`. Не реализовано: `GET /platform/attention` (сводка «Требует внимания» собирается клиентом из очередей), `GET /global-ids/lookup` |
| `tenancy.center` | `GET /centers/{id}` (SuperAdmin) — один центр в том же виде, что элемент `items` в `GET /centers` (`CenterDto`, те же вычисляемые поля: риск оттока, состояние подписки, смена тарифа, остаток SMS); нет центра — `404 NOT_FOUND`, нечисловой `id` — `400 VALIDATION` (`PLT-CTR-010`) |
| `tenancy.connect` | `POST /centers`: занятое название — `400 VALIDATION` с `fields.name` (в том числе при одновременной отправке одинаковых названий), ошибки логина администратора — `400 VALIDATION` с `fields.adminLogin`; ключ в `fields` совпадает с именем поля запроса. Телефон владельца принимается с пробелами, скобками, дефисами, с кодом `+992`, `992` или без кода; номер — код 992 и 9 цифр, хранится в виде `+992 XX XXX XX XX`; иной номер — `400 VALIDATION` с `fields.phone`. То же действует при создании центра из одобренной заявки на подключение |
| `plans.change` | `POST /centers/{id}/plan-change`: поле `acceptSuspension` (необязательное, по умолчанию «не подтверждено»). Если центр не вмещается в выбранный тариф (сотрудники, филиалы или хранилище) и подтверждения нет — `VALIDATION` с `fields.plan`. С подтверждением смена принимается при любом способе оплаты (счёт, баланс, отсрочка, бесплатный тариф); флаг сохраняется в счёте, проверка вместимости при его оплате не выполняется. Когда тариф вступает в силу (оплата счёта, сразу для бесплатного тарифа и отсрочки, понижение в конце периода, откат отсрочки), в той же транзакции применяется `BR-044`: сверх лимита приостанавливается, при большем лимите восстанавливается. Аудит смены тарифа содержит `acceptSuspension`. Допущение: открытый счёт смены тарифа, созданный без флага, при невмещении по-прежнему отклоняется `CONFLICT` |
| `plans` | `GET /plans`, `POST /plans`, `PATCH /plans/{id}`, `GET /plans/near-limit`, `GET /centers/{id}/plan-change`, `POST /centers/{id}/plan-change`, `POST /centers/offers` |
| `billing`, `balance` | `GET /billing/invoices`, `GET /billing/invoices/{id}`, `POST /billing/invoices/remind`, `POST /billing/invoices/{id}/pay-from-balance`, `POST /billing/invoices/{id}/confirm`, `POST /billing/invoices/{id}/cancel`, `POST /billing/invoices/{id}/pay-online`, `GET /billing/topup-requests`, `POST /billing/topup-requests/{id}/resolve`, `GET /centers/{id}/finance`, `POST /centers/{id}/balance/top-up`, `PUT /centers/{id}/overdraft`, `GET /centers/{id}/settlement` (раздел «Баланс и счета» кабинета центра). Онлайн-оплата счетов закрывается вызовом `pay-online`; вебхука биллинга нет |
| `sms` | `GET /sms/packages`, `PUT /sms/packages/{id}`, `GET /sms/sales`, `POST /sms/sales` |
| `marketplace` | Курсы платформы и центров: `/marketplace/courses` и вложенные маршруты (цена, публикация, снятие, выдача доступа, покупатели), `/marketplace/requests`, `/marketplace/access/{id}/revoke`, `/courses/{id}` и вложенные модули и материалы, `/centers/{id}/courses`, `/centers/{id}/courses/catalog`, `/centers/{id}/course-requests` — точные пути в реестре |
| `moderation` | `GET /moderation`, `POST /moderation/{id}/decision`, `POST /moderation/{id}/requeue`, `GET/POST /centers/{id}/branches`, `PUT /centers/{id}/branches/{bid}`, `GET /geocode` |
| `audit`, `support` | `GET /audit`, `POST /audit/verify` (проверка цепочки хэшей), `POST /support/sessions`. Не реализовано: `DELETE /support/sessions/{id}` |
| `identity` | `POST /auth/login`, `POST /auth/password`, `POST /auth/refresh`, `POST /auth/logout`, `POST /centers/{id}/admin-access`, `POST /centers/{id}/access` |
| `identity.logout` | `POST /auth/logout {refreshToken}` (публичный, с ограничением частоты, как `/auth/refresh`): отзывает refresh-токен, ответ `204` и для уже отозванного, истёкшего или неверного токена (ответ не раскрывает валидность); первый отзыв пишет аудит `auth.logout` без токена. `POST /auth/refresh` с отозванным токеном — `401 UNAUTHORIZED`; отзыв проверяется и для веб-входа, и для входа по SMS-коду. У каждого токена уникальный идентификатор `jti` и тип в claim `typ`. Защищённые маршруты принимают в `Authorization: Bearer` только access-токен; токен выбора членства после входа по SMS-коду принимается только маршрутом `POST /auth/membership {tenantId, role}`; refresh-токен передаётся только в теле `POST /auth/refresh` и `POST /auth/logout`. Токен другого типа — `401 UNAUTHORIZED`. Допущение: токены, выпущенные до появления `typ`, обмениваются до истечения срока и отозвать их нельзя; ротация refresh-токена при обмене не выполняется |
| `people`, `learning`, `points` | `GET /centers/{id}/dashboard`, `GET /centers/{id}/schedule`, `GET /centers/{id}/users`, `POST /centers/{id}/students`, `PATCH /centers/{id}/students/{sid}/status`, `GET/POST /centers/{id}/groups` и состав, `GET/POST /centers/{id}/coin-rules` (автоправила баллов), `GET /centers/{id}/analytics`, `POST /centers/{id}/students/{sid}/coin`, `GET/POST /centers/{id}/staff` |
| `files` (ADR 0019) | `POST /centers/{id}/files` (запрос загрузки), `POST /centers/{id}/files/{fid}/confirm` (подтверждение), `GET /centers/{id}/files/{fid}/download`, `GET /centers/{id}/files` (список с `usedBytes`/`limitGb`), `DELETE /centers/{id}/files/{fid}` (удаление: освобождает квоту, пишет аудит `file.deleted`) |

## Методы кабинета центра, Web-приложения и платформы (спецификация 2.4 и позже)

Маршруты кабинета центра — с префиксом `/centers/{id}`; маршруты Web-приложения — `/me/…`.

### Вход

| Метод | REST | Требование |
|:--|:--|:--|
| `auth.otpRequest` | `POST /auth/otp/request` | `SYS-ACC-030` |
| `auth.otpVerify` | `POST /auth/otp/verify`: одно членство — `{session: {token, refreshToken, …}}`; несколько — `{selectToken, memberships}` | `SYS-ACC-030` |
| `auth.refresh` / `auth.logout` | `POST /auth/refresh` · `POST /auth/logout` | `SYS-ACC-030` |
| `auth.selectMembership` | `POST /auth/membership {tenantId, role}` (токен выбора членства) | `BR-035` |
| `auth.sessions` | **Не реализовано:** список и отзыв своих сессий (`GET /auth/sessions`, `DELETE /auth/sessions/{id}`) | `Q-023` |
| `people.changePhone` | **Не реализовано:** смена телефона ученика с причиной | `BR-036` |

### Начисления и платежи

| Метод | REST | Примечание |
|:--|:--|:--|
| `finance.charges.list` | `GET /centers/{id}/charges?studentId=&groupId=&period=&status=` | Фильтры |
| `finance.charges.create` | `POST /centers/{id}/charges {studentId, groupId, period, amount}` · `POST /centers/{id}/charges/generate` (начисления за месяц по ученикам с группой и ценой) | `CTR-FIN-050` |
| `finance.charges.adjust` | `PATCH /centers/{id}/charges/{cid}` (ручная корректировка суммы с причиной) | `BR-032` |
| `finance.payments.record` | `POST /centers/{id}/payments` | `Idempotency-Key`; связка, месяц, сумма, способ (`cash`, `pos`, `card`, `p2p`, `acq`, `points`), p2p-поля |
| `finance.payments.list` | `GET /centers/{id}/payments?status=&method=&from=&to=` | Сверка и отчёты |
| `finance.payments.reconcile` | `POST /centers/{id}/payments/{pid}/reconcile {selfConfirm?}` | Свой платёж только с `selfConfirm`, отметка `selfReconciled` (`BR-040`) |
| `finance.refunds` | `POST /centers/{id}/payments/{pid}/refund {reason}` | Возврат с обязательной причиной (`CTR-FIN-090`, `BR-031`) |
| `finance.shifts` | `POST /centers/{id}/cash/shifts` · `GET /centers/{id}/cash/shifts/current` · `GET /centers/{id}/cash/shifts/{sid}` · `POST /centers/{id}/cash/shifts/{sid}/close` | Кассовая смена; нет открытой смены — `current` отдаёт `null` |
| `finance.cash.settings` | `GET/PUT /centers/{id}/cash/settings` | Курс баллов, максимум скидки баллами, срок жизни баллов, порог крупного сторно |
| `finance.acquiring` | `GET/POST /centers/{id}/acquiring/connections` · `GET /centers/{id}/acquiring/unmatched` · `POST /acquiring/webhooks/{conn}` (публичный, подпись, дедупликация по событию) | `INT-ACQ-010` |
| `finance.debts` | `GET /centers/{id}/reports/debtors` · `POST /centers/{id}/students/{sid}/transfer-debt` | Должники и перенос долга |
| `finance.receipts.get` | **Не реализовано:** квитанция платежа (PDF) | `SYS-DOC-010` |
| `finance.balance` | **Не реализовано отдельным маршрутом:** финансы ученика для кабинета центра; ученику и родителю — `GET /me/finance`, `GET /me/children/{sid}/finance` | |

### Баллы, расходы, зарплата

| Метод | REST |
|:--|:--|
| `points.grant` | `POST /centers/{id}/groups/{gid}/points` (администратор) и `POST /me/teacher/groups/{id}/points` (преподаватель) — в пределах бюджета группы; ручное начисление ученику — `POST /centers/{id}/students/{sid}/coin` |
| `points.spend` | `POST /centers/{id}/points/pay` (касса), `POST /me/charges/pay-points` (ученик) и `POST /me/children/{id}/pay-points` (родитель): повтор с тем же `Idempotency-Key` возвращает прежний платёж и не списывает баллы второй раз; одновременный повтор, пока первый запрос выполняется, — `409 CONFLICT`. Ключ уникален в пределах центра и ученика. Баллы списываются только из неистёкших лотов в порядке срока (`BR-030`): истёкший остаток не тратится, даже если задача сгорания его ещё не обработала; при нехватке активных баллов — `POINTS_INSUFFICIENT`. Допущение: в текущей реализации ключ необязателен (без него запрос выполняется без защиты от повтора) и тело повтора не сравнивается |
| `points.burn` | `POST /centers/{id}/points/burn` — сгорание просроченных лотов центра (также выполняется воркером) |
| `points.settings` | Курс обмена и срок жизни баллов — в настройках кассы `GET/PUT /centers/{id}/cash/settings` |
| `expenses` | `GET /centers/{id}/expenses` · `POST /centers/{id}/expenses` · `POST /centers/{id}/expenses/{eid}/reverse` (сторно с причиной); повторяющиеся — `GET/POST /centers/{id}/expenses/recurring`, `POST /centers/{id}/expenses/recurring/{rid}/disable`, `POST /centers/{id}/expenses/recurring/run`. Не реализовано: справочник категорий расходов (категория — свободный текст) |
| `reports.profit` | `GET /centers/{id}/reports/profit?from=&to=`. Не реализовано: отдельный отчёт по платежам владельцу |
| `salary` (`CTR-PAY-030`) | `GET/PUT /centers/{id}/salary/schemes` · `GET /centers/{id}/salary/accruals?teacherId=&from=&to=` · `POST /centers/{id}/salary/entries {teacherId, kind, amount, period, reason}` (аванс/штраф/премия, причина обязательна) · `GET /centers/{id}/salary/entries` · `POST /centers/{id}/salary/payouts {teacherId, period}` (отметка выплаты, итог в расходы) · `GET /centers/{id}/salary/payouts`. Фильтр `teacherId`: не задан — все преподаватели, задан — только он, некорректное значение — `400 VALIDATION`. Границы месяца для начислений — по Asia/Dushanbe |
| `salary.payouts.teacher` (`CTR-PAY-030`) | Свои выплаты преподавателя — `GET /me/teacher/salary/payouts` (см. «Преподаватель»). Поля способа получения (`channel`) и реквизитов (`requisites`) не реализованы, состав полей не утверждён: `Q-044` |
| `discounts` | `GET/POST /centers/{id}/discount-rules`, `POST /centers/{id}/discount-rules/{rid}/archive`, `GET/POST /centers/{id}/students/{sid}/discounts {ruleId, reason}`, `POST /centers/{id}/students/{sid}/family-discounts`, `POST /centers/{id}/discount-assignments/{aid}/revoke` (`CTR-FIN-100`, `BR-037`) |

### Обучение

| Метод | REST |
|:--|:--|
| `learning.lessons` | Занятия групп: `GET/POST /centers/{id}/groups/{gid}/lessons`, `GET /centers/{id}/lessons/{lid}` (журнал центра только для чтения, `BR-046`), `POST /centers/{id}/lessons/{lid}/substitute` (замена), смены преподавателя `POST /centers/{id}/shifts/start`, `POST /centers/{id}/shifts/{sid}/end`. «Начать урок» и проведение занятия — только у преподавателя: `POST /me/teacher/lessons/{id}/start`, `/finish`; маршрутов проведения и отметок в кабинете центра нет. В `LessonDTO` (везде, где он возвращается) поля `editable` (принимает ли журнал отметки сейчас) и `editableUntil` (время или `null`): не начато — `false`/`null`; начато и не закончено — `true`/`null`; закончено — `true` до `conductedAt + 1 час` (на момент `editableUntil` уже `false`), `editableUntil = conductedAt + 1 час` |
| `learning.tests` | `POST /centers/{id}/tests`, `GET /centers/{id}/tests/{tid}`, `POST /centers/{id}/tests/{tid}/submit`; группа и занятие теста должны принадлежать центру, иначе `404` |
| `learning.schedule.exception` | **Не реализовано:** исключения расписания (перенос, замена на период, каникулы) |
| `learning.groups.course` | **Не реализовано:** прикрепление курса к группе (`PUT/DELETE /centers/{id}/groups/{groupId}/course`, `LRN-TCH-030`, `CTR-GRP-010`, `BR-042`, `BR-043`) |
| `learning.courses.teacher` | **Не реализовано:** личные курсы преподавателя («Мои курсы», `LRN-TCH-030`, `PLT-MKT-100`, `BR-042`) |
| `learning.courses.permissions` | **Не реализовано:** разрешения преподавателям на курсы каталога центра (`BR-043`) |
| `learning.rooms` | **Не реализовано:** справочник аудиторий |
| `learning.homework` | **Не реализовано:** домашние задания как отдельная сущность |
| `leads` | `GET /centers/{id}/leads`, `POST /centers/{id}/leads/{lid}/{action}` (смена этапа воронки: `contacted`, `trial`, `enrolled`, `lost`); публичная заявка из каталога — `POST /catalog/leads` (`CTR-CRM-010`, `LRN-CAT-010`) |
| `settings` | `GET /settings`, `PUT /settings/{key}` — настройки платформы (SuperAdmin, «было → стало» в аудите); настройки кассы центра — `/centers/{id}/cash/settings` |
| `ownership` | **Не реализовано:** передача владения центром (`BR-039`) |

### Штат и приглашения

| Метод | REST |
|:--|:--|
| `staff.list` | `GET /centers/{id}/staff` (`CTR-STF-010`): активные и приостановленные сотрудники; у приостановленного `status = suspended` и `suspendedReason` (`plan_downgrade` — переход на «Старт» при неоплате, `plan_change` — смена тарифа), `BR-044`. Приостановленный сотрудник не входит (`403 FORBIDDEN`), место по лимиту не занимает; увольнение приостановленного не меняет `staff_used` |
| `staff.create` | `POST /centers/{id}/staff` — новый сотрудник; данные для входа — `POST /centers/{id}/access` (логин и временный пароль, `CTR-STF-010`, `BR-025`) |
| `staff.fire` | Увольнение сотрудника — маршрут в реестре (`/centers/{id}/staff/…`, `CTR-STF-010`, `BR-011`) |
| `staff.invite`, `invites.*` | **Не реализовано:** приглашение в штат по логину и ответ на приглашение (`/centers/{id}/staff/invites`, `/me/invites`, `CTR-STF-010`, `SYS-ACC-040`, `BR-041`) |

### Преподаватель (Web-приложение)

Вход — по SMS-коду через членство `teacher` или по логину и паролю, выданным центром (`access_credentials`, `SYS-ACC-010`, `BR-025`); оба способа выдают одинаковый access-токен с ролью `teacher`, центром и идентификатором сотрудника. Сотрудник в статусе `suspended` (`BR-044`) или уволенный не входит и не обновляет сессию (`403 FORBIDDEN`). Центр и сотрудник берутся только из токена, параметров центра в пути нет. Чужая группа, занятие, смена или тест (другой преподаватель или другой центр) — `404 NOT_FOUND` без раскрытия существования. Преподаватель не видит долги учеников и телефоны родителей (`LRN-TCH-040`).

| Метод | REST |
|:--|:--|
| `teacher.auth.password` | `POST /auth/staff/login {login, password}` — запасной вход преподавателя по выданным центром данным; одинаковый ответ `401` на неверный логин и пароль, блокировка на 15 минут после пяти неудач подряд (`LOCKED`, даже при верном пароле); администратор центра по этим данным не входит (`403`, вход — в веб-кабинет). При временном пароле ответ `{mustChange: true}` без токенов; временный пароль действует 24 часа от выдачи, истёкший — `401` «Временный пароль истёк. Запросите новый» (`BR-025`) |
| `teacher.auth.changePassword` | `POST /auth/staff/password {login, password, newPassword}` — смена пароля сотрудника: те же проверки и блокировка, что при входе; новый пароль не короче 8 символов, с буквой и цифрой, не равен прежнему; смена пишется в аудит без паролей; ответ — полная сессия |
| `teacher.schedule` | `GET /me/teacher/schedule?from=&to=` — занятия групп преподавателя и занятия, где он назначен заменой |
| `teacher.groups` | `GET /me/teacher/groups`, `GET /me/teacher/groups/{id}` — свои группы и состав (без телефонов родителей и долгов) |
| `teacher.lessons` | `GET /me/teacher/groups/{id}/lessons?from=&to=` · `GET /me/teacher/lessons/{id}`: у занятия `startedAt` (время «Начать урок» или `null`) и `actualDurationMin` (фактическая длительность после завершения, вычисляется, иначе `null`), `editable` и `editableUntil` (окно отметок, `BR-046`). Состав группы для преподавателя — `{id, name, status}` учеников, без телефонов родителей и долгов |
| `teacher.lessons.start` | `POST /me/teacher/lessons/{id}/start` — «Начать урок»: время начала сохраняется (`LRN-TCH-010`); повторный вызов не меняет время; для уже проведённого занятия — `409 CONFLICT` |
| `teacher.lessons.finish` | `POST /me/teacher/lessons/{id}/finish` — «Закончить урок»: только начатое занятие, иначе `409 CONFLICT`; время окончания, фактическая длительность, статус «Проведён», начисление зарплаты (`CTR-PAY-010`); повтор — прежний результат. Как провести занятие без «Начать урок» — `Q-042` |
| `teacher.attendance` | `PUT /me/teacher/lessons/{id}/attendance` — отметки (`present`, `late` с минутами, `absent`, `excused`), оценки (0..100; шкала — `Q-057`), теги (`LRN-TCH-020`). Принимаются только в окне `BR-046` (от «Начать урок» до часа после «Закончить урок», время серверное): занятие не начато — `409 CONFLICT` «Сначала начните урок»; окно закрыто — `409 CONFLICT` «Журнал занятия закрыт» |
| `teacher.points` | `GET /me/teacher/groups/{id}/point-budget` · `POST /me/teacher/groups/{id}/points` (`Idempotency-Key`) — баллы в пределах бюджета группы (`LRN-TCH-040`, `BR-030`); настройку бюджета и замену преподавателя выполняет администратор. Повтор с тем же `Idempotency-Key` возвращает прежний результат без второго начисления и второй записи аудита; ключ необязателен; то же правило действует для `POST /centers/{id}/groups/{gid}/points` администратора |
| `teacher.tests` | `POST /me/teacher/tests {groupId | lessonId, title, questions}` — тест своей группы или своего занятия (с `lessonId` группа берётся из занятия, несовпадающий `groupId` — `400 VALIDATION`); чужая группа или занятие — `404` · `GET /me/teacher/tests/{id}` — только тест своей группы или занятия, иначе `404` (`LRN-TCH-030`) |
| `teacher.income` | `GET /me/teacher/salary/accruals?period=YYYY-MM` → `{period, accruals[], entries[], net}` — свои начисления за проведённые занятия и ручные записи (аванс, штраф, премия) за месяц и итог к выплате (тот же расчёт, что в ведомости центра); без `period` — текущий месяц по Asia/Dushanbe; неверный формат — `VALIDATION` · `GET /me/teacher/salary/payouts` — свои выплаты по убыванию периода. Только чтение; поля способа получения и реквизитов — после `Q-044` |

Материалы и курсы преподавателя (`LRN-TCH-030`, «Мои курсы», «Каталог центра») не реализованы: зависят от `BR-042`, `BR-043` и `Q-043`.

### Родитель и ученик

| Метод | REST |
|:--|:--|
| `me.memberships` | `GET /me` |
| `me.children` | `GET /me/children` |
| `me.finance` | `GET /me/finance` (ученик) · `GET /me/children/{id}/finance` (родитель) |
| `me.schedule` | `GET /me/schedule` (ученик) · `GET /me/children/{id}/schedule` (родитель): у каждого занятия поле `attendance` — отметка этого ученика (`present`, `late`, `absent`, `excused`); `null`, если отметки нет или занятие ещё не прошло (по времени Asia/Dushanbe) |
| `me.nps` | `GET /me/nps` (ученик) · `GET /me/children/{id}/nps` (родитель, после проверки связи опеки; чужой ребёнок — `404`): `{submittedThisMonth}` — ежемесячная оценка за текущий месяц уже отправлена. Месяц считается по Asia/Dushanbe, так же как при отправке оценки. Отправка оценки — `POST /me/nps`, `POST /me/children/{id}/nps` (`LRN-PRN-040`) |
| `me.charges.payPoints` | `POST /me/charges/pay-points {groupId, period, points}` (ученик) · `POST /me/children/{id}/pay-points` (родитель, после проверки связи опеки); `Idempotency-Key` — см. `points.spend` |
| `me.charges` | `GET /me/charges` (ученик) · `GET /me/children/{id}/charges` (родитель): у каждого начисления `coinRate` (баллов за 1 сомони) и `maxPoints` — сколько баллов можно применить к нему сейчас: меньшее из остатка активных (не истёкших) лотов, остатка лимита 50 % месяца и долга, округлённое вниз до кратного курсу. Значение `maxPoints` из ответа принимается `pay-points` |
| `me.points` | `GET /me/points` → `achievements`: единая история баллов, у записи `kind` (`grant` — начисление, `spend` — оплата баллами, `burn` — сгорание по сроку) и `amount` со знаком (начисление +, списание −); порядок — время по убыванию. Время сгорания — срок действия лота |
| `me.tests` | `GET /me/tests`, `GET /me/tests/{tid}`, `POST /me/tests/{tid}/submit`: `submittedAt` — время проверки сдачи (`test_submissions.graded_at`) |
| `me.materials` | `GET /me/materials` |
| `me.notifications` | `GET /me/notifications` |
| `catalog.search` | `GET /catalog/branches?lat=&lng=&q=`, `GET /catalog/filters` (публично, без входа) |

### Платформа

| Метод | REST |
|:--|:--|
| `audit.verify` | `POST /audit/verify` (проверка цепочки хэшей) |
| `subscriptions.state` | Состояние подписки — поле `subscriptionState` в `CenterDto` (`GET /centers`, `GET /centers/{id}`); отдельного маршрута нет. Состояния по `BR-034`: `active` → `grace` (7 суток после окончания оплаченного периода) → `read_only` (ещё 7 суток) → автоматический переход на тариф «Старт» с приостановкой сверх лимита (`BR-044`); состояние `suspended` по сроку больше не наступает. `CenterDto.downgradedAt` — время перехода на «Старт» при неоплате, иначе `null` |
| `platform.staff` | **Не реализовано:** сотрудники платформы и смена их ролей |
| `support.end` | **Не реализовано:** завершение сессии поддержки (`DELETE /support/sessions/{id}`) |

## Реестр маршрутов

Генерируется из кода командой `python3 docs/postman/generate.py`; вручную не править.

<!-- routes:begin -->

Всего маршрутов: 235. Пути — как в коде; `:param` — параметр пути.

#### Служебное

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/health` | публичный |

#### Auth — веб-вход, токены, сотрудник

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/auth/login` | публичный |
| `POST` | `/auth/logout` | публичный |
| `POST` | `/auth/password` | публичный |
| `POST` | `/auth/refresh` | публичный |
| `POST` | `/auth/staff/login` | публичный |
| `POST` | `/auth/staff/password` | публичный |

#### Identity — вход по SMS, членства

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/auth/membership` | токен выбора членства |
| `POST` | `/auth/otp/request` | публичный |
| `POST` | `/auth/otp/verify` | публичный |
| `GET` | `/centers/:id/students/:sid/guardians` | superadmin, center_admin |
| `POST` | `/centers/:id/students/:sid/guardians` | superadmin, center_admin |
| `DELETE` | `/centers/:id/students/:sid/guardians/:aid` | superadmin, center_admin |
| `GET` | `/me` | любая авторизованная роль |

#### Заявки на подключение

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/signup/connect-request` | публичный |
| `GET` | `/signup/connect-requests` | superadmin |
| `POST` | `/signup/connect-requests/:id/approve` | superadmin |
| `POST` | `/signup/connect-requests/:id/decline` | superadmin |

#### Каталог и лиды

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/catalog/branches` | публичный |
| `GET` | `/catalog/filters` | публичный |
| `POST` | `/catalog/leads` | публичный |
| `GET` | `/centers/:id/leads` | superadmin, center_admin |
| `POST` | `/centers/:id/leads/:lid/:action` | superadmin, center_admin |

#### Платформа — сводка

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/dashboard` | superadmin |

#### Платформа — центры

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers` | superadmin |
| `POST` | `/centers` | superadmin |
| `GET` | `/centers/:id` | superadmin |
| `POST` | `/centers/:id/admin-access` | superadmin |
| `POST` | `/centers/:id/contact` | superadmin |
| `PUT` | `/centers/:id/manager` | superadmin |
| `POST` | `/centers/:id/status` | superadmin |
| `GET` | `/centers/churn` | superadmin |
| `GET` | `/centers/expiring` | superadmin |
| `GET` | `/centers/name-available` | superadmin |
| `POST` | `/centers/offers` | superadmin |
| `POST` | `/centers/remind` | superadmin |
| `GET` | `/plans/near-limit` | superadmin |
| `POST` | `/support/sessions` | superadmin |

#### Платформа — тарифы

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/plans` | любая авторизованная роль |
| `POST` | `/plans` | superadmin |
| `PATCH` | `/plans/:id` | superadmin |

#### Платформа — счета и смена тарифа

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/billing/invoices` | superadmin |
| `GET` | `/billing/invoices/:id` | superadmin |
| `POST` | `/billing/invoices/:id/cancel` | superadmin |
| `POST` | `/billing/invoices/:id/confirm` | superadmin |
| `POST` | `/billing/invoices/:id/pay-from-balance` | superadmin |
| `POST` | `/billing/invoices/:id/pay-online` | superadmin |
| `POST` | `/billing/invoices/remind` | superadmin |
| `GET` | `/billing/topup-requests` | superadmin |
| `POST` | `/billing/topup-requests/:id/resolve` | superadmin |
| `POST` | `/centers/:id/invoice` | superadmin |
| `POST` | `/centers/:id/invoices/:invId/pay-from-balance` | superadmin, center_admin |
| `POST` | `/centers/:id/invoices/:invId/pay-online` | superadmin, center_admin |
| `GET` | `/centers/:id/plan-change` | superadmin |
| `POST` | `/centers/:id/plan-change` | superadmin |
| `GET` | `/centers/:id/settlement` | superadmin, center_admin |
| `POST` | `/centers/:id/topup-request` | superadmin, center_admin |

#### Платформа — баланс центров

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/centers/:id/balance/reverse` | superadmin |
| `POST` | `/centers/:id/balance/top-up` | superadmin |
| `GET` | `/centers/:id/finance` | superadmin |
| `PUT` | `/centers/:id/overdraft` | superadmin |

#### Платформа — магазин методик

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/course-requests` | superadmin, center_admin |
| `POST` | `/centers/:id/course-requests` | superadmin, center_admin |
| `DELETE` | `/centers/:id/course-requests/:rid` | superadmin, center_admin |
| `POST` | `/centers/:id/course-requests/:rid/pay-online` | superadmin, center_admin |
| `GET` | `/centers/:id/courses` | superadmin, center_admin |
| `POST` | `/centers/:id/courses` | superadmin, center_admin |
| `GET` | `/centers/:id/courses/catalog` | superadmin, center_admin |
| `GET` | `/courses/:id` | superadmin, center_admin |
| `PATCH` | `/courses/:id` | superadmin, center_admin |
| `POST` | `/courses/:id/lessons` | superadmin, center_admin |
| `DELETE` | `/courses/:id/lessons/:lid` | superadmin, center_admin |
| `PATCH` | `/courses/:id/lessons/:lid` | superadmin, center_admin |
| `POST` | `/courses/:id/materials` | superadmin, center_admin |
| `DELETE` | `/courses/:id/materials/:matid` | superadmin, center_admin |
| `POST` | `/courses/:id/modules` | superadmin, center_admin |
| `DELETE` | `/courses/:id/modules/:mid` | superadmin, center_admin |
| `PATCH` | `/courses/:id/modules/:mid` | superadmin, center_admin |
| `POST` | `/marketplace/access/:id/revoke` | superadmin |
| `GET` | `/marketplace/courses` | superadmin |
| `POST` | `/marketplace/courses` | superadmin |
| `GET` | `/marketplace/courses/:id/buyers` | superadmin |
| `POST` | `/marketplace/courses/:id/grants` | superadmin |
| `PUT` | `/marketplace/courses/:id/price` | superadmin |
| `POST` | `/marketplace/courses/:id/publish` | superadmin |
| `POST` | `/marketplace/courses/:id/unpublish` | superadmin |
| `GET` | `/marketplace/requests` | superadmin |
| `POST` | `/marketplace/requests/:id/process` | superadmin |

#### Платформа — SMS-пакеты

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/sms/packages` | superadmin |
| `PUT` | `/sms/packages/:id` | superadmin |
| `GET` | `/sms/sales` | superadmin |
| `POST` | `/sms/sales` | superadmin |

#### Платформа — модерация каталога

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/branches` | superadmin, center_admin |
| `POST` | `/centers/:id/branches` | superadmin, center_admin |
| `PUT` | `/centers/:id/branches/:bid` | superadmin, center_admin |
| `GET` | `/geocode` | superadmin, center_admin |
| `GET` | `/moderation` | superadmin |
| `POST` | `/moderation/:id/decision` | superadmin |
| `POST` | `/moderation/:id/requeue` | superadmin |

#### Платформа — интеграции центров

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/integrations` | superadmin |
| `PUT` | `/centers/:id/integrations/:kind` | superadmin |

#### Платформа — настройки

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/settings` | superadmin |
| `PUT` | `/settings/:key` | superadmin |

#### Платформа — журнал аудита

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/audit` | superadmin |
| `POST` | `/audit/verify` | superadmin |
| `GET` | `/centers/activity` | superadmin |

#### Справочники

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/dictionaries` | любая авторизованная роль |

#### Кабинет центра — профиль, люди, группы

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/cabinet/centers` | superadmin, center_admin |
| `POST` | `/centers/:id/access` | superadmin, center_admin |
| `GET` | `/centers/:id/analytics` | superadmin, center_admin |
| `GET` | `/centers/:id/coin-rules` | superadmin, center_admin |
| `POST` | `/centers/:id/coin-rules` | superadmin, center_admin |
| `PATCH` | `/centers/:id/coin-rules/:crid` | superadmin, center_admin |
| `GET` | `/centers/:id/dashboard` | superadmin, center_admin |
| `GET` | `/centers/:id/groups` | superadmin, center_admin |
| `POST` | `/centers/:id/groups` | superadmin, center_admin |
| `GET` | `/centers/:id/groups/:gid` | superadmin, center_admin |
| `PATCH` | `/centers/:id/groups/:gid` | superadmin, center_admin |
| `POST` | `/centers/:id/groups/:gid/students` | superadmin, center_admin |
| `DELETE` | `/centers/:id/groups/:gid/students/:sid` | superadmin, center_admin |
| `GET` | `/centers/:id/people` | superadmin, center_admin |
| `GET` | `/centers/:id/profile` | superadmin, center_admin |
| `GET` | `/centers/:id/rewards` | superadmin, center_admin |
| `POST` | `/centers/:id/rewards` | superadmin, center_admin |
| `PATCH` | `/centers/:id/rewards/:rid` | superadmin, center_admin |
| `GET` | `/centers/:id/schedule` | superadmin, center_admin |
| `GET` | `/centers/:id/staff` | superadmin, center_admin |
| `POST` | `/centers/:id/staff` | superadmin, center_admin |
| `DELETE` | `/centers/:id/staff/:sid` | superadmin, center_admin |
| `POST` | `/centers/:id/students` | superadmin, center_admin |
| `POST` | `/centers/:id/students/:sid/coin` | superadmin, center_admin |
| `PATCH` | `/centers/:id/students/:sid/status` | superadmin, center_admin |
| `GET` | `/centers/:id/users` | superadmin, center_admin |

#### Кабинет центра — журнал

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/groups/:gid/lessons` | superadmin, center_admin |
| `POST` | `/centers/:id/groups/:gid/lessons` | superadmin, center_admin |
| `GET` | `/centers/:id/groups/:gid/point-budget` | superadmin, center_admin |
| `PUT` | `/centers/:id/groups/:gid/point-budget` | superadmin, center_admin |
| `POST` | `/centers/:id/groups/:gid/points` | superadmin, center_admin |
| `GET` | `/centers/:id/lessons/:lid` | superadmin, center_admin |
| `POST` | `/centers/:id/lessons/:lid/substitute` | superadmin, center_admin |
| `POST` | `/centers/:id/shifts/:sid/end` | superadmin, center_admin |
| `POST` | `/centers/:id/shifts/start` | superadmin, center_admin |
| `POST` | `/centers/:id/tests` | superadmin, center_admin |
| `GET` | `/centers/:id/tests/:tid` | superadmin, center_admin |
| `POST` | `/centers/:id/tests/:tid/submit` | superadmin, center_admin |

#### Кабинет центра — касса, начисления, баллы, зарплата

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/cash/settings` | superadmin, center_admin |
| `PUT` | `/centers/:id/cash/settings` | superadmin, center_admin |
| `POST` | `/centers/:id/cash/shifts` | superadmin, center_admin |
| `GET` | `/centers/:id/cash/shifts/:sid` | superadmin, center_admin |
| `POST` | `/centers/:id/cash/shifts/:sid/close` | superadmin, center_admin |
| `GET` | `/centers/:id/cash/shifts/current` | superadmin, center_admin |
| `GET` | `/centers/:id/charges` | superadmin, center_admin |
| `POST` | `/centers/:id/charges` | superadmin, center_admin |
| `PATCH` | `/centers/:id/charges/:cid` | superadmin, center_admin |
| `POST` | `/centers/:id/charges/generate` | superadmin, center_admin |
| `POST` | `/centers/:id/discount-assignments/:aid/revoke` | superadmin, center_admin |
| `GET` | `/centers/:id/discount-rules` | superadmin, center_admin |
| `POST` | `/centers/:id/discount-rules` | superadmin, center_admin |
| `POST` | `/centers/:id/discount-rules/:rid/archive` | superadmin, center_admin |
| `GET` | `/centers/:id/expenses` | superadmin, center_admin |
| `POST` | `/centers/:id/expenses` | superadmin, center_admin |
| `POST` | `/centers/:id/expenses/:eid/reverse` | superadmin, center_admin |
| `GET` | `/centers/:id/expenses/recurring` | superadmin, center_admin |
| `POST` | `/centers/:id/expenses/recurring` | superadmin, center_admin |
| `POST` | `/centers/:id/expenses/recurring/:rid/disable` | superadmin, center_admin |
| `POST` | `/centers/:id/expenses/recurring/run` | superadmin, center_admin |
| `GET` | `/centers/:id/payments` | superadmin, center_admin |
| `POST` | `/centers/:id/payments` | superadmin, center_admin |
| `POST` | `/centers/:id/payments/:pid/reconcile` | superadmin, center_admin |
| `POST` | `/centers/:id/payments/:pid/refund` | superadmin, center_admin |
| `POST` | `/centers/:id/points/burn` | superadmin, center_admin |
| `POST` | `/centers/:id/points/pay` | superadmin, center_admin |
| `GET` | `/centers/:id/reports/debtors` | superadmin, center_admin |
| `GET` | `/centers/:id/reports/profit` | superadmin, center_admin |
| `GET` | `/centers/:id/salary/accruals` | superadmin, center_admin |
| `GET` | `/centers/:id/salary/entries` | superadmin, center_admin |
| `POST` | `/centers/:id/salary/entries` | superadmin, center_admin |
| `GET` | `/centers/:id/salary/payouts` | superadmin, center_admin |
| `POST` | `/centers/:id/salary/payouts` | superadmin, center_admin |
| `GET` | `/centers/:id/salary/schemes` | superadmin, center_admin |
| `PUT` | `/centers/:id/salary/schemes` | superadmin, center_admin |
| `GET` | `/centers/:id/students/:sid/discounts` | superadmin, center_admin |
| `POST` | `/centers/:id/students/:sid/discounts` | superadmin, center_admin |
| `POST` | `/centers/:id/students/:sid/family-discounts` | superadmin, center_admin |
| `POST` | `/centers/:id/students/:sid/transfer-debt` | superadmin, center_admin |

#### Кабинет центра — эквайринг

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/acquiring/webhooks/:conn` | публичный |
| `GET` | `/centers/:id/acquiring/connections` | superadmin, center_admin |
| `POST` | `/centers/:id/acquiring/connections` | superadmin, center_admin |
| `GET` | `/centers/:id/acquiring/unmatched` | superadmin, center_admin |

#### Кабинет центра — инвентарь

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/asset-issues` | superadmin, center_admin |
| `POST` | `/centers/:id/asset-issues/:iid/return` | superadmin, center_admin |
| `GET` | `/centers/:id/assets` | superadmin, center_admin |
| `POST` | `/centers/:id/assets` | superadmin, center_admin |
| `POST` | `/centers/:id/assets/:aid/issue` | superadmin, center_admin |

#### Кабинет центра — файлы

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/files` | superadmin, center_admin |
| `POST` | `/centers/:id/files` | superadmin, center_admin |
| `DELETE` | `/centers/:id/files/:fid` | superadmin, center_admin |
| `POST` | `/centers/:id/files/:fid/confirm` | superadmin, center_admin |
| `GET` | `/centers/:id/files/:fid/download` | superadmin, center_admin |

#### Уведомления

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/notifications` | любая авторизованная роль |
| `POST` | `/notifications/retry` | superadmin |

#### NPS

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/nps` | superadmin, center_admin |
| `GET` | `/me/children/:sid/nps` | parent |
| `POST` | `/me/children/:sid/nps` | parent |
| `GET` | `/me/nps` | student |
| `POST` | `/me/nps` | student |

#### Web-приложение — ученик

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/charges` | student |
| `POST` | `/me/charges/pay-points` | student |
| `GET` | `/me/finance` | student |
| `GET` | `/me/materials` | student |
| `GET` | `/me/points` | student |
| `GET` | `/me/schedule` | student |
| `GET` | `/me/tests` | student |
| `GET` | `/me/tests/:tid` | student |
| `POST` | `/me/tests/:tid/submit` | student |

#### Web-приложение — родитель

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/children` | parent |
| `GET` | `/me/children/:sid/charges` | parent |
| `GET` | `/me/children/:sid/finance` | parent |
| `POST` | `/me/children/:sid/pay-points` | parent |
| `GET` | `/me/children/:sid/schedule` | parent |

#### Web-приложение — преподаватель

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/teacher/groups` | teacher |
| `GET` | `/me/teacher/groups/:id` | teacher |
| `GET` | `/me/teacher/groups/:id/lessons` | teacher |
| `GET` | `/me/teacher/groups/:id/point-budget` | teacher |
| `POST` | `/me/teacher/groups/:id/points` | teacher |
| `GET` | `/me/teacher/lessons/:id` | teacher |
| `PUT` | `/me/teacher/lessons/:id/attendance` | teacher |
| `POST` | `/me/teacher/lessons/:id/finish` | teacher |
| `POST` | `/me/teacher/lessons/:id/start` | teacher |
| `GET` | `/me/teacher/salary/accruals` | teacher |
| `GET` | `/me/teacher/salary/payouts` | teacher |
| `GET` | `/me/teacher/schedule` | teacher |
| `POST` | `/me/teacher/tests` | teacher |
| `GET` | `/me/teacher/tests/:id` | teacher |

#### Telegram

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/telegram/webhook` | публичный |

<!-- routes:end -->

## Таблица соответствия методов и требований

Полная трассировка «требование → модуль → этап» — `85-traceability.md`. Новый метод без ссылки на требование или `BR-…` в описании не принимается в ревью.
