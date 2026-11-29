# Фронтенд и API: что не готово на сервере

Фронтенд (`frontend/`) работает только с сервером `backend/` (Go + PostgreSQL), mock-данных нет. Ниже — всё, из-за чего экран не работает или работает не полностью. Проверено на сервере с демо-данными сидера (`go run ./cmd/seed`) под `admin` и `center1`.

Состояние: фронтенд вызывает 96 маршрутов, из них **11 на сервере нет**. Ещё **2 маршрута есть, но закрыты для роли**, которой они нужны, а в **5 ответах не хватает полей**. Найдена **1 ошибка в проверке данных** и **1 утечка данных в списке**. Для **6 экранов** маршрутов на сервере нет совсем — там заглушки.

Ошибки сервера фронтенд ждёт в виде `{code, message, fields}` (`backend/pkg/apierr`). Если маршрута нет, экран показывает «Раздел ещё не подключён к серверу». Когда маршрут появится в описанной форме, фронтенд менять не нужно.

## 1. Ошибки

1. **Дубль телефона не находится для людей из сидера.** `StudentPhoneExists` и `StaffPhoneExists` (`internal/modules/cabinet/repository.go`) сравнивают точным `phone = '+992912213747'`, а сидер пишет телефоны с пробелами (`+992 91 221 37 47`). Поэтому ученик или сотрудник с телефоном существующего человека добавляется. Нарушены `CTR-USR-010` (критерий 2) и `CTR-STF-010` (критерий 5).
   Исправить можно двумя способами: хранить телефон нормализованным (поправить сидер и данные) или сравнивать по цифрам.
   В dev-базе при проверке так создан ученик id 217 «Проверка Дубля» (центр 1, логин `dubl.check.x1`), его можно удалить.

2. **`GET /cabinet/centers` отдаёт владельцу центра все центры платформы.** Под `center1` в ответе 29 центров с городом и именем владельца. Данные чужого центра закрыты (`/centers/2/*` → 403), но сам список раскрывает чужие названия и ФИО владельцев.
   Нужно отдавать SuperAdmin все центры, а сотруднику центра — только свои (`tenant_id`).

## 2. Маршрутов нет на сервере

Все они описаны в `docs/tz/50-api.md`.

| Метод | Путь | Запрос | Ответ | Экран |
|---|---|---|---|---|
| GET | `/platform/attention` | — | `{totalCenters, moderation, expiring, expiring7, churn, blocked, nearLimit, overdraft, pendingInvoices}` | Главная, чипы реестра центров |
| GET | `/centers/activity` | `?limit=5` | `{items: CenterDto[]}` | Главная |
| GET | `/centers/expiring` | `?withinDays=7\|14\|30` | `{items: CenterDto[], meta: {count, within7, amount, invoiced, expired}}` | Истекают подписки |
| POST | `/centers/remind` | `{ids: number[]}` | `{updated}` | Истекают подписки |
| GET | `/centers/churn` | `?filter=all\|nomanager\|contacted` | `{items: CenterDto[], meta: {total, high, mrrAtRisk, withoutManager, contacted, activeCenters}}` | Риск оттока |
| GET | `/plans/near-limit` | `?threshold=0.8&metric=any\|staff\|storage\|branches&q=&plan=all&status=all\|nooffer\|offered\|pending\|full&sort=usage\|potential\|name` | `{items: [{center, options: PlanOption[], suggestion, metricPct}], meta: {threshold, total, full, offered, withoutOffer, pending, potential}}` | Центры у лимита |
| POST | `/centers/offers` | `{ids: number[], planId?}` | `{sent, skipped}` | Центры у лимита |
| POST | `/centers/{id}/admin-access` | `{reason}` | `{login, password, mustChange, name, hadAccess}` | Все центры → данные для входа владельца |
| POST | `/support/sessions` | `{centerId, reason}` | сессия поддержки (30 минут) и запись в аудит | Все центры → «Войти» в кабинет центра |
| POST | `/applications` | `{centerName, city, direction, ownerName, phone, email, comment, consent}` | `{id, status: "new", createdAt}` | Регистрация: заявка центра (`PLT-CTR-070`; в ТЗ ещё нет) |
| POST | `/centers/{id}/invoices/{iid}/pay-online` | — | `InvoiceDto` | Кабинет центра → Баланс и счета: оплата своего счёта (`CTR-STL-010`). Сейчас есть только admin-маршрут `/billing/invoices/{id}/pay-online` |

## 3. Маршрут есть, но закрыт для нужной роли

| Маршрут | Сейчас | Нужно | Экран |
|---|---|---|---|
| `GET /centers/{id}/finance` | только `superadmin`; `center_admin` получает 403 | владелец центра видит свой баланс, открытые счета и журнал операций | Кабинет центра → Баланс и счета (`CTR-STL-010`) |
| `POST /auth/otp/verify` | для владельца и администратора центра список членств пустой | членства сотрудников центра (шаг 1.5 плана) | Вход по SMS-коду: сотрудник центра не может войти по коду, ученик может |

## 4. В ответе не хватает полей

1. **`GET /centers/{id}/dashboard`** — нет `upcoming: [{groupId, group, teacher, start, end, when}]`. Это три ближайших занятия, где `when` — подпись: «через 30 мин», «сегодня, 18:00», «завтра, 10:00» (`CTR-DSH-010`, критерий 3). Пока экран показывает пояснение.
2. **`GET /centers/{id}/profile`**:
   - нет `usage: [{key, label, used, limit, pct, near, full}]` — метки «У лимита» и «Лимит исчерпан» по каждому лимиту (`BR-021`). Сейчас фронтенд помечает только самый загруженный лимит, если у центра `nearLimit`;
   - нет `ledger: LedgerEntry[]` — пяти последних операций по балансу (`CTR-PRF-010`, критерий 4). Сейчас вместо них ссылка на «Баланс и счета», который центру закрыт (раздел 3).
3. **`CenterDto`**:
   - нет `invoice` (номер открытого счёта на продление, `string | null`). Без него на «Истекают подписки» не показать номер счёта и «Подтвердить оплату»;
   - `offer` всегда `null`, а после `POST /centers/offers` нужно `{planId, planName}`.
4. **`GET /centers/{id}/courses/catalog`** — нет `directions: string[]` (направления курсов). Сейчас они есть только в `/marketplace/courses` для admin. Без них форма собственного курса центра берёт направления из курсов, которые видит центр, и может не предложить нужное.
5. **Заявка центра на курс (`RequestDTO`)** — нет суммы счёта (`invoice: {id, amount}`). Центр видит только номер счёта.
6. **Вход по SMS-коду** — в сессии нет `roleLabel` и `cabinet`, которые есть во входе по паролю.

## 5. Данные сидера

1. У центра 1 обе группы в филиале «Главный филиал», а `options.branches` в `/centers/1/groups` и `/centers/1/schedule` — только «Филиал «Сино»». Из-за этого фильтр по филиалу не находит действующие группы.
2. У центра 1 `branchesUsed = 4`, а в `/centers/1/branches` одна заявка.

## 6. Экраны, для которых на сервере ничего нет

Сейчас это заглушки «Экран переносится из прототипа».

| Экран | Маршруты по ТЗ |
|---|---|
| Все центры → Подключить центр | `POST /centers`, `GET /centers/name-available` |
| Все центры → Состав центра | `GET /centers/{id}/people` |
| Журнал аудита | `GET /audit`, `POST /audit/verify` |
| Рассылки (Broadcast) | в ТЗ маршрута нет |
| Настройки платформы | `GET /settings`, `PUT /settings/{key}` |
| Кабинет центра → Поощрения | Маршрут `/centers/{id}/rewards` на сервере есть, но каталог наград исключён из первой версии (`Q-019`, `BR-030`). Экран не делается до решения: убрать пункт меню или вернуть каталог в спецификацию. |

## 7. Пожелания

1. **Обновление токена.** Вход выдаёт `refreshToken`, но маршрута для него нет. Access живёт 15 минут, после этого пользователь попадает на вход. Нужен `POST /auth/refresh {refreshToken} → {token, refreshToken}` или переход на httpOnly-cookie (тогда токен в браузере не хранится).
2. **Неизвестный маршрут.** Сервер отдаёт текст «404 page not found». Лучше JSON в общем формате: `{"code": "NOT_FOUND", "message": "…"}`.
3. **Расхождение пути с ТЗ.** В `docs/tz/50-api.md` маршруты кабинета центра описаны с префиксом `/cabinet/centers/{c}`, а сервер и фронтенд используют `/centers/{c}`. Нужно поправить ТЗ под сервер.

## Где смотреть на фронтенде

Типы ответов лежат рядом с экранами: `frontend/src/pages/<раздел>/<экран>/api/types.ts`, общие — в `frontend/src/features/<блок>/api/types.ts`. Если форма ответа на сервере будет другой, достаточно поправить `transformResponse` в одном файле `api/<экран>Api.ts`.
