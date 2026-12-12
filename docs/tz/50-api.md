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
| `CONFLICT` | 409 | Нарушено бизнес-правило: лимит, неверный статус, занятый логин |
| `IDEMPOTENCY_MISMATCH` | 422 | Тот же ключ с другим телом |
| `RATE_LIMITED` | 429 | Превышен лимит запросов |
| `INTERNAL` | 500 | Внутренняя ошибка без деталей (`requestId` для поиска) |

Коды предметных ошибок (`CENTER_BLOCKED`, `LIMIT_STAFF`, `BALANCE_INSUFFICIENT`, `CHARGE_NOT_FOUND`, `TX_DUPLICATE`, `SELF_RECONCILE`, `REASON_REQUIRED`, `POINTS_INSUFFICIENT`, …) входят в поле `code` вместе с общим HTTP-классом; полный список ведётся в `openapi.yaml`.

## Методы платформы и центра по требованиям

Источник — требования `PLT-…` и `CTR-…` спецификации. Сгруппировано по модулям; пути рекомендованные.

| Модуль | Методы (REST) |
|:--|:--|
| `tenancy`, `analytics` | `GET /centers`, `POST /centers`, `GET /centers/activity`, `/centers/expiring`, `/centers/churn`, `/centers/name-available`, `GET /centers/{id}/profile`, `/centers/{id}/people`, `PUT /centers/{id}/manager`, `POST /centers/{id}/contact`, `POST /centers/remind`, `GET /platform/attention`, `GET /dictionaries`, `GET /global-ids/lookup` |
| `plans` | `GET /plans`, `POST /plans`, `PATCH /plans/{id}`, `GET /plans/near-limit`, `GET /centers/{id}/plan-change`, `POST /centers/{id}/plan-change`, `POST /centers/offers` |
| `billing`, `balance` | `GET /billing/invoices`, `GET /billing/invoices/{id}`, `POST /billing/invoices/remind`, `.../pay-from-balance`, `.../confirm`, `.../cancel`, `POST /centers/{id}/invoice`, `GET /centers/{id}/finance`, `POST /centers/{id}/balance/top-up`, `PUT /centers/{id}/overdraft`, `POST /centers/{id}/invoices/{id}/pay-online` |
| `sms` | `GET /sms/packages`, `GET /sms/sales`, `POST /sms/sales`, `PUT /sms/packages/{id}` |
| `marketplace` | `/marketplace/courses` (список, создание, цена, публикация, снятие, `grants`, `buyers`), `/marketplace/requests`, `/marketplace/access/{id}/revoke`, `/courses/{id}` и вложенные модули, уроки, материалы, `/centers/{id}/courses`, `/centers/{id}/courses/catalog`, `/centers/{id}/course-requests` |
| `moderation` | `GET /moderation`, `POST /moderation/{id}/decision`, `POST /moderation/{id}/requeue`, `/centers/{id}/branches`, `GET /geocode` |
| `audit`, `support` | `GET /audit`, `POST /support/sessions` |
| `identity` | `POST /auth/login`, `POST /auth/password`, `POST /centers/{id}/admin-access`, `POST /centers/{id}/access` |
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
| `points.spend` | `POST /charges/{id}/points {points}` (`Idempotency-Key`) |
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
| `staff.list` | `GET /centers/{id}/staff` (`CTR-STF-010`) |
| `staff.create` | `POST /centers/{id}/staff` — новый аккаунт: логин и временный пароль (`CTR-STF-010`, `BR-025`) |
| `staff.invite` | `POST /centers/{id}/staff/invites {login, role, branchId}` — по существующему логину (`CTR-STF-010`, `BR-041`) |
| `staff.revokeInvite` | `DELETE /centers/{id}/staff/invites/{inviteId}` (`BR-041`) |
| `staff.fire` | `POST /centers/{id}/staff/{membershipId}/fire {reason}` (`CTR-STF-010`, `BR-011`) |
| `invites.mine` | `GET /me/invites` (`SYS-ACC-040`) |
| `invites.accept` | `POST /me/invites/{inviteId}/accept` (`SYS-ACC-040`, `BR-041`) |
| `invites.decline` | `POST /me/invites/{inviteId}/decline` (`SYS-ACC-040`) |

### Родитель и ученик

| Метод | REST |
|:--|:--|
| `me.memberships` | `GET /me` |
| `me.children` | `GET /me/children` |
| `me.finance` | `GET /me/children/{id}/finance` |
| `me.schedule` | `GET /me/schedule` |
| `catalog.search` | `GET /catalog/branches?lat=&lng=&q=` (публично, без входа) |

### Платформа

| Метод | REST |
|:--|:--|
| `platform.staff` | `GET/POST /platform/staff`, смена роли с причиной |
| `support.end` | `DELETE /support/sessions/{id}` |
| `audit.verify` | `POST /audit/verify` (проверка цепочки хэшей) |
| `subscriptions.state` | `GET /centers/{id}/subscription` |

## Таблица соответствия методов и требований

Полная трассировка «требование → модуль → этап» — `85-traceability.md`. Для новых методов правило такое: метод без ссылки на требование или `BR-…` в OpenAPI не принимается в ревью.
