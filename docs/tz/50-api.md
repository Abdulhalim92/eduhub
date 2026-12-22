# 50. API

Контракт API определяется требованиями спецификации (`docs/spec/src/`), а не интерфейсами клиентов: клиенты и макеты меняются, бэкенд — нет. Этот файл фиксирует соглашения и перечисляет методы по модулям; пути ниже — рекомендованные и окончательно закрепляются в OpenAPI. Расхождение между кодом и требованием решается правкой спецификации (`Q-…`), а не молча в коде. Описание публикуется как OpenAPI (`backend/api/openapi.yaml`), клиентские типы и проверка схемы генерируются из него.

## Соглашения

| Тема | Правило |
|:--|:--|
| Базовый путь | `/api/v1`; обратная совместимость внутри версии, устаревание через `Deprecation` и срок |
| Формат | JSON, UTF-8, ключи `camelCase`, деньги целыми дирамами в полях `…Dirams`, даты ISO 8601 UTC |
| Деньги | Во всех полях API и в сервисах только целые дирамы (`BR-027`); перевод в сомони делает клиент при показе |
| Аутентификация | `Authorization: Bearer <access>`; публичные: `/auth/*`, `/catalog/*`, `/webhooks/*` |
| Центр | Центр берётся из токена; в путях `/centers/{id}/…` или `/cabinet/centers/{c}/…` идентификатор обязан совпасть с токеном, кроме методов платформы |
| Идемпотентность | Заголовок `Idempotency-Key` обязателен для `POST` и `PUT` с деньгами, тарифом, балансом, баллами, доступом, SMS |
| Списки | `page`, `pageSize` (по умолчанию 10, максимум 100), в ответе `items`, `total`, `meta`; фильтры в query; сортировка `sort=field,-field` |
| Ошибки | Единый формат ниже; HTTP-статус по классу ошибки |
| Язык | Заголовок `Accept-Language: ru|tg` и язык профиля; тексты ошибок для пользователя берутся из словаря по коду |
| Версионирование схемы | Новые поля необязательны, удаление — только через `deprecated` |
| Корреляция | Заголовок `X-Request-Id` принимается и возвращается, попадает во все логи |

## Формат ошибки

Единый формат: код, сообщение, ошибки по полям:

```json
{
  "error": {
    "code": "CONFLICT",
    "message": "Достигнут лимит сотрудников тарифа",
    "fields": { "phone": "Телефон уже используется" },
    "requestId": "..."
  }
}
```

| Код | HTTP | Когда |
|:--|:--|:--|
| `VALIDATION` | 422 | Поле не прошло проверку (поле в `fields`) |
| `UNAUTHENTICATED` | 401 | Нет или истёк токен |
| `FORBIDDEN` | 403 | Роль не даёт права, режим поддержки, подписка `read_only` |
| `NOT_FOUND` | 404 | Нет объекта или он принадлежит другому центру (без раскрытия) |
| `CONFLICT` | 409 | Нарушено бизнес-правило: неверный статус, занятый логин |
| `LIMIT_EXCEEDED` | 409 | Превышен лимит тарифа: загрузка файла при занятом объёме хранилища сверх лимита (`BR-044`) или сверх квоты центра |
| `IDEMPOTENCY_MISMATCH` | 422 | Тот же ключ с другим телом |
| `RATE_LIMITED` | 429 | Превышен лимит запросов |
| `INTERNAL` | 500 | Внутренняя ошибка без деталей (`requestId` для поиска) |

Коды предметных ошибок (`CENTER_BLOCKED`, `LIMIT_STAFF`, `BALANCE_INSUFFICIENT`, `CHARGE_NOT_FOUND`, `TX_DUPLICATE`, `SELF_RECONCILE`, `REASON_REQUIRED`, `POINTS_INSUFFICIENT`, …) входят в поле `code` вместе с общим HTTP-классом; полный список ведётся в `openapi.yaml`.

## Методы платформы и центра по требованиям

Источник — требования `PLT-…` и `CTR-…` спецификации. Сгруппировано по модулям; пути рекомендованные.

| Модуль | Методы (REST) |
|:--|:--|
| `tenancy`, `analytics` | `GET /centers`, `POST /centers`, `GET /centers/{id}`, `GET /centers/activity`, `/centers/expiring`, `/centers/churn`, `/centers/name-available`, `GET /centers/{id}/profile`, `/centers/{id}/people`, `PUT /centers/{id}/manager`, `POST /centers/{id}/contact`, `POST /centers/remind`, `GET /platform/attention`, `GET /dictionaries`, `GET /global-ids/lookup` |
| `tenancy.center` | `GET /centers/{id}` (SuperAdmin) — один центр в том же виде, что элемент `items` в `GET /centers` (`CenterDto`, те же вычисляемые поля: риск оттока, состояние подписки, смена тарифа, остаток SMS); нет центра — `404 NOT_FOUND`, нечисловой `id` — `400 VALIDATION` (`PLT-CTR-010`) |
| `tenancy.connect` | `POST /centers`: занятое название — `400 VALIDATION` с `fields.name` (в том числе при одновременной отправке одинаковых названий), ошибки логина администратора — `400 VALIDATION` с `fields.adminLogin`; ключ в `fields` совпадает с именем поля запроса. Телефон владельца принимается с пробелами, скобками, дефисами, с кодом `+992`, `992` или без кода; номер — код 992 и 9 цифр, хранится в виде `+992 XX XXX XX XX`; иной номер — `400 VALIDATION` с `fields.phone`. То же действует при создании центра из одобренной заявки на подключение |
| `plans.change` | `POST /centers/{id}/plan-change`: поле `acceptSuspension` (необязательное, по умолчанию «не подтверждено»). Если центр не вмещается в выбранный тариф (сотрудники, филиалы или хранилище) и подтверждения нет — `VALIDATION` с `fields.plan`. С подтверждением смена принимается при любом способе оплаты (счёт, баланс, отсрочка, бесплатный тариф); флаг сохраняется в счёте, проверка вместимости при его оплате не выполняется. Когда тариф вступает в силу (оплата счёта, сразу для бесплатного тарифа и отсрочки, понижение в конце периода, откат отсрочки), в той же транзакции применяется `BR-044`: сверх лимита приостанавливается, при большем лимите восстанавливается. Аудит смены тарифа содержит `acceptSuspension`. Допущение: открытый счёт смены тарифа, созданный без флага, при невмещении по-прежнему отклоняется `CONFLICT` |
| `plans` | `GET /plans`, `POST /plans`, `PATCH /plans/{id}`, `GET /plans/near-limit`, `GET /centers/{id}/plan-change`, `POST /centers/{id}/plan-change`, `POST /centers/offers` |
| `billing`, `balance` | `GET /billing/invoices`, `GET /billing/invoices/{id}`, `POST /billing/invoices/remind`, `.../pay-from-balance`, `.../confirm`, `.../cancel`, `POST /centers/{id}/invoice`, `GET /centers/{id}/finance`, `POST /centers/{id}/balance/top-up`, `PUT /centers/{id}/overdraft`, `POST /centers/{id}/invoices/{id}/pay-online` |
| `sms` | `GET /sms/packages`, `GET /sms/sales`, `POST /sms/sales`, `PUT /sms/packages/{id}` |
| `marketplace` | `/marketplace/courses` (список, создание, цена, публикация, снятие, `grants`, `buyers`), `/marketplace/requests`, `/marketplace/access/{id}/revoke`, `/courses/{id}` и вложенные модули, уроки, материалы, `/centers/{id}/courses`, `/centers/{id}/courses/catalog`, `/centers/{id}/course-requests` |
| `moderation` | `GET /moderation`, `POST /moderation/{id}/decision`, `POST /moderation/{id}/requeue`, `/centers/{id}/branches`, `GET /geocode` |
| `audit`, `support` | `GET /audit`, `POST /support/sessions` |
| `identity` | `POST /auth/login`, `POST /auth/password`, `POST /auth/refresh`, `POST /auth/logout`, `POST /centers/{id}/admin-access`, `POST /centers/{id}/access` |
| `identity.logout` | `POST /auth/logout {refreshToken}` (публичный, с ограничением частоты, как `/auth/refresh`): отзывает refresh-токен, ответ `204` и для уже отозванного, истёкшего или неверного токена (ответ не раскрывает валидность); первый отзыв пишет аудит `auth.logout` без токена. `POST /auth/refresh` с отозванным токеном — `401 UNAUTHORIZED`; отзыв проверяется и для веб-входа, и для входа по SMS-коду. У каждого токена уникальный идентификатор `jti` и тип в claim `typ`. Защищённые маршруты принимают в `Authorization: Bearer` только access-токен; токен выбора членства после входа по SMS-коду принимается только маршрутом `POST /auth/membership {tenantId, role}`; refresh-токен передаётся только в теле `POST /auth/refresh` и `POST /auth/logout`. Токен другого типа — `401 UNAUTHORIZED`. Допущение: токены, выпущенные до появления `typ`, обмениваются до истечения срока и отозвать их нельзя; ротация refresh-токена при обмене не выполняется |
| `people`, `learning`, `points` | `/centers/{id}/dashboard`, `/schedule`, `/users`, `/students`, `/students/{id}/status`, `/groups` и состав, `/points/rules` (автоправила), `/analytics`, `/students/{id}/points`, `/centers/{id}/staff` |
| `files` (ADR 0019) | `POST /centers/{id}/files` (запрос загрузки), `POST /centers/{id}/files/{fid}/confirm` (подтверждение), `GET /centers/{id}/files/{fid}/download`, `GET /centers/{id}/files` (список с `usedBytes`/`limitGb`), `DELETE /centers/{id}/files/{fid}` (удаление: освобождает квоту, пишет аудит `file.deleted`) |

Онлайн-оплата счетов закрывается вебхуками шлюза, а не вызовом клиента.

## Новые методы (спецификация 2.4)

Префикс `/centers/{c}`, если не указано иное (список кабинетов центра — `/cabinet/centers`). Сервер
использует `/centers/{c}/…` для всех per-центровых маршрутов кабинета.

### Вход

| Метод | REST | Требование |
|:--|:--|:--|
| `auth.otpRequest` | `POST /auth/otp/request` | `SYS-ACC-030` |
| `auth.otpVerify` | `POST /auth/otp/verify` | `SYS-ACC-030` |
| `auth.refresh` / `auth.logout` | `POST /auth/refresh` · `POST /auth/logout` | `SYS-ACC-030` |
| `auth.sessions` | `GET /auth/sessions` · `DELETE /auth/sessions/{id}` | `Q-023` |
| `auth.selectMembership` | `POST /auth/membership {tenantId, role}` | `BR-035` |
| `people.changePhone` | `POST /students/{id}/phone` (причина, подтверждение личности) | `BR-036` |

### Начисления и платежи

| Метод | REST | Примечание |
|:--|:--|:--|
| `finance.charges.list` | `GET /charges?studentId=&groupId=&period=&status=` | Фильтры, пагинация |
| `finance.charges.create` | `POST /charges {studentId, groupId, period, amountDirams}` | `CTR-FIN-050` |
| `finance.charges.adjust` | `POST /charges/{id}/adjustments {amountDirams, reason}` | `BR-032`, причина обязательна |
| `finance.payments.record` | `POST /payments` | `Idempotency-Key`; тело: связка, месяц, сумма, способ, p2p-поля |
| `finance.payments.list` | `GET /payments?status=&method=&from=&to=&cashierId=` | Сверка и отчёты |
| `finance.payments.reconcile` | `POST /payments/{id}/reconcile {selfConfirm?}` | Свой платёж только с `selfConfirm`, отметка `selfReconciled` (`BR-040`) |
| `finance.payments.reverse` | `POST /payments/{id}/reversals {amountDirams, reason}` | Сторно, `BR-031` |
| `finance.receipts.get` | `GET /payments/{id}/receipt` | PDF |
| `finance.shifts.open/close` | `POST /shifts` · `POST /shifts/{id}/close` | Z-отчёт |
| `finance.acquiring.settings` | `PUT /finance/acquiring` | Ключи шифруются |
| `finance.refunds` | `POST /payments/{id}/refunds {amountDirams, reason}` | `CTR-FIN-090` |
| `finance.balance` | `GET /students/{id}/finance` | Долги по связкам, переплата, баллы |
| `webhooks.acquiring` | `POST /webhooks/acquiring/{provider}` | Публичный, подпись |
| `webhooks.billing` | `POST /webhooks/billing/{provider}` | Онлайн-оплата счетов платформы |

### Баллы, расходы, зарплата

| Метод | REST |
|:--|:--|
| `points.balance` | `GET /students/{id}/points` (лоты, сроки, остатки) |
| `points.grant` | `POST /students/{id}/points {points, source, ref}` (преподаватель в пределах бюджета) |
| `points.spend` | `POST /charges/{id}/points {points}` (`Idempotency-Key`). Реализовано маршрутами `POST /centers/{id}/points/pay` (касса), `POST /me/charges/pay-points` (ученик) и `POST /me/children/{id}/pay-points` (родитель): повтор с тем же `Idempotency-Key` возвращает прежний платёж и не списывает баллы второй раз; одновременный повтор, пока первый запрос выполняется, — `409 CONFLICT`. Ключ уникален в пределах центра и ученика. Баллы списываются только из неистёкших лотов в порядке срока (`BR-030`): истёкший остаток не тратится, даже если задача сгорания его ещё не обработала; при нехватке активных баллов — `POINTS_INSUFFICIENT`. Допущение: в текущей реализации ключ необязателен (без него запрос выполняется без защиты от повтора) и тело повтора не сравнивается (`422 IDEMPOTENCY_MISMATCH` не отдаётся) |
| `points.settings` | `GET/PUT /points/settings` (срок жизни, курс обмена) |
| `expenses.list/create/reverse` | `GET /expenses` · `POST /expenses` · `POST /expenses/{id}/reversals` |
| `expenses.categories` | `GET/POST /expense-categories` |
| `reports.profit` | `GET /reports/profit?from=&to=` |
| `reports.payments` | `GET /reports/payments?from=&to=` (отчёт владельцу) |
| `salary` (`CTR-PAY-030`) | `GET/PUT /salary/schemes` · `GET /salary/accruals` · `POST /salary/entries {teacherId, kind, amount, period, reason}` (аванс/штраф/премия, причина обязательна) · `GET /salary/entries` · `POST /salary/payouts {teacherId, period}` (отметка выплаты, итог в расходы) · `GET /salary/payouts` |
| `salary.payouts.teacher` (`CTR-PAY-030`, мобильное приложение) | Допущение для «Истории выплат» преподавателя: `GET /salary/payouts?teacherId=` отдаёт только его выплаты (`BR-022`) и сверх текущих полей (`id`, `teacherId`, `period`, `amount`, `paidAt`) несёт `centerId` (центр, выплативший зарплату), `channel` (`card` / `cash_center` / `bank_transfer`) и `requisites` (маска, последние 4 цифры, без полного номера). Центр в пути берётся из токена (см. «Центр»), поэтому преподаватель нескольких центров получает выплаты по каждому центру отдельным запросом; клиент объединяет их и фильтрует по `centerId`. Статус месяца клиент считает сам: начислено по `GET /salary/accruals` против суммы выплат за период (ожидает / частично / выплачено). Эндпоинт в текущем бэкенде отдаёт только поля без `centerId`, `channel`, `requisites`; до доработки приложение в режиме API показывает «Выплаты недоступны» и историю начислений. Решение владельца по составу полей не принято, вопрос открыт: `Q-044` |

### Обучение

| Метод | REST |
|:--|:--|
| `learning.sessions.list/mark` | `GET /sessions` · `POST /sessions/{id}/start` · `PUT /sessions/{id}/attendance` · `POST /sessions/{id}/held` |
| `learning.schedule.exception` | `POST /schedule/exceptions` (перенос, замена, каникулы) |
| `learning.groups.course` | `PUT /centers/{id}/groups/{groupId}/course {courseId, copyHomework}` — прикрепить или заменить курс; `DELETE /centers/{id}/groups/{groupId}/course` — открепить. `courseId` — личный курс преподавателя группы или разрешённый ему курс каталога этого центра; курс чужого центра и курс центра без разрешения дают `422` с полем `courseId`. Права: преподаватель группы, администратор филиала группы, владелец. Каждое действие пишет запись аудита «было → стало». `GET /centers/{id}/groups` и `GET /centers/{id}/groups/{groupId}` возвращают `courseId` (`LRN-TCH-030`, `CTR-GRP-010`, `BR-042`, `BR-043`) |
| `learning.courses.teacher` | `GET/POST /teacher/courses` · `GET/PUT/DELETE /teacher/courses/{id}` и вложенные разделы, уроки, материалы, тесты — личные курсы преподавателя: создание и наполнение в «Моих курсах», прикрепление к группе без передачи в центр (`LRN-TCH-030`, `PLT-MKT-100`, `BR-042`) |
| `learning.courses.permissions` | `GET/PUT /centers/{id}/course-permissions` (владелец, администратор филиала) — каким преподавателям какие курсы каталога разрешены; `GET /centers/{id}/courses` для преподавателя отдаёт только разрешённые ему курсы, курс без разрешения — `404` (`BR-043`) |
| `learning.rooms` | `GET/POST /rooms` |
| `learning.homework`, `tests` | `/homework`, `/tests`, `/tests/{id}/attempts` |
| `leads` | `GET/POST /leads`, `POST /leads/{id}/trial` (запись на пробный), `POST /leads/{id}/enroll`, `POST /leads/{id}/decline` |
| `discounts` | `GET/POST /discount-rules`, `PATCH /discount-rules/{id}` (владелец), `POST /students/{id}/discounts {ruleId, reason}`, `DELETE /students/{id}/discounts/{aid}` |
| `settings` | `GET /settings`, `PUT /settings/{key}` (владелец, «было → стало» в аудите) |
| `ownership` | `POST /centers/{id}/ownership-transfer {newOwnerPhone, reason}` (платформа, `BR-039`) |

### Штат и приглашения

| Метод | REST |
|:--|:--|
| `staff.list` | `GET /centers/{id}/staff` (`CTR-STF-010`): активные и приостановленные сотрудники; у приостановленного `status = suspended` и `suspendedReason` (`plan_downgrade` — переход на «Старт» при неоплате, `plan_change` — смена тарифа), `BR-044`. Приостановленный сотрудник не входит (`403 FORBIDDEN`), место по лимиту не занимает; увольнение приостановленного не меняет `staff_used` |
| `staff.create` | `POST /centers/{id}/staff` — новый аккаунт: логин и временный пароль (`CTR-STF-010`, `BR-025`) |
| `staff.invite` | `POST /centers/{id}/staff/invites {login, role, branchId}` — по существующему логину (`CTR-STF-010`, `BR-041`) |
| `staff.revokeInvite` | `DELETE /centers/{id}/staff/invites/{inviteId}` (`BR-041`) |
| `staff.fire` | `POST /centers/{id}/staff/{membershipId}/fire {reason}` (`CTR-STF-010`, `BR-011`) |
| `invites.mine` | `GET /me/invites` (`SYS-ACC-040`) |
| `invites.accept` | `POST /me/invites/{inviteId}/accept` (`SYS-ACC-040`, `BR-041`) |
| `invites.decline` | `POST /me/invites/{inviteId}/decline` (`SYS-ACC-040`) |

### Преподаватель (Web-приложение)

Вход — по SMS-коду через членство `teacher` или по логину и паролю, выданным центром (`access_credentials`, `SYS-ACC-010`, `BR-025`); оба способа выдают одинаковый access-токен с ролью `teacher`, центром и идентификатором сотрудника. Сотрудник в статусе `suspended` (`BR-044`) или уволенный не входит и не обновляет сессию (`403 FORBIDDEN`). Центр и сотрудник берутся только из токена, параметров центра в пути нет. Чужая группа, занятие, смена или тест (другой преподаватель или другой центр) — `404 NOT_FOUND` без раскрытия существования. Преподаватель не видит долги учеников и телефоны родителей (`LRN-TCH-040`).

| Метод | REST |
|:--|:--|
| `teacher.auth.password` | `POST /auth/staff/login {login, password}` — запасной вход преподавателя по выданным центром данным; одинаковый ответ `401` на неверный логин и пароль, блокировка на 15 минут после пяти неудач подряд (`LOCKED`, даже при верном пароле); администратор центра по этим данным не входит (`403`, вход — в веб-кабинет). При временном пароле ответ `{mustChange: true}` без токенов; временный пароль действует 24 часа от выдачи, истёкший — `401` «Временный пароль истёк. Запросите новый» (`BR-025`) |
| `teacher.auth.changePassword` | `POST /auth/staff/password {login, password, newPassword}` — смена пароля сотрудника: те же проверки и блокировка, что при входе; новый пароль не короче 8 символов, с буквой и цифрой, не равен прежнему; смена пишется в аудит без паролей; ответ — полная сессия |
| `teacher.schedule` | `GET /me/teacher/schedule?from=&to=` — занятия групп преподавателя и занятия, где он назначен заменой |
| `teacher.groups` | `GET /me/teacher/groups`, `GET /me/teacher/groups/{id}` — свои группы и состав (без телефонов родителей и долгов) |
| `teacher.lessons` | `GET /me/teacher/groups/{id}/lessons?from=&to=` · `GET /me/teacher/lessons/{id}`: у занятия `startedAt` (время «Начать урок» или `null`) и `actualDurationMin` (фактическая длительность после завершения, вычисляется, иначе `null`). Состав группы для преподавателя — `{id, name, status}` учеников, без телефонов родителей и долгов |
| `teacher.lessons.start` | `POST /me/teacher/lessons/{id}/start` — «Начать урок»: время начала сохраняется (`LRN-TCH-010`); повторный вызов не меняет время; для уже проведённого занятия — `409 CONFLICT` |
| `teacher.lessons.finish` | `POST /me/teacher/lessons/{id}/finish` — «Закончить урок»: только начатое занятие, иначе `409 CONFLICT`; время окончания, фактическая длительность, статус «Проведён», начисление зарплаты (`CTR-PAY-010`); повтор — прежний результат. Как провести занятие без «Начать урок» — `Q-042` |
| `teacher.attendance` | `PUT /me/teacher/lessons/{id}/attendance` — отметки (`present`, `late` с минутами, `absent`, `excused`), оценки по шкале центра, теги (`LRN-TCH-020`) |
| `teacher.points` | `GET /me/teacher/groups/{id}/point-budget` · `POST /me/teacher/groups/{id}/points` (`Idempotency-Key`) — баллы в пределах бюджета группы (`LRN-TCH-040`, `BR-030`); настройку бюджета и замену преподавателя выполняет администратор. Повтор с тем же `Idempotency-Key` возвращает прежний результат без второго начисления и второй записи аудита; ключ необязателен; то же правило действует для `POST /centers/{id}/groups/{gid}/points` администратора |
| `teacher.tests` | `POST /me/teacher/tests {groupId | lessonId, title, questions}` — тест своей группы или своего занятия (с `lessonId` группа берётся из занятия, несовпадающий `groupId` — `422`); чужая группа или занятие — `404` · `GET /me/teacher/tests/{id}` — только тест своей группы или занятия, иначе `404` (`LRN-TCH-030`) |
| `teacher.income` | `GET /me/teacher/salary/accruals?period=YYYY-MM` → `{period, accruals[], entries[], net}` — свои начисления за проведённые занятия и ручные записи (аванс, штраф, премия) за месяц и итог к выплате (тот же расчёт, что в ведомости центра); без `period` — текущий месяц по Asia/Dushanbe; неверный формат — `VALIDATION` · `GET /me/teacher/salary/payouts` — свои выплаты по убыванию периода. Только чтение; поля способа получения и реквизитов — после `Q-044` |

Материалы и курсы преподавателя (`LRN-TCH-030`, «Мои курсы», «Каталог центра») в этот набор не входят: зависят от `BR-042`, `BR-043` и `Q-043`.

### Родитель и ученик

| Метод | REST |
|:--|:--|
| `me.memberships` | `GET /me` |
| `me.children` | `GET /me/children` |
| `me.finance` | `GET /me/children/{id}/finance` |
| `me.schedule` | `GET /me/schedule` (ученик) · `GET /me/children/{id}/schedule` (родитель): у каждого занятия поле `attendance` — отметка этого ученика (`present`, `late`, `absent`, `excused`); `null`, если отметки нет или занятие ещё не прошло (по времени Asia/Dushanbe) |
| `me.nps.status` | `GET /me/nps` (ученик) · `GET /me/children/{id}/nps` (родитель, после проверки связи опеки; чужой ребёнок — `404`): `{submittedThisMonth}` — ежемесячная оценка за текущий месяц уже отправлена. Месяц считается по Asia/Dushanbe, так же как при отправке оценки (`LRN-PRN-040`) |
| `me.charges.payPoints` | `POST /me/charges/pay-points {groupId, period, points}` (ученик) · `POST /me/children/{id}/pay-points` (родитель, после проверки связи опеки); `Idempotency-Key` — см. `points.spend` |
| `me.charges` | `GET /me/charges` (ученик) · `GET /me/children/{id}/charges` (родитель): у каждого начисления `coinRate` (баллов за 1 сомони) и `maxPoints` — сколько баллов можно применить к нему сейчас: меньшее из остатка активных (не истёкших) лотов, остатка лимита 50 % месяца и долга, округлённое вниз до кратного курсу. Значение `maxPoints` из ответа принимается `pay-points` |
| `me.points` | `GET /me/points` → `achievements`: единая история баллов, у записи `kind` (`grant` — начисление, `spend` — оплата баллами, `burn` — сгорание по сроку) и `amount` со знаком (начисление +, списание −); порядок — время по убыванию. Время сгорания — срок действия лота |
| `me.tests` | `GET /me/tests`, `GET /me/tests/{id}`: `submittedAt` — время проверки сдачи (`test_submissions.graded_at`) |
| `catalog.search` | `GET /catalog/branches?lat=&lng=&q=` (публично, без входа) |

### Платформа

| Метод | REST |
|:--|:--|
| `platform.staff` | `GET/POST /platform/staff`, смена роли с причиной |
| `support.end` | `DELETE /support/sessions/{id}` |
| `audit.verify` | `POST /audit/verify` (проверка цепочки хэшей) |
| `subscriptions.state` | `GET /centers/{id}/subscription`. Состояния по `BR-034`: `active` → `grace` (7 суток после окончания оплаченного периода) → `read_only` (ещё 7 суток) → автоматический переход на тариф «Старт» с приостановкой сверх лимита (`BR-044`); состояние `suspended` по сроку больше не наступает. `CenterDto.downgradedAt` — время перехода на «Старт» при неоплате, иначе `null` |

## Таблица соответствия методов и требований

Полная трассировка «требование → модуль → этап» — `85-traceability.md`. Для новых методов правило такое: метод без ссылки на требование или `BR-…` в OpenAPI не принимается в ревью.
