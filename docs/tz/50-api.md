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
| Деньги | Сомони (1 сомони = 100 дирамов) с точностью до дирама, не более двух знаков после запятой; доли дирама при процентах округляются по математическим правилам (0,005 → 0,01) (`BR-027`). В ответах сумма — число с двумя знаками (`900.00`, `297.50`); в запросах принимается число или строка (`52`, `52.5`, `"52.50"`), больше двух знаков — `400 VALIDATION`. В базе — `NUMERIC(14,2)`. Web-приложение (`webapp/`) показывает суммы с двумя знаками и складывает их в дирамах. Допущение: кабинет центра (`frontend/`) пока показывает и вводит только целые сомони |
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
| `marketplace` | Курсы платформы и центров: `/marketplace/courses` и вложенные маршруты (цена, публикация, снятие, выдача доступа, покупатели), `/marketplace/requests`, `/marketplace/access/{id}/revoke`, `/courses/{id}` и вложенные модули и материалы, `/centers/{id}/courses`, `/centers/{id}/courses/catalog`, `/centers/{id}/course-requests` — точные пути в реестре. Обложка курса `cover`: если у курса есть файл обложки (`coverFileId`, файл центра-владельца в хранилище, ADR 0019), — предподписанная ссылка на него (действует 15 минут); иначе — путь к стандартной обложке клиента `src/assets/courses/<ключ>.jpg` по направлению курса. Файл обложки в API не задаётся: его ставят демо-данные |
| `moderation` | `GET /moderation`, `POST /moderation/{id}/decision`, `POST /moderation/{id}/requeue`, `GET/POST /centers/{id}/branches`, `PUT /centers/{id}/branches/{bid}`, `GET /geocode` |
| `audit`, `support` | `GET /audit`, `POST /audit/verify` (проверка цепочки хэшей), `POST /support/sessions` (создаёт сессию поддержки на 30 минут: SuperAdmin в кабинете центра — только чтение, без финансов, `PLT-CTR-050`, `BR-022`; без сессии — `403`). Не реализовано: `DELETE /support/sessions/{id}` |
| `identity` | `POST /auth/login`, `POST /auth/password`, `POST /auth/refresh`, `POST /auth/logout`, `POST /centers/{id}/admin-access`, `POST /centers/{id}/access` |
| `identity.logout` | `POST /auth/logout {refreshToken}` (публичный, с ограничением частоты, как `/auth/refresh`): отзывает refresh-токен, ответ `204` и для уже отозванного, истёкшего или неверного токена (ответ не раскрывает валидность); первый отзыв пишет аудит `auth.logout` без токена. `POST /auth/refresh` с отозванным токеном — `401 UNAUTHORIZED`; отзыв проверяется и для веб-входа, и для входа по SMS-коду. У каждого токена уникальный идентификатор `jti` и тип в claim `typ`. Защищённые маршруты принимают в `Authorization: Bearer` только access-токен; токен выбора членства после входа по SMS-коду принимается только маршрутом `POST /auth/membership {tenantId, role}`, который принимает и access-токен сессии аккаунта (смена центра и роли без нового кода, `SYS-ACC-030`); refresh-токен передаётся только в теле `POST /auth/refresh` и `POST /auth/logout`. Токен другого типа — `401 UNAUTHORIZED`. Допущение: токены, выпущенные до появления `typ`, обмениваются до истечения срока и отозвать их нельзя; ротация refresh-токена при обмене не выполняется |
| `people`, `learning`, `points` | `GET /centers/{id}/dashboard`, `GET /centers/{id}/schedule`, `GET /centers/{id}/users`, `POST /centers/{id}/students`, `PATCH /centers/{id}/students/{sid}/status`, `GET/POST /centers/{id}/groups` и состав, `GET/POST /centers/{id}/coin-rules` (автоправила баллов), `GET /centers/{id}/analytics`, `POST /centers/{id}/students/{sid}/coin`, `GET/POST /centers/{id}/staff` |
| `files` (ADR 0019) | `POST /centers/{id}/files` (запрос загрузки), `POST /centers/{id}/files/{fid}/confirm` (подтверждение), `GET /centers/{id}/files/{fid}/download`, `GET /centers/{id}/files` (список с `usedBytes`/`limitGb`), `DELETE /centers/{id}/files/{fid}` (удаление: освобождает квоту, пишет аудит `file.deleted`; файл, на который ссылается другая запись — картинка награды, обложка курса, сдача ДЗ, скриншот перевода, подтверждение выплаты, материал курса (`BR-065`), — не удаляется: `409 CONFLICT`). Ученик (`BR-058`): `POST /me/files {name?, contentType, sizeBytes}` и `POST /me/files/{fid}/confirm` — файл сдачи ДЗ в хранилище своего центра с учётом квоты тарифа; типы — PNG, JPEG, PDF, Word, Excel, PowerPoint, до 10 МБ; подтвердить чужой файл — `404`. `name` — имя выбранного файла для подписи: сервер оставляет только последнюю часть пути, убирает управляющие символы и обрезает до 200 знаков; ключ в хранилище от имени не зависит |
| `journal.gradeScale` | `GET /centers/{id}/grade-scale` (владелец, администратор) → `{scale}`; `PUT /centers/{id}/grade-scale {scale}` (владелец) — 5 или 100 (иначе `400 fields.scale`), аудит `center.grade_scale_changed`; выставленные оценки не пересчитываются (`BR-057`) |
| `audit.center` | `GET /centers/{id}/audit?action=&actor=&from=&to=&page=` (владелец) — журнал своего центра (`SYS-AUD-050`, `BR-060`): записи с `center_id` центра, включая записи платформы о центре; `action` — действие или префикс, `actor` — подстрока имени, `from`/`to` — `YYYY-MM-DD` включительно (неверная дата — `400 fields.from`/`fields.to`); по 10, новые сверху; в ответе `actions` — действия центра для фильтра. `center_id` входит в хеш-цепочку (`audit_payload`) |
| `documents.pdf` | Нефискальные PDF (`SYS-DOC-010`, `BR-061`), ответ `application/pdf` вложением, `Cache-Control: no-store`, на каждой странице «Не фискальный документ»: квитанция — `GET /centers/{id}/payments/{pid}/receipt.pdf` (владелец, администратор и кассир своего филиала), `GET /me/payments/{pid}/receipt.pdf` (ученик), `GET /me/children/{sid}/payments/{pid}/receipt.pdf` (родитель); счёт и акт — `GET /billing/invoices/{id}/invoice.pdf`, `.../act.pdf` (SuperAdmin), `GET /centers/{id}/invoices/{invId}/invoice.pdf`, `.../act.pdf` (владелец своего центра); акт по неоплаченному счёту — `409`; справка о выплатах — `GET /me/teacher/salary/statement.pdf?from=&to=` (преподаватель), `GET /centers/{id}/salary/teachers/{sid}/statement.pdf?from=&to=` (владелец); договор — `GET /me/children/{sid}/contract.pdf` (родитель; нет текста договора — `409`). Шаблон договора: `GET/PUT /centers/{id}/contract-template {text}` (владелец; до 20 000 символов, поля `{ребёнок}`, `{родитель}`, `{группа}`, `{цена}`, `{дата}`; аудит `center.contract_template_changed`). Чужой документ — `404` |

## Методы кабинета центра, Web-приложения и платформы (спецификация 2.4 и позже)

Маршруты кабинета центра — с префиксом `/centers/{id}`; маршруты Web-приложения — `/me/…`.

### Вход

| Метод | REST | Требование |
|:--|:--|:--|
| `auth.otpRequest` | `POST /auth/otp/request` | `SYS-ACC-030` |
| `auth.otpVerify` | `POST /auth/otp/verify`: одно членство — `{session: {token, refreshToken, …}}`; несколько — `{selectToken, memberships}` | `SYS-ACC-030` |
| `auth.refresh` / `auth.logout` | `POST /auth/refresh` · `POST /auth/logout` | `SYS-ACC-030` |
| `auth.selectMembership` | `POST /auth/membership {tenantId, role}` (токен выбора членства после кода или access-токен сессии аккаунта — смена центра и роли без нового кода; членство ищется среди активных членств аккаунта: нет — `404`; токен без аккаунта или refresh-токен — `401`; ответ — новая сессия) | `BR-035`, `SYS-ACC-030` |
| `auth.sessions` | **Не реализовано:** список и отзыв своих сессий (`GET /auth/sessions`, `DELETE /auth/sessions/{id}`) | — |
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
| `finance.acquiring` | `GET/POST /centers/{id}/acquiring/connections` · `GET /centers/{id}/acquiring/unmatched` · `POST /acquiring/webhooks/{conn}` (публичный, подпись, дедупликация по событию) | `INT-ACQ-010` · Онлайн-оплата (`CTR-FIN-060`): `POST /centers/{id}/acquiring/connections {paymentUrl?, webhookFormat?}` — адрес страницы оплаты провайдера (https) и пути полей вебхука (`eventId`, `orderRef`, `amount`, `status`, `paidValue`, `cardLast4`, `studentId`, `groupId`; путь вида `data.order`), без настройки — прежний формат. Родитель: `POST /me/children/{sid}/charges/{cid}/pay-online {amount?}` (`Idempotency-Key`) → `{id, orderRef, amount, status: created, redirectUrl, expiresAt}`; `amount` — часть долга от 1 сомони до остатка (иначе `400 fields.amount`), без суммы — весь остаток; намерение живёт 60 минут, новое намерение по тому же начислению закрывает прежние неоплаченные («Истекло»); оплата, пришедшая после срока, всё равно записывается; долг погашен или эквайринг не подключён — `409`, чужой ребёнок — `404`; `GET /me/children/{sid}/payment-intents/{iid}` — статус `created | paid | failed | expired`. Вебхук с `orderRef`: подпись до записи, идемпотентность по `eventId`; «оплачено» — платёж `acq` «Принят» с распределением на начисление месяца (излишек — в переплату), повторное событие по оплаченному заказу второй платёж не создаёт; отказ — намерение `failed`; неизвестный заказ — в `unmatched`. Платёж записывается в любом состоянии подписки |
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
| `salary.payouts.teacher` (`CTR-PAY-030`, `CTR-PAY-040`, `BR-054`) | Выплата (владелец): `POST /centers/{id}/salary/payouts {teacherId, period, amount?, method: card|wallet|bank|cash, txNo?, receiptNote?, proofFileId?}` (`Idempotency-Key`) — без `amount` выплачивается весь остаток; выплат за месяц может быть несколько, сумма не больше итога (больше остатка — `400 fields.amount`, выплачено полностью — `409`); безналичная выплата без `txNo` и наличная без `receiptNote` — `400`. Полные реквизиты преподавателя — только владельцу: `GET /centers/{id}/salary/payout-methods/{staffId}` (просмотр пишется в аудит). Преподаватель: `GET/PUT /me/teacher/payout-method {method, requisites}` — в ответе только `mask` (последние 4 знака), реквизиты хранятся зашифрованными; `GET /me/teacher/salary/payouts` — выплаты со способом и подтверждением; `GET /me/teacher/salary/months?from=&to=` — по месяцу `net`, `paid`, `status` (`accrued` — месяц идёт, `to_pay`, `partial`, `paid`), последний способ и дата; `GET /me/teacher/income-certificate?from=&to=` — данные справки о доходе (центр, преподаватель, месяцы, итоги); справка о выплатах в PDF — `documents.pdf` |
| `discounts` | `GET/POST /centers/{id}/discount-rules`, `POST /centers/{id}/discount-rules/{rid}/archive`, `GET/POST /centers/{id}/students/{sid}/discounts {ruleId, reason}`, `POST /centers/{id}/students/{sid}/family-discounts`, `POST /centers/{id}/discount-assignments/{aid}/revoke` (`CTR-FIN-100`, `BR-037`) |

### Обучение

| Метод | REST |
|:--|:--|
| `learning.lessons` | Занятия групп: `GET/POST /centers/{id}/groups/{gid}/lessons`, `GET /centers/{id}/lessons/{lid}` (журнал центра только для чтения, `BR-046`), `POST /centers/{id}/lessons/{lid}/substitute` (замена). «Начать урок» и проведение занятия — только у преподавателя: `POST /me/teacher/lessons/{id}/start`, `/finish`; маршрутов проведения и отметок в кабинете центра нет. В `LessonDTO` (везде, где он возвращается) поля `editable` (принимает ли журнал отметки сейчас) и `editableUntil` (время или `null`): не начато — `false`/`null`; начато и не закончено — `true`/`null`; закончено — `true` до `conductedAt + 1 час` (на момент `editableUntil` уже `false`), `editableUntil = conductedAt + 1 час` |
| `learning.tests` | `POST /centers/{id}/tests`, `GET /centers/{id}/tests/{tid}`, `POST /centers/{id}/tests/{tid}/submit`; группа и занятие теста должны принадлежать центру, иначе `404` Правила `BR-048` — как у `teacher.tests`: только автопроверяемые вопросы, попытки и срок; сдача от имени ученика `{studentId, answers}` — только для теста без случайного набора, одна попытка на запрос |
| `learning.schedule.exception` | Исключения расписания (`CTR-SCH-010`, `BR-024`), владелец и администратор своего филиала (`BR-038`): `GET /centers/{id}/schedule/exceptions?from&to` (обязательны, до года) → `{items: [{id, kind, branchId, branchName, groupId, groupName, date, dateTo, newDate, newStartTime, substituteTeacherId, substituteTeacher, reason, createdBy, createdAt}]}`; `POST /centers/{id}/schedule/exceptions {kind, …, reason?}`: `holiday` — `date`, `dateTo?`, `branchId?` (без филиала — весь центр, только владелец); `move` — `groupId`, `date` (день по расписанию без созданного занятия), `newDate`, `newStartTime` (новый день — не каникулы, без занятия группы; преподаватель и аудитория свободны, иначе `400 fields.newStartTime` с названием группы); `substitute` — `groupId`, `date`, `dateTo`, `substituteTeacherId` (не основной преподаватель, свободен в каждом занятии периода, иначе `400 fields.substituteTeacherId` с датой и группой; пересечение с другой заменой группы — `409`). `DELETE /centers/{id}/schedule/exceptions/{eid}` (перенос, по которому уже создано занятие, — `409`). Действие исключений: в каникулы слотов нет и занятие не создаётся (`409`, в том числе внеплановое); перенесённый слот — в новый день со временем переноса и `movedFrom` в слотах журнала, ученика и преподавателя; в период замены слот и «Начать урок» — у преподавателя замены, основной получает `409`, занятие создаётся с преподавателем замены. Аудит `schedule.exception.created/deleted` |
| `learning.groups` | Группы центра (`CTR-GRP-010`, `BR-024`): `POST /centers/{id}/groups` и `PATCH /centers/{id}/groups/{gid}` — дни занятий полем `days: [0..6]` (0 — понедельник, 6 — воскресенье), от одного до семи разных дней, любой набор; иначе `400 fields.days`. Для совместимости принимается строка `schedule` — подписи дней через запятую («Вт, Чт»; «Пн–Пт» — понедельник–пятница); если передано `days`, строка не читается; ни дней, ни строки — `400 fields.days`. В ответе у группы `days` и подпись `schedule` («Вт, Чт»); `options.schedules` — готовые наборы для быстрого выбора, `options.days` — подписи дней |
| `learning.groups.course` | Курс группы (`BR-042`, `CTR-GRP-010`): `PUT /centers/{id}/groups/{groupId}/course {courseId, copyHomework}` прикрепляет или заменяет курс одним действием, `DELETE …/course` открепляет (материалы курса скрываются, ничего не удаляется; повтор — не ошибка). Владелец и администратор филиала группы — любой курс каталога центра или личный курс преподавателя группы; преподаватель — `PUT/DELETE /me/teacher/groups/{id}/course`: свой личный курс или курс центра с разрешением. Курс другого центра — `404`, курс центра без разрешения или чужой личный курс — `409`. У группы в ответах — `courseId` (и `courseTitle` в кабинете преподавателя). `copyHomework: true` копирует ДЗ курса в группу (`learning.homework`); тесты курса прикрепление не копирует — преподаватель выдаёт их группе отдельно копией (`POST /me/teacher/groups/{id}/tests/from-course`, `teacher.tests`, `BR-066`) |
| `learning.courses.teacher` | «Мои курсы» (`LRN-TCH-030`): `GET/POST /me/teacher/courses` — личные курсы преподавателя в центре; структура — общими маршрутами `/courses/{id}`, `/courses/{id}/modules|lessons|materials` (преподаватель правит только свои личные курсы, курсы центра с разрешением — только читает). Типы материалов: `plan`, `video`, `pdf`, `slides`, `test`, `homework`, `practice`, `audio`, `link`. `POST /me/teacher/courses/{id}/transfer` — передача в каталог центра копией (оригинал остаётся у преподавателя; занятое название — `400 fields.title`). «Каталог центра» — `GET /me/teacher/catalog`: только курсы с разрешением. Личные курсы не попадают в курсы центра (`GET /centers/{id}/courses`) |
| `learning.materials` | Содержимое и видимость материала курса (`LRN-TCH-030`, `BR-065`). Содержимое: `PATCH /courses/{id}/materials/{matid} {name?, url?, body?, fileId?}` — те же права, что на правку программы; `null` — не менять, `""` или `0` — очистить; `url` только `https://` до 2000 знаков (`400 fields.url`), `body` до 20 000 знаков (`fields.body`), `fileId` — загруженный файл вида `material` центра — владельца курса; преподаватель прикладывает только свой файл (`fields.fileId`); у курса платформы файла нет, только ссылка и конспект. У материала в программе поля `url`, `body`, `fileId`, `fileName`. Загрузка файла преподавателем: `POST /me/teacher/files {name, contentType, sizeBytes}` → `{fileId, uploadUrl}` (PDF, Office, PNG, JPEG, MP3, M4A, MP4; до 20 МБ; в квоте хранилища центра) и `POST /me/teacher/files/{fid}/confirm`; чужой файл — `404`. Вкладка «Занятия»: `GET /me/teacher/groups/{id}/materials` → `{course: {id, title} | null, modules: [{id, title, lessons: [{id, title, materials: [{id, type, name, status, openAt, visibleNow, hasContent, opened, students}]}]}]}` — программа прикреплённого курса группы; `status` — `published` (по умолчанию) или `draft`, `openAt` — дата `YYYY-MM-DD` или `null`, `visibleNow` — видят ли ученики сейчас (Asia/Dushanbe), `opened` — сколько активных учеников группы открыли, `students` — активных учеников · `PUT /me/teacher/groups/{id}/materials/{mid}/visibility {status, openAt}` — только для материала курса группы (иначе `404`); неверный статус или дата — `400` · `GET /me/teacher/groups/{id}/materials/{mid}` — материал: содержимое (`url`, `body`, `fileName`, `fileUrl` — временная ссылка или `null`), видимость и `views: [{studentId, name, openedAt}]` по активным ученикам группы (`openedAt = null` — не открывал) · `POST /me/teacher/groups/{id}/materials/{mid}/remind` → `{sent}` — уведомление `material.reminder` активным ученикам группы со своим входом, не открывшим материал; материал скрыт — `409`; повтор по тому же материалу группы в тот же день — `409`. Ученик: `GET /me/materials` — программа курса своей группы только с видимыми ему материалами, у материала без содержимого, с полями `hasContent` и `opened`; `GET /me/materials/{mid}` — содержимое видимого материала (`url`, `body`, `fileName`, `fileUrl`), первое открытие записывается один раз; скрытый или чужой материал — `404`. Родителю материалы не отдаются. Задания урока: у домашнего задания в ответах `sourceMaterialId` — материал курса, из которого создано задание (`null` — своё) |
| `learning.courses.permissions` | Разрешения (`BR-043`): `GET /centers/{id}/courses/{cid}/permissions` → `{staffIds}`, `POST …/permissions {staffId}` (повтор — не ошибка), `DELETE …/permissions/{staffId}`; только курсы каталога центра, только активные преподаватели центра. Отзыв разрешения не открепляет уже прикреплённый курс (`Q-043`). Действия пишутся в журнал аудита (`course.permission.granted|revoked`, `course.attached|replaced|detached`, `course.transferred`) |
| `learning.rooms` | Аудитории (`CTR-SCH-010`): `GET /centers/{id}/rooms` → `{items: [{id, branchId, branchName, name, capacity, status, groups}]}` (администратор — свой филиал); `POST /centers/{id}/rooms {branchId, name, capacity 1..500}` (название уникально в филиале без учёта регистра — `400 fields.name`); `PATCH /centers/{id}/rooms/{rid} {name?, capacity?, status?: active|archived}`. Группа: поле `roomId` в `POST /centers/{id}/groups` и `PATCH /centers/{id}/groups/{gid}` (при изменении `null` — оставить, `0` — снять); аудитория должна быть из филиала группы и не в архиве, у активных групп в одной аудитории время не пересекается — иначе `400 fields.roomId` с названием группы. Аудит `room.created/updated` |
| `learning.homework` | Домашние задания (`LRN-TCH-050`, `BR-047`). Преподаватель: `POST /me/teacher/groups/{id}/homeworks {title, body, mode, deadline, lessonId, acceptLate?}` (`acceptLate` по умолчанию `true`, `BR-058`) — режим `online` (срок обязателен, иначе `400 fields.deadline`) или `teacher_mark`, режим не меняется; `GET /me/teacher/groups/{id}/homeworks?page=` — новые первыми, по 10; `GET /me/teacher/homeworks/{hid}/submissions` — все ученики группы (у сдачи `fileIds` и `files: [{id, name, contentType, sizeBytes}]`, `name` пустой, если имя не передано); `GET /me/teacher/homeworks/{hid}/files/{fid}` — `{url}` ссылка на файл сдачи своего задания (файл не из сдач — `404`); со статусом (`not_submitted`, `submitted`, `late`, `reviewed`, `marked`); `POST /me/teacher/homeworks/{hid}/submissions/{sid}/review {grade?, passed?, comment}` — для `online` оценка от 0 до шкалы центра (5 или 100, `BR-057`; вне шкалы — `400 fields.grade`) после сдачи, у сдачи сохраняется `gradeScale`, для `teacher_mark` — только `passed`. Ученик: `GET /me/homeworks?show=&page=` (у задания `my` — своя сдача с `files`) — `show`: `all` (по умолчанию), `todo` (сдачи нет), `review` (`submitted`, `late`), `done` (`reviewed`, `marked`), иное — `400 fields.show`; порядок — сначала `todo` по ближнему сроку (без срока — ниже), затем `review` и `done`, внутри — новые первыми; в ответе `counts: {all, todo, review, done}` по всем заданиям ученика; `GET /me/homeworks/{hid}/files/{fid}` — `{url}` временная ссылка на файл своей сдачи этого задания (чужой файл или файл не из сдачи — `404`); `POST /me/homeworks/{hid}/submit {text, fileIds?}` — до 3 своих загруженных файлов (`POST /me/files`; больше 3 или чужой файл — `400 fields.fileIds`), до срока `submitted`, после — `late` (у задания `acceptLate: false` — `409`), пересдача до проверки заменяет ответ, после проверки — `409`; задание `teacher_mark` онлайн не сдаётся (`409`). Родитель: `GET /me/children/{sid}/homeworks?show=&page=` — задания, статусы, оценки и комментарии ребёнка, фильтр, порядок и `counts` как у ученика; чужой ребёнок — `404`. При прикреплении курса `copyHomework: true` копирует ДЗ курса в группу как задания с отметкой преподавателя (`BR-042`), повтор без дублей |
| `learning.achievements` | Достижения (`LRN-PRN-050`, `BR-052`): ученик — `GET /me/achievements`, родитель — `GET /me/children/{sid}/achievements` (чужой ребёнок — `404`), преподаватель группы — `GET /me/teacher/groups/{id}/achievements?period=ГГГГ-ММ` → `{items: [{kind, title, period, groupId, groupName, studentId, studentName, value}]}`. Виды: `best_grade` (средний балл журнала), `best_tests` (средний процент по всем тестам), `best_exams` (только тесты «Экзамен»), `no_absences` (хотя бы одна отметка и ни одного пропуска без причины), `best_homework` (доля ДЗ месяца, сданных вовремя: онлайн — до срока, с отметкой — «Сдал»). Выдаёт воркер за прошлый месяц по Asia/Dushanbe на каждом прогоне, идемпотентно; при равенстве — всем лучшим; без данных — не выдаются. Не путать с `me.points.achievements` (история баллов) |
| `learning.ratings` | Оценки (`LRN-PRN-040`, `BR-051`): ученик со своим входом — `POST /me/ratings`, `GET /me/ratings`; родитель — `POST/GET /me/children/{sid}/ratings`; тело `{objectKind: lesson|course|center, objectId, stars 1..5, comment ≤1000}`. Занятие — только проведённое занятие группы ученика (иначе `409`/`404`), курс — курс группы ученика, центр — центр ученика. Один раз на объект от каждого автора: повтор — `409` «Вы уже оценили». Оценка 1–3 — уведомление `rating.low` владельцу центра (канал `log`, видно в `GET /me/notifications`). Кабинет центра: `GET /centers/{id}/ratings?objectKind=&low=1&page=` — с автором, учеником, названием объекта, средним по выборке; администратор — по ученикам своего филиала. Преподаватель: `GET /me/teacher/ratings` — средние по своим занятиям и курсам своих групп без имён. Ежемесячный опрос `me.nps` остаётся до удаления клиентами (в 2.20 исключён) |
| `learning.stories` | История урока (`LRN-TCH-060`, `BR-046`, `BR-050`, `Q-048`): преподаватель — `PUT /me/teacher/lessons/{id}/story {text}` (1–2000 знаков; одна история на занятие, повтор правит её; только в окне отметок, иначе `409`; чужое занятие — `404`), `GET /me/teacher/lessons/{id}/story` (не опубликована — `404`). Ученик со своим входом — `GET /me/stories?page=&pageSize=`, родитель — `GET /me/children/{sid}/stories` (лента группы ребёнка, новые сверху). Реакция ученика или родителя — `PUT /me/stories/{storyId}/reaction {reaction: like|love|clap|smile|wow}` (одна на человека, повтор заменяет), `DELETE …/reaction` (повтор — не ошибка); чужая история — `404`. В ответе `reactions` — счётчики по всему набору, `myReaction` — своя реакция; фото и вложений нет, кабинету центра истории не отдаются |
| `points.rewards` | Каталог наград и заказы (`CTR-CIN-020`, `BR-055`). Каталог ведёт владелец: `GET/POST /centers/{id}/rewards`, `PATCH …/rewards/{rid}` — `name`, `category`, `price` (баллы), `status` (`active` — «Активна», `archived` — «Скрыта»), `description` (≤600), `imageFileId` (файл центра), `remaining` (остаток) или `unlimited: true` (без ограничения). У награды в выдаче центру, ученику и родителю — `imageUrl`: предподписанная ссылка на картинку (15 минут) или `null`, если картинки нет. Ученик: `GET /me/rewards` (активные награды с остатком, `balance`, `affordable`), `POST /me/rewards/{rid}/redeem`, `GET /me/reward-orders`; родитель — то же под `/me/children/{sid}/…`. Обмен идемпотентен по `Idempotency-Key`: баллы списываются лотами по сроку, остаток − 1, заказ `pending`; мало баллов — `POINTS_INSUFFICIENT`, нет остатка или награда скрыта — `409`. Кабинет: `GET /centers/{id}/reward-orders?status=&page=` (администратор — по ученикам своего филиала), `POST …/reward-orders/{oid}/issue` → `issued`, `POST …/reward-orders/{oid}/cancel {reason ≥5}` → `cancelled`: баллы возвращаются лотами с исходным сроком, остаток восстанавливается; выданный заказ — `409`; повтор выдачи или отмены — прежний результат. Действия пишутся в журнал аудита |
| `finance.transfers` | Заявки родителя о переводе (`CTR-FIN-065`, `BR-053`). Родитель: `POST /me/children/{sid}/transfer-requests {groupId, period ГГГГ-ММ, amount, txNo, cardLast4, transferredOn ГГГГ-ММ-ДД, screenshotFileId?}` — идемпотентно по `Idempotency-Key`; начисление месяца должно существовать (`400 fields.period`), номер транзакции, уже внесённый платежом или действующей заявкой, — `TX_DUPLICATE` (`BR-033`); `GET /me/children/{sid}/transfer-requests` — статусы и причина отклонения; `POST …/{rid}/withdraw` — отзыв до решения. Кабинет (владелец; администратор и кассир — свой филиал): `GET /centers/{id}/transfer-requests?status=&page=`, `POST …/{rid}/confirm` — p2p-платёж «Принят» на сумму заявки с распределением на начисление месяца тем же путём, что и у кассы (чек, аудит `payment.created`, `transfer.confirmed`), повтор — прежний результат; `POST …/{rid}/reject {reason ≥5}`. Автоподтверждение через провайдера с проверкой транзакций не реализовано (провайдер не выбран, `Q-006`). В режиме поддержки закрыто как финансы |
| `leads` | Воронка заявок на пробный урок (`CTR-CRM-010`, `LRN-CAT-010`, `BR-056`). `GET /centers/{id}/leads?status=` → массив `[{id, tenantId, groupId, name, parentName, phone, source: catalog|app|call|visit|social, sourceLabel, note, status: new|contacted|trial_booked|came|no_show|enrolled|lost, statusLabel, trialDate, lostReason, studentId, requests, createdAt, updatedAt}]` (администратор — заявки групп своего филиала и без группы). `POST /centers/{id}/leads {name, parentName?, phone, source: call|visit|social, groupId?, trialDate?, note?}` — ручной ввод; с `trialDate` (нужна `groupId`) — сразу `trial_booked`. `POST /centers/{id}/leads/{lid}/{action}` с телом `{groupId?, trialDate?, reason?}`: `contact`, `trial` (группа и дата не раньше сегодняшней), `came`, `no_show`, `enroll` (только из `came`; модуль CRM, иначе `403`; создаёт ученика и аккаунт родителя), `decline` (`reason` обязательна); недопустимый переход — `409`. Публичная заявка — `POST /catalog/leads`; родитель со своим аккаунтом — `POST /me/trial-requests {centerId, groupId?, childName, note?}` (телефон и имя родителя из аккаунта) и `GET /me/trial-requests` → `{items: [{id, centerId, centerName, groupId, groupName, childName, status, statusLabel, trialDate, createdAt}]}`. Повтор открытой заявки (тот же телефон родителя и имя ребёнка) объединяется с ней (`requests` + 1). Аудит `lead.created`, `lead.merged`, `lead.<action>` без телефона и имени |
| `settings` | `GET /settings`, `PUT /settings/{key}` — настройки платформы (SuperAdmin, «было → стало» в аудите); настройки кассы центра — `/centers/{id}/cash/settings` |
| `ownership` | **Не реализовано:** передача владения центром (`BR-039`) |

### Штат и приглашения

| Метод | REST |
|:--|:--|
| `staff.list` | `GET /centers/{id}/staff` (`CTR-STF-010`): активные и приостановленные сотрудники; у приостановленного `status = suspended` и `suspendedReason` (`plan_downgrade` — переход на «Старт» при неоплате, `plan_change` — смена тарифа), `BR-044`. Приостановленный сотрудник не входит (`403 FORBIDDEN`), место по лимиту не занимает; увольнение приостановленного не меняет `staff_used` |
| `staff.create` | `POST /centers/{id}/staff` — новый сотрудник; данные для входа — `POST /centers/{id}/access` (логин и временный пароль, `CTR-STF-010`, `BR-025`) |
| `staff.fire` | Увольнение сотрудника — маршрут в реестре (`/centers/{id}/staff/…`, `CTR-STF-010`, `BR-011`) |
| `staff.invite`, `invites.*` | Приглашение в штат (`BR-041`, `SYS-ACC-040`, `BR-023`, `BR-044`): `POST /centers/{id}/staff/invites {phone, role: teacher|admin|cashier, branchId?}` — логин существующего аккаунта (номер телефона); филиал обязателен для администратора и кассира; администратор филиала приглашает только преподавателей (`403`). Ошибки: аккаунт не найден или уже сотрудник — `400 fields.phone`; неверный филиал — `400 fields.branchId`; уже есть ожидающее приглашение или лимит исчерпан (активные + приглашённые) — `409`. `GET /centers/{id}/staff/invites?status=invited|accepted|declined|revoked|expired` → `{items: [{id, centerId, centerName, role, roleLabel, branchId, branchName, inviteeName, phone, invitedBy, invitedAt, expiresAt, respondedAt, status}]}`; `POST /centers/{id}/staff/invites/{iid}/revoke` (закрытое — `409`). Приглашённый (любая роль со своим аккаунтом): `GET /me/invites` — ожидающие; `POST /me/invites/{iid}/accept` — создаются сотрудник и активное членство с ролью и филиалом, роль доступна при следующем входе; `POST /me/invites/{iid}/decline`; чужое — `404`, закрытое или истёкшее — `409`. Срок — 7 дней, затем «Истекло» (задача воркера раз в цикл; истёкшее место не занимает и до прогона задачи). При понижении тарифа приглашения сверх нового лимита отзываются (сначала места получают активные сотрудники, затем приглашения по порядку отправки). Создание, принятие, отклонение, отзыв и истечение пишутся в аудит |

### Преподаватель (Web-приложение)

Вход — по SMS-коду через членство `teacher` или по логину и паролю, выданным центром (`access_credentials`, `SYS-ACC-010`, `BR-025`); оба способа выдают одинаковый access-токен с ролью `teacher`, центром и идентификатором сотрудника. Сотрудник в статусе `suspended` (`BR-044`) или уволенный не входит и не обновляет сессию (`403 FORBIDDEN`). Центр и сотрудник берутся только из токена, параметров центра в пути нет. Чужая группа, занятие, смена или тест (другой преподаватель или другой центр) — `404 NOT_FOUND` без раскрытия существования. Преподаватель не видит долги учеников и телефоны родителей (`LRN-TCH-040`).

| Метод | REST |
|:--|:--|
| `teacher.auth.password` | `POST /auth/staff/login {login, password}` — запасной вход преподавателя по выданным центром данным; одинаковый ответ `401` на неверный логин и пароль, блокировка на 15 минут после пяти неудач подряд (`LOCKED`, даже при верном пароле); администратор центра по этим данным не входит (`403`, вход — в веб-кабинет). При временном пароле ответ `{mustChange: true}` без токенов; временный пароль действует 24 часа от выдачи, истёкший — `401` «Временный пароль истёк. Запросите новый» (`BR-025`) |
| `teacher.auth.changePassword` | `POST /auth/staff/password {login, password, newPassword}` — смена пароля сотрудника: те же проверки и блокировка, что при входе; новый пароль не короче 8 символов, с буквой и цифрой, не равен прежнему; смена пишется в аудит без паролей; ответ — полная сессия |
| `teacher.schedule` | `GET /me/teacher/schedule?from=&to=` — занятия групп преподавателя и занятия, где он назначен заменой (`CTR-SCH-020`). У занятия `branch` и `room` — названия филиала и аудитории группы (`""`, если не заданы); `substitute` — `true`, если преподаватель ведёт занятие не своей группы (замена на занятие или на период); `mainTeacher` — имя основного преподавателя группы при замене (иначе `""`). Причина замены не отдаётся. Занятие, на которое назначен заменяющий, в расписании основного преподавателя не показывается |
| `teacher.groups` | `GET /me/teacher/groups`, `GET /me/teacher/groups/{id}` — свои группы и состав (без телефонов родителей и долгов). Статистика по журналу группы (`LRN-TCH-070`, `BR-062`): у группы `attendancePct`, у ученика состава `attendancePct`, `avgGradePct` (целые проценты или `null` без отметок и без оценок) и `points` — сумма баллов, начисленных ему в этой группе. Посещаемость — отметки `present` и `late` среди всех отметок проведённых занятий группы, кроме `excused`; средняя — среднее `grade / gradeScale × 100` (у оценки без шкалы — 5, если оценка не больше 5, иначе 100), округление до целого |
| `teacher.groups.student` | `GET /me/teacher/groups/{id}/students/{sid}` — карточка ученика своей группы (`LRN-TCH-070`, `BR-062`) → `{id, name, status, groupId, attendancePct, absences, avgGradePct, points, lastLessons: [{lessonId, date, startTime, status, lateMin, grade, gradeScale, tags, comment}], parents: [{accountId, name, relation}]}`: `absences` — отметки `absent`; `lastLessons` — до 5 последних проведённых занятий группы с отметкой ученика, новые первыми; `parents` — активные опекуны ученика в центре (у опекуна всегда свой вход, общий центр с преподавателем — центр ученика, `BR-049`), без телефонов. Телефонов, долгов, платежей, баланса баллов и фото нет. Чужая группа или ученик не из этой группы — `404` |
| `teacher.points.history` | `GET /me/teacher/groups/{id}/point-grants?page=` — история бюджета баллов группы (`LRN-TCH-070`): все начисления в группе (преподавателем и администратором), новые первыми, постранично (`page`, `pageSize`, по умолчанию 10, как у других списков) → `{items: [{id, studentId, studentName, amount, reason, lessonId, at}], total, page, pageSize}`; чужая группа — `404` |
| `teacher.lessons` | `GET /me/teacher/groups/{id}/lessons?from=&to=` · `GET /me/teacher/lessons/{id}`: у занятия `startedAt` (время «Начать урок» или `null`) и `actualDurationMin` (фактическая длительность после завершения, вычисляется, иначе `null`), `editable` и `editableUntil` (окно отметок, `BR-046`). Состав группы для преподавателя — `{id, name, status}` учеников, без телефонов родителей и долгов · `POST /me/teacher/groups/{id}/lessons/start {date}` — «Начать урок» по слоту расписания своей группы на сегодня (Asia/Dushanbe): если центр не создал занятие, оно создаётся по расписанию группы и сразу начинается; повтор и параллельные нажатия дают одно занятие, время начала не меняется. Не сегодня или не день расписания — `400 VALIDATION` (`fields.date`), чужая группа — `404` |
| `teacher.lessons.start` | `POST /me/teacher/lessons/{id}/start` — «Начать урок»: время начала сохраняется (`LRN-TCH-010`); повторный вызов не меняет время; для уже проведённого занятия — `409 CONFLICT` |
| `teacher.lessons.finish` | `POST /me/teacher/lessons/{id}/finish` — «Закончить урок»: только начатое занятие, иначе `409 CONFLICT`; время окончания, фактическая длительность, статус «Проведён», начисление зарплаты (`CTR-PAY-010`); повтор — прежний результат. Занятие проводится только через «Начать урок» (`BR-046`) |
| `teacher.attendance` | `PUT /me/teacher/lessons/{id}/attendance` — отметки (`present`, `late` с минутами, `absent`, `excused`), оценки (от 0 до шкалы центра, `BR-057`; у отметки сохраняется `gradeScale`, у занятия `GET` отдаёт текущую `gradeScale` центра), теги и `comment` — свой текст комментария до 500 знаков (`LRN-TCH-020`, `BR-063`; длиннее — `400 VALIDATION`, `fields.comment`); `GET` занятия отдаёт `comment` у отметки ученика. После сохранения: если текст или теги отметки изменились и комментарий не пуст — уведомление `journal.comment` каждому активному родителю ученика (канал входящих, ключ события по отметке и содержанию, повтор того же содержания не отправляется); если появился новый тег-замечание — сигнал `journal.remark` владельцу и администраторам филиала группы (администратор без филиала — всех филиалов). Ошибка доставки ответ не меняет. Принимаются только в окне `BR-046` (от «Начать урок» до часа после «Закончить урок», время серверное): занятие не начато — `409 CONFLICT` «Сначала начните урок»; окно закрыто — `409 CONFLICT` «Журнал занятия закрыт» |
| `teacher.lessons.topic` | `PUT /me/teacher/lessons/{id}/topic {topic, courseItemId?}` — тема занятия (`LRN-TCH-010`, `BR-059`): свободный текст (пробелы по краям отбрасываются, пустая строка очищает тему; больше 200 символов — `400` с `fields.topic`) или урок программы курса группы `courseItemId` (id урока в программе; название подставляется в `topic`, связь — поле `courseItemId` у занятия; урок не из программы курса группы — `400 fields.courseItemId`). Только в окне `BR-046`: занятие не начато — `409 CONFLICT` «Сначала начните урок»; окно закрыто — `409 CONFLICT` «Журнал занятия закрыт»; чужое занятие — `404`. Ответ — занятие; поле `topic` есть у занятия во всех ответах журнала (`""` — тема не указана) |
| `teacher.points` | `GET /me/teacher/groups/{id}/point-budget` · `POST /me/teacher/groups/{id}/points` (`Idempotency-Key`) — баллы в пределах бюджета группы (`LRN-TCH-040`, `BR-030`); настройку бюджета и замену преподавателя выполняет администратор. Повтор с тем же `Idempotency-Key` возвращает прежний результат без второго начисления и второй записи аудита; ключ необязателен; то же правило действует для `POST /centers/{id}/groups/{gid}/points` администратора |
| `teacher.tests` | `POST /me/teacher/tests {groupId | lessonId, title, questions}` — тест своей группы или своего занятия (с `lessonId` группа берётся из занятия, несовпадающий `groupId` — `400 VALIDATION`); чужая группа или занятие — `404` · `GET /me/teacher/tests/{id}` — только тест своей группы или занятия, иначе `404` (`LRN-TCH-030`) · Тест (`BR-048`): `isExam` (пометка «Экзамен»), `deadline` (необязательный срок), вопросы только с автопроверкой — `type`: `single` (`options`, `correct`), `multi` (`options`, `correctMulti` — точный набор), `short` (`answers` — эталоны, совпадение без учёта регистра и лишних пробелов); иной тип — `400 VALIDATION`. `GET /me/teacher/groups/{id}/tests` — тесты группы со сводкой (`submitted`, `avgPct`), `GET /me/teacher/tests/{id}/results` — все ученики группы с `scorePct` или `null` · Настройки теста (`BR-048`) — при создании и выдаче: `opensAt` (дата `YYYY-MM-DD` по Душанбе или `null`), `deadline`, `maxAttempts` (1, 2, 3, 5 или 0 — без ограничений; по умолчанию 1), `passPct` (1–100 или `null`), `drawCount` (случайные N: от 1 до числа вопросов или `null` — все вопросы); неверное значение — `400 fields.<поле>`. `PATCH /me/teacher/tests/{id}/settings {opensAt, deadline, maxAttempts, passPct}` — настройки выдачи; вопросы и набор не меняются. `POST /me/teacher/groups/{id}/tests/from-course {materialId, lessonId?, opensAt?, deadline?, maxAttempts?, passPct?, isExam?}` — выдача теста курса группе (`BR-066`): материал — тест курса, прикреплённого к группе, иначе `404`; пустой банк — `409`; название, банк и `drawCount` копируются; аудит `test.issued`. У теста в ответах `opensAt`, `maxAttempts`, `passPct`, `drawCount`, `sourceCourseId`, `sourceMaterialId`; в результатах и сводке `scorePct` — лучший результат, у ученика `attempts` (начатые попытки) и `passed` (`null` — без проходного балла). Банк теста курса: `PUT /courses/{id}/materials/{matid}/quiz {questions, drawCount}` — только материал типа `test`, права как на правку программы, банк 1–100 вопросов; у материала в программе поле `quiz {questions, drawCount}`, `size` — «N вопросов». Ученику и во вкладке «Материалы» группы банк не отдаётся |
| `teacher.income` | `GET /me/teacher/salary/accruals?period=YYYY-MM` → `{period, accruals[], entries[], net}` — свои начисления за проведённые занятия и ручные записи (аванс, штраф, премия) за месяц и итог к выплате (тот же расчёт, что в ведомости центра); без `period` — текущий месяц по Asia/Dushanbe; неверный формат — `VALIDATION`. У начисления (здесь и в `GET /centers/{id}/salary/accruals`) `groupId`, `groupName`, `course` (название курса группы или текст курса), `branch` (`""` — не задан), `lessonDate` (`YYYY-MM-DD`) и `substitution` — занятие вёл не основной преподаватель группы (`CTR-PAY-010`, `CTR-PAY-020`). Допущение: признак замены определяется по текущему основному преподавателю группы · `GET /me/teacher/salary/schemes` → `{items[]}` — свои схемы в центре только для просмотра: `{id, groupId (null — по умолчанию), groupName, type, rate, percent, lessonPrice}`, сначала схема по умолчанию, затем по названию группы · `GET /me/teacher/salary/forecast` → `{period, accrued, conductedLessons, plannedLessons, planned, unpricedLessons, attendancePct, total}` — прогноз текущего месяца (`BR-064`): `accrued` и `conductedLessons` — начисления месяца, `plannedLessons` и `planned` — оценка не проведённых занятий расписания преподавателя с сегодняшнего дня до конца месяца по действующей схеме при явке `attendancePct` = 85% активных учеников группы, `unpricedLessons` — занятия без схемы (в оценку не входят), `total = accrued + planned`; суммы в сомони · `GET /me/teacher/salary/payouts` — свои выплаты по убыванию периода. Только чтение; способ получения и маска реквизитов — `BR-054` |

Материалы и курсы преподавателя (`LRN-TCH-030`, «Мои курсы», «Каталог центра») не реализованы: зависят от `BR-042`, `BR-043` и `Q-043`.

### Родитель и ученик

| Метод | REST |
|:--|:--|
| `me.memberships` | `GET /me` |
| `me.profile` | Профиль (`SYS-ACC-050`, `BR-050`, `Q-052`), любая роль со своим аккаунтом (вход по номеру; без аккаунта — `403`): `GET /me/profile` → `{accountId, phone, displayName, language, avatarUrl, studentPhotoUrl?}` (`studentPhotoUrl` — у ученика со своим входом); `PATCH /me/profile {displayName?, language?: ru|tg}` (имя 1–100 знаков). Аватар: `POST /me/profile/avatar {contentType: image/jpeg|image/png|image/webp, sizeBytes ≤ 5 МБ}` → `{fileId, uploadUrl}` (иначе `400 fields.contentType|sizeBytes`), загрузка по ссылке, затем `POST /me/profile/avatar/{fileId}/confirm`; `DELETE /me/profile/avatar`. Личные файлы не расходуют квоту центра. Телефон: `POST /me/profile/phone {newPhone}` — код на новый номер (занятый или свой номер — `400 fields.newPhone`; частота — как у кода входа, `423`); `POST /me/profile/phone/confirm {code}` — без верного кода номер не меняется (`401`), смена пишется в аудит с маской. Код смены номера для входа не годится. Пароль: `POST /me/profile/password {currentPassword, newPassword}` — только сотрудник с выданным логином (правила и блокировка — как у `POST /auth/staff/password`, аудит `auth.password_changed`); у входа по коду — `409`. Ребёнок (родитель, по активной опеке; чужой — `404`): `GET/PATCH /me/children/{sid}/profile {displayName?}` → `{studentId, name, displayName, photoUrl}` (ФИО ведёт центр); фото — `POST /me/children/{sid}/photo` и `POST /me/children/{sid}/photo/{fileId}/confirm`. Фото ребёнка не отдаётся кабинету центра, журналу, чату и историям |
| `me.chats` | Личные сообщения (`LRN-CHT-010`, `BR-049`, `Q-051`), любая роль со своим аккаунтом (без аккаунта — `403`): `GET /me/contacts` → `{items: [{accountId, name, avatarUrl, roles: [{role, centerId, centerName}]}]}` — люди с общим центром (сотрудники центра между собой; владелец, администратор и кассир — с учениками со своим входом и родителями центра; преподаватель — с учениками своих групп и их родителями; ученик — с одногруппниками), без телефонов; теневой профиль ребёнка не участвует; фото ученика не показывается. `POST /me/chats {accountId}` — найти или создать диалог (без общего центра — `404`). `GET /me/chats` → `{items: [{id, peer, lastMessage, unread}]}`; `GET /me/chats/unread` → `{total}`. `GET /me/chats/{did}/messages?before=&after=&limit=` → `{items, hasMore}` (по возрастанию, до 100). `POST /me/chats/{did}/messages {text}` (`Idempotency-Key`; 1–4000 знаков, только текст — прочие поля игнорируются; общий центр проверяется при каждой отправке, иначе `403`; не больше 30 сообщений в минуту, иначе `423`); получатель получает уведомление `chat.message` без текста. `POST /me/chats/{did}/read` — отметить прочитанным. Чужой диалог — `404`. Маршрутов для кабинета центра, платформы и режима поддержки нет; текст не попадает в логи и аудит |
| `me.children` | `GET /me/children` → `[{studentId, name, status, centerId, centerName, group?, onlinePay}]`; `onlinePay` — у центра ребёнка действующее подключение эквайринга: клиент показывает «Оплатить картой» только при `true` (`CTR-FIN-060`) |
| `me.finance` | `GET /me/finance` (ученик) · `GET /me/children/{id}/finance` (родитель) |
| `me.schedule` | `GET /me/schedule` (ученик) · `GET /me/children/{id}/schedule` (родитель): у каждого занятия поле `attendance` — отметка этого ученика (`present`, `late`, `absent`, `excused`); `null`, если отметки нет или занятие ещё не прошло (по времени Asia/Dushanbe) | У занятия поле `topic` — тема, только у начатого занятия (`BR-059`); иначе `null`. В справке `group` — `courseId` и `courseTitle` прикреплённого курса группы (`BR-042`), по `courseId` ученик и родитель оценивают курс (`BR-051`); курса нет — `null` и пустая строка.
| `me.nps` | `GET /me/nps` (ученик) · `GET /me/children/{id}/nps` (родитель, после проверки связи опеки; чужой ребёнок — `404`): `{submittedThisMonth}` — ежемесячная оценка за текущий месяц уже отправлена. Месяц считается по Asia/Dushanbe, так же как при отправке оценки. Отправка оценки — `POST /me/nps`, `POST /me/children/{id}/nps` (`LRN-PRN-040`) |
| `me.charges.payPoints` | `POST /me/charges/pay-points {groupId, period, points}` (ученик) · `POST /me/children/{id}/pay-points` (родитель, после проверки связи опеки); `Idempotency-Key` — см. `points.spend` |
| `me.charges` | `GET /me/charges` (ученик) · `GET /me/children/{id}/charges` (родитель): у каждого начисления `coinRate` (баллов за 1 сомони) и `maxPoints` — сколько баллов можно применить к нему сейчас: меньшее из остатка активных (не истёкших) лотов, остатка лимита 50 % месяца и долга, округлённое вниз до кратного курсу. Значение `maxPoints` из ответа принимается `pay-points` |
| `me.points` | `GET /me/points` → `achievements`: единая история баллов, у записи `kind` (`grant` — начисление, `spend` — оплата баллами, `burn` — сгорание по сроку) и `amount` со знаком (начисление +, списание −); порядок — время по убыванию. Время сгорания — срок действия лота |
| `parent.points` | `GET /me/children/{sid}/points` — баланс и история баллов ребёнка (`balance`, `achievements`) в том же виде, что `GET /me/points`; чужой ребёнок — `404` | |
| `me.tests` | `GET /me/tests`, `GET /me/tests/{tid}`, `POST /me/tests/{tid}/attempts`, `POST /me/tests/{tid}/submit` (`BR-048`, `BR-066`): тест с `opensAt` в будущем не показывается (`404`); `submittedAt` — время лучшей сдачи (`test_submissions.graded_at`), `scorePct` — лучший результат; у теста `questions` — число вопросов попытки, `attemptsUsed`, `maxAttempts` (0 — без ограничений), `passPct`, `passed`, `deadline` · `GET /me/tests/{tid}` — без эталонов: `questions` — вопросы теста без случайного набора (`[]` при `drawCount`), `attempt` — незавершённая попытка `{id, questions}` или `null` · `POST /me/tests/{tid}/attempts` → `{id, questions}` — начать попытку (попытка расходуется) или вернуть незавершённую; попытки кончились или срок прошёл — `409` · Сдача `{attemptId?, answers}` — по вопросу попытки число (один вариант), массив чисел (несколько), строка (короткий ответ) или `null`; балл считает сервер. Без `attemptId` у теста без случайного набора попытка начинается и сдаётся одним действием; у теста с `drawCount` `attemptId` обязателен (`400 fields.attemptId`). Повторная сдача той же попытки, сдача после `deadline` или сверх попыток — `409`. Ответ `{testId, studentId, correct, total, scorePct, bestPct, passed, attemptsLeft}` (`attemptsLeft = null` — без ограничений) |
| `me.materials` | `GET /me/materials`, `GET /me/materials/{mid}` — см. `learning.materials` |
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

Всего маршрутов: 362. Пути — как в коде; `:param` — параметр пути.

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
| `GET` | `/centers/:id/students/:sid/guardians` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students/:sid/guardians` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/students/:sid/guardians/:aid` | superadmin, center_admin, owner, admin |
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
| `GET` | `/centers/:id/leads` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/leads` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/leads/:lid/:action` | superadmin, center_admin, owner, admin |
| `GET` | `/me/trial-requests` | любая авторизованная роль |
| `POST` | `/me/trial-requests` | любая авторизованная роль |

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
| `POST` | `/centers/:id/invoices/:invId/pay-from-balance` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/invoices/:invId/pay-online` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/plan-change` | superadmin |
| `POST` | `/centers/:id/plan-change` | superadmin |
| `GET` | `/centers/:id/settlement` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/topup-request` | superadmin, center_admin, owner |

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
| `GET` | `/centers/:id/course-requests` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/course-requests` | superadmin, center_admin, owner |
| `DELETE` | `/centers/:id/course-requests/:rid` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/course-requests/:rid/pay-online` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/courses` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/courses` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/courses/:cid/permissions` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/courses/:cid/permissions` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/courses/:cid/permissions/:sid` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/courses/catalog` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/groups/:gid/course` | superadmin, center_admin, owner, admin |
| `PUT` | `/centers/:id/groups/:gid/course` | superadmin, center_admin, owner, admin |
| `GET` | `/courses/:id` | superadmin, center_admin, owner, admin, teacher |
| `PATCH` | `/courses/:id` | superadmin, center_admin, owner, admin, teacher |
| `POST` | `/courses/:id/lessons` | superadmin, center_admin, owner, admin, teacher |
| `DELETE` | `/courses/:id/lessons/:lid` | superadmin, center_admin, owner, admin, teacher |
| `PATCH` | `/courses/:id/lessons/:lid` | superadmin, center_admin, owner, admin, teacher |
| `POST` | `/courses/:id/materials` | superadmin, center_admin, owner, admin, teacher |
| `DELETE` | `/courses/:id/materials/:matid` | superadmin, center_admin, owner, admin, teacher |
| `PATCH` | `/courses/:id/materials/:matid` | superadmin, center_admin, owner, admin, teacher |
| `PUT` | `/courses/:id/materials/:matid/quiz` | superadmin, center_admin, owner, admin, teacher |
| `POST` | `/courses/:id/modules` | superadmin, center_admin, owner, admin, teacher |
| `DELETE` | `/courses/:id/modules/:mid` | superadmin, center_admin, owner, admin, teacher |
| `PATCH` | `/courses/:id/modules/:mid` | superadmin, center_admin, owner, admin, teacher |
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
| `GET` | `/me/teacher/catalog` | teacher |
| `GET` | `/me/teacher/courses` | teacher |
| `POST` | `/me/teacher/courses` | teacher |
| `POST` | `/me/teacher/courses/:id/transfer` | teacher |
| `DELETE` | `/me/teacher/groups/:id/course` | teacher |
| `PUT` | `/me/teacher/groups/:id/course` | teacher |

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
| `GET` | `/centers/:id/branches` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/branches` | superadmin, center_admin, owner |
| `PUT` | `/centers/:id/branches/:bid` | superadmin, center_admin, owner, admin |
| `GET` | `/geocode` | superadmin, center_admin, owner, admin |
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
| `GET` | `/centers/:id/audit` | superadmin, center_admin, owner |
| `GET` | `/centers/activity` | superadmin |

#### Справочники

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/dictionaries` | любая авторизованная роль |

#### Кабинет центра — профиль, люди, группы

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/cabinet/centers` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/access` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/analytics` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/coin-rules` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/coin-rules` | superadmin, center_admin, owner |
| `PATCH` | `/centers/:id/coin-rules/:crid` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/dashboard` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/groups` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/groups` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/groups/:gid` | superadmin, center_admin, owner, admin |
| `PATCH` | `/centers/:id/groups/:gid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/groups/:gid/students` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/groups/:gid/students/:sid` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/people` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/profile` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/rewards` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/rewards` | superadmin, center_admin, owner |
| `PATCH` | `/centers/:id/rewards/:rid` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/schedule` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/staff` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/staff` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/staff/:sid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students/:sid/coin` | superadmin, center_admin, owner |
| `PATCH` | `/centers/:id/students/:sid/status` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/users` | superadmin, center_admin, owner, admin |

#### Кабинет центра — журнал

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/grade-scale` | superadmin, center_admin, owner, admin |
| `PUT` | `/centers/:id/grade-scale` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/groups/:gid/lessons` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/groups/:gid/lessons` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/groups/:gid/point-budget` | superadmin, center_admin, owner, admin |
| `PUT` | `/centers/:id/groups/:gid/point-budget` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/groups/:gid/points` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/lessons/:lid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/lessons/:lid/substitute` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/tests` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/tests/:tid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/tests/:tid/submit` | superadmin, center_admin, owner, admin |

#### Кабинет центра — касса, начисления, баллы, зарплата

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/cash/settings` | superadmin, center_admin, owner, admin, cashier |
| `PUT` | `/centers/:id/cash/settings` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/cash/shifts` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/cash/shifts/:sid` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/cash/shifts/:sid/close` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/cash/shifts/current` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/charges` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/charges` | superadmin, center_admin, owner, admin |
| `PATCH` | `/centers/:id/charges/:cid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/charges/generate` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/discount-assignments/:aid/revoke` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/discount-rules` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/discount-rules` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/discount-rules/:rid/archive` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/expenses` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/expenses` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/expenses/:eid/reverse` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/expenses/recurring` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/expenses/recurring` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/expenses/recurring/:rid/disable` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/expenses/recurring/run` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/payments` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/payments` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/payments/:pid/reconcile` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/payments/:pid/refund` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/points/burn` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/points/pay` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/reports/debtors` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/reports/profit` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/salary/accruals` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/salary/entries` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/salary/entries` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/salary/payout-methods/:sid` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/salary/payouts` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/salary/payouts` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/salary/schemes` | superadmin, center_admin, owner |
| `PUT` | `/centers/:id/salary/schemes` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/students/:sid/discounts` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students/:sid/discounts` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students/:sid/family-discounts` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/students/:sid/transfer-debt` | superadmin, center_admin, owner, admin |

#### Кабинет центра — эквайринг

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/acquiring/webhooks/:conn` | публичный |
| `GET` | `/centers/:id/acquiring/connections` | superadmin, center_admin, owner |
| `POST` | `/centers/:id/acquiring/connections` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/acquiring/unmatched` | superadmin, center_admin, owner |
| `POST` | `/me/children/:sid/charges/:cid/pay-online` | parent |
| `GET` | `/me/children/:sid/payment-intents/:iid` | parent |

#### Кабинет центра — инвентарь

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/asset-issues` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/asset-issues/:iid/return` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/assets` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/assets` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/assets/:aid/issue` | superadmin, center_admin, owner, admin |

#### Кабинет центра — файлы

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/files` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/files` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/files/:fid` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/files/:fid/confirm` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/files/:fid/download` | superadmin, center_admin, owner, admin |
| `POST` | `/me/files` | student |
| `POST` | `/me/files/:fid/confirm` | student |
| `POST` | `/me/teacher/files` | teacher |
| `POST` | `/me/teacher/files/:fid/confirm` | teacher |

#### Уведомления

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/notifications` | любая авторизованная роль |
| `POST` | `/notifications/retry` | superadmin |

#### NPS

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/nps` | superadmin, center_admin, owner, admin |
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
| `GET` | `/me/materials/:mid` | student |
| `GET` | `/me/points` | student |
| `GET` | `/me/schedule` | student |
| `GET` | `/me/tests` | student |
| `GET` | `/me/tests/:tid` | student |
| `POST` | `/me/tests/:tid/attempts` | student |
| `POST` | `/me/tests/:tid/submit` | student |

#### Web-приложение — родитель

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/children` | parent |
| `GET` | `/me/children/:sid/charges` | parent |
| `GET` | `/me/children/:sid/finance` | parent |
| `POST` | `/me/children/:sid/pay-points` | parent |
| `GET` | `/me/children/:sid/points` | parent |
| `GET` | `/me/children/:sid/schedule` | parent |

#### Web-приложение — преподаватель

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/teacher/groups` | teacher |
| `GET` | `/me/teacher/groups/:id` | teacher |
| `GET` | `/me/teacher/groups/:id/lessons` | teacher |
| `POST` | `/me/teacher/groups/:id/lessons/start` | teacher |
| `GET` | `/me/teacher/groups/:id/point-budget` | teacher |
| `GET` | `/me/teacher/groups/:id/point-grants` | teacher |
| `POST` | `/me/teacher/groups/:id/points` | teacher |
| `GET` | `/me/teacher/groups/:id/students/:sid` | teacher |
| `GET` | `/me/teacher/groups/:id/tests` | teacher |
| `POST` | `/me/teacher/groups/:id/tests/from-course` | teacher |
| `GET` | `/me/teacher/income-certificate` | teacher |
| `GET` | `/me/teacher/lessons/:id` | teacher |
| `PUT` | `/me/teacher/lessons/:id/attendance` | teacher |
| `POST` | `/me/teacher/lessons/:id/finish` | teacher |
| `POST` | `/me/teacher/lessons/:id/start` | teacher |
| `PUT` | `/me/teacher/lessons/:id/topic` | teacher |
| `GET` | `/me/teacher/payout-method` | teacher |
| `PUT` | `/me/teacher/payout-method` | teacher |
| `GET` | `/me/teacher/salary/accruals` | teacher |
| `GET` | `/me/teacher/salary/forecast` | teacher |
| `GET` | `/me/teacher/salary/months` | teacher |
| `GET` | `/me/teacher/salary/payouts` | teacher |
| `GET` | `/me/teacher/salary/schemes` | teacher |
| `GET` | `/me/teacher/schedule` | teacher |
| `POST` | `/me/teacher/tests` | teacher |
| `GET` | `/me/teacher/tests/:id` | teacher |
| `GET` | `/me/teacher/tests/:id/results` | teacher |
| `PATCH` | `/me/teacher/tests/:id/settings` | teacher |

#### Telegram

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/telegram/webhook` | публичный |

#### achievements

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/achievements` | student |
| `GET` | `/me/children/:sid/achievements` | parent |
| `GET` | `/me/teacher/groups/:id/achievements` | teacher |

#### documents

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/billing/invoices/:id/act.pdf` | superadmin |
| `GET` | `/billing/invoices/:id/invoice.pdf` | superadmin |
| `GET` | `/centers/:id/contract-template` | superadmin, center_admin, owner |
| `PUT` | `/centers/:id/contract-template` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/invoices/:invId/act.pdf` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/invoices/:invId/invoice.pdf` | superadmin, center_admin, owner |
| `GET` | `/centers/:id/payments/:pid/receipt.pdf` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/centers/:id/salary/teachers/:sid/statement.pdf` | superadmin, center_admin, owner |
| `GET` | `/me/children/:sid/contract.pdf` | parent |
| `GET` | `/me/children/:sid/payments/:pid/receipt.pdf` | parent |
| `GET` | `/me/payments/:pid/receipt.pdf` | student |
| `GET` | `/me/teacher/salary/statement.pdf` | teacher |

#### feedback

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/ratings` | superadmin, center_admin, owner, admin |
| `GET` | `/me/children/:sid/ratings` | parent |
| `POST` | `/me/children/:sid/ratings` | parent |
| `GET` | `/me/ratings` | student |
| `POST` | `/me/ratings` | student |
| `GET` | `/me/teacher/ratings` | teacher |

#### homework

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/children/:sid/homeworks` | parent |
| `GET` | `/me/homeworks` | student |
| `GET` | `/me/homeworks/:hid/files/:fid` | student |
| `POST` | `/me/homeworks/:hid/submit` | student |
| `GET` | `/me/teacher/groups/:id/homeworks` | teacher |
| `POST` | `/me/teacher/groups/:id/homeworks` | teacher |
| `GET` | `/me/teacher/homeworks/:hid/files/:fid` | teacher |
| `GET` | `/me/teacher/homeworks/:hid/submissions` | teacher |
| `POST` | `/me/teacher/homeworks/:hid/submissions/:sid/review` | teacher |

#### invites

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/staff/invites` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/staff/invites` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/staff/invites/:iid/revoke` | superadmin, center_admin, owner, admin |
| `GET` | `/me/invites` | любая авторизованная роль |
| `POST` | `/me/invites/:iid/accept` | любая авторизованная роль |
| `POST` | `/me/invites/:iid/decline` | любая авторизованная роль |

#### materials

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/teacher/groups/:id/materials` | teacher |
| `GET` | `/me/teacher/groups/:id/materials/:mid` | teacher |
| `POST` | `/me/teacher/groups/:id/materials/:mid/remind` | teacher |
| `PUT` | `/me/teacher/groups/:id/materials/:mid/visibility` | teacher |

#### messaging

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/chats` | любая авторизованная роль |
| `POST` | `/me/chats` | любая авторизованная роль |
| `GET` | `/me/chats/:did/messages` | любая авторизованная роль |
| `POST` | `/me/chats/:did/messages` | любая авторизованная роль |
| `POST` | `/me/chats/:did/read` | любая авторизованная роль |
| `GET` | `/me/chats/unread` | любая авторизованная роль |
| `GET` | `/me/contacts` | любая авторизованная роль |

#### profile

| Метод | Путь | Доступ |
|:--|:--|:--|
| `POST` | `/me/children/:sid/photo` | parent |
| `POST` | `/me/children/:sid/photo/:fid/confirm` | parent |
| `GET` | `/me/children/:sid/profile` | parent |
| `PATCH` | `/me/children/:sid/profile` | parent |
| `GET` | `/me/profile` | любая авторизованная роль |
| `PATCH` | `/me/profile` | любая авторизованная роль |
| `DELETE` | `/me/profile/avatar` | любая авторизованная роль |
| `POST` | `/me/profile/avatar` | любая авторизованная роль |
| `POST` | `/me/profile/avatar/:fid/confirm` | любая авторизованная роль |
| `POST` | `/me/profile/password` | любая авторизованная роль |
| `POST` | `/me/profile/phone` | любая авторизованная роль |
| `POST` | `/me/profile/phone/confirm` | любая авторизованная роль |

#### rewards

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/reward-orders` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/reward-orders/:oid/cancel` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/reward-orders/:oid/issue` | superadmin, center_admin, owner, admin |
| `GET` | `/me/children/:sid/reward-orders` | parent |
| `GET` | `/me/children/:sid/rewards` | parent |
| `POST` | `/me/children/:sid/rewards/:rid/redeem` | parent |
| `GET` | `/me/reward-orders` | student |
| `GET` | `/me/rewards` | student |
| `POST` | `/me/rewards/:rid/redeem` | student |

#### schedule

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/rooms` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/rooms` | superadmin, center_admin, owner, admin |
| `PATCH` | `/centers/:id/rooms/:rid` | superadmin, center_admin, owner, admin |
| `GET` | `/centers/:id/schedule/exceptions` | superadmin, center_admin, owner, admin |
| `POST` | `/centers/:id/schedule/exceptions` | superadmin, center_admin, owner, admin |
| `DELETE` | `/centers/:id/schedule/exceptions/:eid` | superadmin, center_admin, owner, admin |

#### stories

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/me/children/:sid/stories` | parent |
| `GET` | `/me/stories` | student |
| `DELETE` | `/me/stories/:sid/reaction` | student, parent |
| `PUT` | `/me/stories/:sid/reaction` | student, parent |
| `GET` | `/me/teacher/lessons/:id/story` | teacher |
| `PUT` | `/me/teacher/lessons/:id/story` | teacher |

#### transfers

| Метод | Путь | Доступ |
|:--|:--|:--|
| `GET` | `/centers/:id/transfer-requests` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/transfer-requests/:rid/confirm` | superadmin, center_admin, owner, admin, cashier |
| `POST` | `/centers/:id/transfer-requests/:rid/reject` | superadmin, center_admin, owner, admin, cashier |
| `GET` | `/me/children/:sid/transfer-requests` | parent |
| `POST` | `/me/children/:sid/transfer-requests` | parent |
| `POST` | `/me/children/:sid/transfer-requests/:rid/withdraw` | parent |

<!-- routes:end -->

## Таблица соответствия методов и требований

Полная трассировка «требование → модуль → этап» — `85-traceability.md`. Новый метод без ссылки на требование или `BR-…` в описании не принимается в ревью.
