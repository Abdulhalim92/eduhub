# Web-приложение (`webapp/`) и API: что не готово

Web-приложение преподавателя, ученика и родителя (`webapp/`, `NFR-CLI-020`) работает только с сервером `backend/`, mock-данных нет. Ниже — что уже подключено, чего не хватает на сервере и где приложение отстаёт от сервера. Расхождения кабинетов платформы и центра — `docs/frontend-api-gaps.md`. Доработки по этапам — `docs/plans/v2.20/` (`backend.md`, `webapp.md`).

Состояние:

- **Ученик** — кабинет готов (6 экранов).
- **Родитель** — главная и 3 заглушки; API родителя на сервере есть, в приложении не подключено.
- **Преподаватель** — 3 заглушки; 14 маршрутов `/me/teacher/*` на сервере есть, в приложении не подключены.

## 1. Уже подключено с сервера

- **Вход:** `POST /auth/login`, `POST /auth/password`, `POST /auth/otp/request`, `POST /auth/otp/verify`, `POST /auth/membership`, `GET /me`, обновление токена.
- **Ученик:** `GET /me/schedule` (с `attendance`), `GET /me/materials`, `GET /me/tests`, `GET /me/tests/{id}`, `POST /me/tests/{id}/submit`, `GET /me/points`, `GET /me/finance`, `GET /me/charges`, `POST /me/charges/pay-points` (`Idempotency-Key`), `GET/POST /me/nps`.
- **Общее:** `GET /me/notifications`.

## 2. Есть на сервере, но не подключено в приложении

| Роль | Маршруты | Этап `webapp.md` |
|:--|:--|:--|
| Преподаватель | `GET /me/teacher/schedule`, `GET /me/teacher/lessons/{id}`, `POST …/start`, `POST …/finish`, `PUT …/attendance` | W1 |
| Преподаватель | `GET /me/teacher/groups`, `GET /me/teacher/groups/{id}`, `GET …/lessons`, `GET …/point-budget`, `POST …/points` (`Idempotency-Key`), `POST /me/teacher/tests`, `GET /me/teacher/tests/{id}` | W2 |
| Преподаватель | `GET /me/teacher/salary/accruals?period=`, `GET /me/teacher/salary/payouts` | W3 |
| Преподаватель | Вход по логину и паролю сотрудника: `POST /auth/staff/login`, `POST /auth/staff/password` (форма вызывает `POST /auth/login`, учётка `demo_teacher` через неё не входит) | W0 |
| Родитель | `GET /me/children`, `GET /me/children/{sid}/schedule`, `/finance`, `/charges`, `POST /me/children/{sid}/pay-points` (`Idempotency-Key`) | W4 |
| Ученик | Поля `coinRate`, `maxPoints` у начислений и `kind` у записей баллов — сервер отдаёт, типы приложения их не описывают | W0, W5 |

## 3. Чего не хватает на сервере

### 3.1 Для работающих сейчас сценариев

| Пробел | Что не так | Этап `backend.md` |
|:--|:--|:--|
| — | Пробелов нет | — |

### 3.2 Новое в спецификации 2.20

| Функция | Требования | Этап |
|:--|:--|:--|

## 4. Приложение отстаёт от сервера

1. **Дробные сомони.** `formatMoney` (`webapp/src/lib/format.ts`) — `Intl.NumberFormat('ru-RU')` без настройки дробной части: 297.50 показывается как «297,5». Допущение о целых сомони записано в `docs/tz/50-api.md` и в шапке `webapp/src/pages/student/api/types.ts`. Этап W0.
2. **Ежемесячная оценка.** `NpsCard` (`pages/student/home/StudentHome.tsx`) и `POST /me/nps` относятся к ежемесячному опросу, исключённому в 2.20 (`LRN-PRN-040`); маршрут на сервере пока есть. Этап W0.
3. **README.** `webapp/README.md` пишет, что на сервере нет роли `teacher`; роль и 14 маршрутов `/me/teacher/*` есть.

## 5. Закрыто

- Шкала оценок (`BR-057`): занятие в журнале преподавателя отдаёт `gradeScale` центра (5 или 100), оценка вне шкалы — `400 fields.grade`; у отметки и сдачи ДЗ есть `gradeScale` — шкала, по которой поставлена оценка. Старые оценки показывать в их шкале («4 из 5»).
- Файлы сдачи ДЗ (`BR-058`): ученик загружает файл `POST /me/files {contentType, sizeBytes}` → загрузка по `uploadUrl` → `POST /me/files/{fid}/confirm`, затем `POST /me/homeworks/{hid}/submit {text, fileIds}` (до 3 файлов по 10 МБ: PNG, JPEG, PDF, Word, Excel, PowerPoint). Преподаватель открывает файл сдачи через `GET /me/teacher/homeworks/{hid}/files/{fid}` → `{url}`. У задания `acceptLate`: при `false` сдача после срока — `409`.
- Тема занятия из программы курса (`BR-059`): `PUT /me/teacher/lessons/{id}/topic {courseItemId}` подставляет название урока программы; у занятия поле `courseItemId`. Ученик и родитель видят `topic` у начатого занятия в расписании.
- PDF (`BR-061`): ученик — `GET /me/payments/{pid}/receipt.pdf`; родитель — `GET /me/children/{sid}/payments/{pid}/receipt.pdf`, договор `GET /me/children/{sid}/contract.pdf` (`409`, пока центр не добавил текст); преподаватель — справка о выплатах `GET /me/teacher/salary/statement.pdf?from=&to=`. Ответ — файл `application/pdf`, скачивать с токеном (`fetch` + `Blob`), а не обычной ссылкой.

- Заявка на пробный урок из приложения (`LRN-CAT-010`, `BR-056`): `POST /me/trial-requests {centerId, groupId?, childName, note?}`, `GET /me/trial-requests` со статусом и датой пробного. Экран — работа приложения.
- Исключения расписания (`CTR-SCH-010`): `GET /me/teacher/schedule` и слоты журнала и ученика учитывают каникулы (слота нет), переносы (слот в новый день, поле `movedFrom`) и замены на период (слот у преподавателя замены, у основного его нет; «Начать урок» основного — `409`). Показ метки «Перенесено с …» — работа приложения.
- Входящие приглашения в штат (`SYS-ACC-040`, `BR-041`): `GET /me/invites`, `POST /me/invites/{iid}/accept|decline`; после принятия новая роль появляется в выборе центра и роли при следующем входе.
- Чат (`LRN-CHT-010`, `BR-049`): `GET /me/contacts`, `GET/POST /me/chats`, `GET /me/chats/unread`, `GET/POST /me/chats/{did}/messages` (курсор `before`/`after`, отправка с `Idempotency-Key`), `POST /me/chats/{did}/read`. Новые сообщения — опросом списка или `after` (push-канала нет).
- Профиль (`SYS-ACC-050`, `BR-050`): `GET/PATCH /me/profile`, аватар (`POST /me/profile/avatar` → загрузка по ссылке → `…/{fileId}/confirm`), смена телефона по коду (`POST /me/profile/phone`, `…/phone/confirm`), пароль сотрудника (`POST /me/profile/password`), профиль и фото ребёнка (`/me/children/{sid}/profile`, `/me/children/{sid}/photo`).
- История урока (`LRN-TCH-060`): преподаватель — `GET/PUT /me/teacher/lessons/{id}/story` (только в окне отметок); ученик — `GET /me/stories`, родитель — `GET /me/children/{sid}/stories`; реакция — `PUT/DELETE /me/stories/{storyId}/reaction` (набор `like`, `love`, `clap`, `smile`, `wow`).
- Зарплата преподавателя (`CTR-PAY-040`, `BR-054`): `GET/PUT /me/teacher/payout-method` (только маска), `GET /me/teacher/salary/months?from=&to=` (статусы месяцев), `GET /me/teacher/income-certificate?from=&to=` (данные справки), справка о выплатах в PDF — `GET /me/teacher/salary/statement.pdf?from=&to=`.
- Онлайн-оплата (`CTR-FIN-060`): `POST /me/children/{sid}/charges/{cid}/pay-online` (`Idempotency-Key`) → переход по `redirectUrl` на страницу провайдера; статус — `GET /me/children/{sid}/payment-intents/{iid}`. Кнопку «Оплатить картой» показывать, только если ответ не `409` «не подключена».
- Заявка о переводе (`CTR-FIN-065`, `BR-053`): `POST/GET /me/children/{sid}/transfer-requests` (`Idempotency-Key`, `TX_DUPLICATE` под полем номера), `POST …/{rid}/withdraw`; статусы `pending`, `confirmed`, `rejected` (с причиной), `withdrawn`.
- Награды (`CTR-CIN-020`, `BR-055`): ученик — `GET /me/rewards`, `POST /me/rewards/{rid}/redeem` (`Idempotency-Key`), `GET /me/reward-orders`; родитель — то же под `/me/children/{sid}/…`. Ответ каталога содержит баланс баллов ребёнка.
- Оценки (`BR-051`): `POST/GET /me/ratings` (ученик), `POST/GET /me/children/{sid}/ratings` (родитель) — объект `lesson|course|center`, один раз (`409` на повтор); `GET /me/teacher/ratings` — средние без имён. Ежемесячный опрос (`NpsCard`, `/me/nps`) больше не нужен.
- Достижения (`LRN-PRN-050`, `BR-052`): `GET /me/achievements`, `GET /me/children/{sid}/achievements`, `GET /me/teacher/groups/{id}/achievements?period=`; рассчитываются воркером за прошлый месяц.
- Тесты (`BR-048`): вопросы `single`, `multi`, `short`, одна попытка (`409` на повтор), срок `deadline`, пометка `isExam`; у преподавателя — список тестов группы со сводкой (`GET /me/teacher/groups/{id}/tests`) и результаты учеников (`GET /me/teacher/tests/{id}/results`). Ответ ученика по вопросу — число, массив чисел или строка.
- Домашние задания (`LRN-TCH-050`, `BR-047`): преподаватель — `POST/GET /me/teacher/groups/{id}/homeworks`, `GET /me/teacher/homeworks/{hid}/submissions`, `POST …/submissions/{sid}/review`; ученик — `GET /me/homeworks`, `POST /me/homeworks/{hid}/submit`; родитель — `GET /me/children/{sid}/homeworks`. Файлы сдачи — см. «Файлы сдачи ДЗ» выше (`fileIds` вместо прежнего `fileId`).
- Курсы (`LRN-TCH-030`, `BR-042`, `BR-043`): «Мои курсы» — `GET/POST /me/teacher/courses`, структура — `/courses/{id}/…` (преподаватель правит свои личные курсы), передача в центр — `POST /me/teacher/courses/{id}/transfer`, «Каталог центра» — `GET /me/teacher/catalog`, курс группы — `PUT/DELETE /me/teacher/groups/{id}/course`; у группы `courseId`, `courseTitle`. Ученик получает программу прикреплённого курса группы (`GET /me/materials`). Файлов у материалов по-прежнему нет: только структура (тип, название).
- Занятие по слоту расписания: `POST /me/teacher/groups/{id}/lessons/start {date}` начинает урок по слоту своей группы на сегодня, создавая занятие, если центр его не создал. В `GET /me/teacher/schedule` у такого слота `lessonId: null` — кнопка «Начать урок» вызывает этот маршрут, а не `/me/teacher/lessons/{id}/start`.
- Окно отметок `BR-046`: `PUT /me/teacher/lessons/{id}/attendance` до «Начать урок» отвечает `409 CONFLICT` «Сначала начните урок», после «Закончить урок» + 1 час — `409 CONFLICT` «Журнал занятия закрыт» (время сервера). Занятие в ответах получает `editable` и `editableUntil` (момент закрытия окна у завершённого занятия, иначе `null`): интерфейс показывает режим «только чтение» по этим полям, а не считает окно сам.

## Где смотреть в приложении

API — один `createApi` в `webapp/src/api/baseApi.ts`, эндпоинты — рядом с экранами (`webapp/src/pages/<роль>/api/<роль>Api.ts`), типы — `api/types.ts` там же. Ошибки сервера приходят в виде `{code, message, fields}` и раскладываются по полям через `webapp/src/lib/server-errors.ts`.
