# Web-приложение (`webapp/`) и API: что не готово

Web-приложение преподавателя, ученика и родителя (`webapp/`, `NFR-CLI-020`) работает только с сервером `backend/`, mock-данных нет. Ниже — что уже подключено, чего не хватает на сервере и где приложение отстаёт от сервера. Расхождения кабинетов платформы и центра — `docs/frontend-api-gaps.md`. Доработки по этапам — `docs/plans/v2.20/` (`backend.md`, `webapp.md`).

Состояние:

- **Ученик** — кабинет готов (6 экранов), в «Учёбе» — вкладка «Задания» со сдачей ДЗ, «Награды» за баллы, оценки центра, курса и занятий, истории уроков с реакциями, достижения, «Чаты», профиль (фото, имя, смена номера по коду, язык) и входящие приглашения.
- **Родитель** — главная, «Дети», расписание с посещаемостью и ДЗ ребёнка, «Оплата и баллы» с оплатой баллами ребёнка, оплатой картой и заявками о переводе, «Награды» за баллы ребёнка, оценки центра, курса и занятий, истории уроков с реакциями, достижения, «Чаты», профиль с фото и именем ребёнка и входящие приглашения готовы.
- **Преподаватель** — «Сегодня», журнал занятия, группы (состав, занятия, баллы, тесты, ДЗ и достижения для просмотра), тесты, «Доход», «Материалы» и «Чаты» готовы.

## 1. Уже подключено с сервера

- **Вход:** `POST /auth/login`, `POST /auth/password`, `POST /auth/staff/login`, `POST /auth/staff/password`, `POST /auth/otp/request`, `POST /auth/otp/verify`, `POST /auth/membership`, `GET /me`, обновление токена.
- **Ученик:** `GET /me/schedule` (с `attendance`), `GET /me/materials`, `GET /me/tests`, `GET /me/tests/{id}`, `POST /me/tests/{id}/attempts`, `POST /me/tests/{id}/submit`, `GET /me/points`, `GET /me/finance`, `GET /me/charges`, `POST /me/charges/pay-points` (`Idempotency-Key`), `GET /me/homeworks?show=`, `GET /me/homeworks/{hid}/files/{fid}`, `POST /me/homeworks/{hid}/submit`, `POST /me/files`, `POST /me/files/{fid}/confirm`, `GET /me/rewards`, `POST /me/rewards/{rid}/redeem` (`Idempotency-Key`), `GET /me/reward-orders`, `GET/POST /me/ratings`, `GET /me/stories`, `PUT/DELETE /me/stories/{storyId}/reaction`, `GET /me/achievements`, `GET /me/contacts`, `/me/chats*`, `/me/profile*`, `/me/invites*`.
- **Родитель:** `GET /me/children`, `GET /me/children/{sid}/schedule` (с `attendance`), `GET /me/children/{sid}/points`, `GET /me/children/{sid}/finance`, `GET /me/children/{sid}/charges`, `POST /me/children/{sid}/pay-points` (`Idempotency-Key`), `GET /me/children/{sid}/homeworks?show=`, `POST /me/children/{sid}/charges/{cid}/pay-online` (`Idempotency-Key`), `GET /me/children/{sid}/payment-intents/{iid}`, `GET/POST /me/children/{sid}/transfer-requests` (`Idempotency-Key`), `POST /me/children/{sid}/transfer-requests/{rid}/withdraw`, `GET /me/children/{sid}/rewards`, `POST /me/children/{sid}/rewards/{rid}/redeem` (`Idempotency-Key`), `GET /me/children/{sid}/reward-orders`, `GET/POST /me/children/{sid}/ratings`, `GET /me/children/{sid}/stories`, `PUT/DELETE /me/stories/{storyId}/reaction`, `GET /me/children/{sid}/achievements`, `GET /me/contacts`, `/me/chats*`, `/me/profile*`, `/me/children/{sid}/profile`, `/me/children/{sid}/photo*`, `/me/invites*`.
- **Преподаватель:** `GET /me/teacher/schedule`, `GET /me/teacher/groups`, `GET /me/teacher/groups/{id}`, `GET /me/teacher/lessons/{id}`, `POST /me/teacher/lessons/{id}/start`, `POST /me/teacher/groups/{id}/lessons/start`, `POST /me/teacher/lessons/{id}/finish`, `PUT /me/teacher/lessons/{id}/attendance`, `PUT /me/teacher/lessons/{id}/topic`, `GET /courses/{id}`, `GET /me/teacher/salary/accruals`, `GET /me/teacher/groups/{id}/lessons`, `GET …/point-budget`, `POST …/points`, `GET …/tests`, `GET/POST …/homeworks`, `GET /me/teacher/homeworks/{hid}/submissions`, `POST …/submissions/{sid}/review`, `GET /me/teacher/homeworks/{hid}/files/{fid}`, `GET …/achievements`, `POST /me/teacher/tests`, `GET /me/teacher/tests/{id}`, `GET /me/teacher/tests/{id}/results`, `PATCH /me/teacher/tests/{id}/settings`, `POST /me/teacher/groups/{id}/tests/from-course`, `PUT /courses/{id}/materials/{matid}/quiz`, `GET /me/teacher/salary/months`, `GET /me/teacher/salary/payouts`, `GET /me/teacher/income-certificate`, `GET /me/teacher/salary/statement.pdf`, `GET/PUT /me/teacher/payout-method`, `GET /me/teacher/ratings`, `GET/POST /me/teacher/courses`, `POST /me/teacher/courses/{id}/transfer`, `GET /me/teacher/catalog`, `PATCH /courses/{id}`, `POST/PATCH/DELETE /courses/{id}/modules…`, `POST/PATCH/DELETE /courses/{id}/lessons…`, `POST/DELETE /courses/{id}/materials…`, `PUT/DELETE /me/teacher/groups/{id}/course`, `GET/PUT /me/teacher/lessons/{id}/story`, `GET …/achievements?period=`, `GET /me/contacts`, `GET/POST /me/chats`, `GET /me/chats/unread`, `GET/POST /me/chats/{did}/messages`, `POST /me/chats/{did}/read`.
- **Общее:** `GET /me/notifications`.

## 2. Есть на сервере, но не подключено в приложении

- Заявка на пробный урок из приложения (`LRN-CAT-010`, `BR-056`): `POST /me/trial-requests {centerId, groupId?, childName, note?}`, `GET /me/trial-requests` со статусом и датой пробного. Экран — работа приложения.
- Пароль сотрудника (`SYS-ACC-050`): `POST /me/profile/password {currentPassword, newPassword}` — для преподавателя, вошедшего по логину; у такого входа нет аккаунта, и остальной профиль (`/me/profile`) ему недоступен (`403`). Экран смены пароля в приложении не подключён.

## 3. Чего не хватает на сервере

### 3.1 Для работающих сейчас сценариев

| Пробел | Что не так | Этап `backend.md` |
|:--|:--|:--|
| Шкала оценки у задания | `GET …/homeworks` и `GET /me/teacher/homeworks/{hid}/submissions` не отдают текущую шкалу центра (`BR-057`), а у сдачи `gradeScale` заполнен только после оценки. Приложение берёт шкалу из занятия задания (`GET /me/teacher/lessons/{id}`); у задания без занятия оценка вводится числом, границы проверяет сервер (`400 fields.grade`) | — |
| Обложка курса | У курсов без загруженной обложки `cover` — путь ресурса кабинета центра (`src/assets/courses/*.jpg`), а не ссылка: Web-приложение показывает заглушку | — |
| Направления курса | Нет маршрута со списком направлений: список из пяти направлений сервера повторён в приложении (`lib/courses.ts`); новое направление на сервере потребует правки приложения | — |
| Шкала у достижения «Лучший в группе» | `value` — средний балл журнала без шкалы (`BR-057`): за месяцы со шкалой 100 приходит «96,67», со шкалой 5 — «4,8», и приложение не может подписать «из 5» или «из 100» | — |
| Пустой диалог в списке | `POST /me/chats` создаёт диалог, но `GET /me/chats` не отдаёт диалоги без сообщений, а маршрута одного диалога нет: имя собеседника приложение передаёт при переходе из «Нового чата»; после перезагрузки страницы пустого диалога в шапке — «Диалог» | — |
| Карточка задания | Нет `GET /me/teacher/homeworks/{hid}`: экран проверки находит задание в списке группы (`pageSize=100`); задание за пределами первых 100 откроется как «Задание не найдено» | — |
| Пометка «Экзамен» теста у ученика | `GET /me/tests` и `GET /me/tests/{tid}` отдают срок (`deadline`), но не `isExam` (`BR-048`): экзамен в списке ученика не отличить | — |
| Пробное занятие | По `BR-051` пробное занятие не оценивается, но в журнале нет признака пробного занятия или ученика-гостя: `POST /me/ratings` и `POST /me/children/{sid}/ratings` проверяют только, что занятие проведено и относится к группе ученика, и приложение показывает «Оценить занятие» у любого проведённого занятия | — |
| Истории урока без аккаунта | `GET /me/stories` и реакции требуют аккаунт (`403` «Нужен вход ученика или родителя»): ученик, вошедший по логину и паролю теневого профиля (`BR-036`), видит вместо ленты ошибку доступа | — |
| Неверный код смены номера | `POST /me/profile/phone/confirm` на неверный код отвечает `401 UNAUTHORIZED`, как на истёкшую сессию. Приложение для этого запроса не обновляет токены и не выходит (`extraOptions.keepSession`); по смыслу подходит `400` с `fields.code` | — |
| Неверный текущий пароль | `POST /me/profile/password` на неверный текущий пароль отвечает `401 UNAUTHORIZED` с текстом «Неверный логин или пароль», как на истёкшую сессию. Приложение для этого запроса не обновляет токены и не выходит (`extraOptions.keepSession`) и показывает «Неверный текущий пароль» под полем; по смыслу подходит `400` с `fields.currentPassword`. Побочный эффект: истёкший access-токен здесь не обновляется, и смена пароля после долгого простоя покажет ту же ошибку | — |
| Администратор для чата | Нет признака «контакт для вопросов центра»: «Написать администратору» выбирает в `GET /me/contacts` администратора активного центра (иначе владельца) по первому имени; при нескольких администраторах выбор не управляется центром | — |
| Доход за период | `GET /me/teacher/salary/accruals` — только за один месяц: разбивка по схемам за квартал или год собирается из 3–12 параллельных запросов | — |
| Удаление фото ребёнка | Для фото ребёнка есть загрузка и замена (`/me/children/{sid}/photo`), но нет удаления: родитель может заменить фото, а убрать — нет | — |

## 4. Приложение отстаёт от сервера

Расхождений нет: приложение отстаёт от сервера только неподключёнными маршрутами (раздел 2).

## Где смотреть в приложении

API — один `createApi` в `webapp/src/api/baseApi.ts`, эндпоинты — рядом с экранами (`webapp/src/pages/<роль>/api/<роль>Api.ts`), типы — `api/types.ts` там же. Ошибки сервера приходят в виде `{code, message, fields}` и раскладываются по полям через `webapp/src/lib/server-errors.ts`.
