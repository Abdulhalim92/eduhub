# План: Web-приложение (`webapp/`) под спецификацию 2.21

`webapp/` — React 19 + Vite + RTK Query, PWA для преподавателя, ученика и родителя (смартфон в первую очередь, ru и tg, данные только с `backend/`). Экраны берутся из `mobile/` как образец структуры: состав экрана, порядок блоков, состояния. Оформление — токены и компоненты `webapp/` (как в `frontend/`), не тема `mobile/`.

**Статус.** Бэкенд закрыл все этапы B0–B16 (`backend.md`), поэтому ни один этап ниже не ждёт сервер. Первым переносится кабинет преподавателя: W0 → W1 → W2 → W3 с W13 → преподавательская часть W6, W7, W11, W12, W14. Затем родитель (W4) и ученик (W5, ученические части W6–W12, W15).

## Что есть сейчас

| Область | Файлы |
|:--|:--|
| Маршруты и меню | `webapp/src/app/router.tsx` (ученик — 6 экранов; родитель — главная, «Дети», расписание и «Оплата и баллы» поверх общего модуля `pages/learner/`; преподаватель — «Сегодня», журнал занятия, группы, конструктор и результаты теста, «Доход», 2 заглушки `Soon`), `app/navigation.ts`, `RequireSession.tsx` |
| API | `webapp/src/api/baseApi.ts` (теги `Me, Charges, Points, Finance, Tests`, обновление токена по 401, `Accept-Language`), `api/errors.ts`, `lib/server-errors.ts`, `lib/submit-form.ts` |
| Вход | `pages/auth/api/authApi.ts` (`/auth/login`, `/auth/password`, `/auth/otp/*`, `/auth/membership`, `GET /me`), `pages/auth/login/Login.tsx`, `SmsLoginForm.tsx` |
| Ученик | `pages/student/api/studentApi.ts` (`/me/schedule`, `/me/materials`, `/me/tests*`, `/me/points`, `/me/finance`, `/me/charges`, `/me/charges/pay-points`, `/me/nps`); экраны `home/`, `study/`, `tests/`, `finance/` |
| Общее | `pages/notifications/`, `pages/profile/Profile.tsx` (только `GET /me` и смена членства) |
| Компоненты | `global/components/` (`Page`, `Panel`, `Pager`, `filters.tsx`, `list-states.tsx`, `QueryError`, `Segmented`, `StatTile`, `StatusBadge`, `FormDialog`, `Field` и др.), `components/ui/`, хуки `use-url-filters`, `use-debounce` |
| i18n | `src/i18n/locales/ru.ts` (эталон), `tg.ts` (та же структура; расхождение ключей — ошибка компиляции) |

Нет: API и экранов родителя, кабинета преподавателя, `MonthPicker` (есть в `frontend/src/global/components/MonthPicker.tsx`). `webapp/README.md` устарел: пишет, что на сервере нет роли `teacher`.

## Сервер: что отдаёт для клиента

Сводка по маршрутам — `docs/webapp-api-gaps.md`; контракт — `docs/tz/50-api.md`. Для преподавателя на сервере 38 маршрутов `/me/teacher/*`, плюс курсы (`/courses/:id/…`), чат (`/me/chats*`), профиль (`/me/profile*`) и файлы (`/me/files*`).

| Правило | Что делает сервер | Что делает клиент |
|:--|:--|:--|
| Окно отметок `BR-046` | Отметки, тема и история принимаются только у начатого занятия и до окончания + 1 час; иначе `409` («Сначала начните урок», «Журнал занятия закрыт»). У занятия поля `editable`, `editableUntil` | Режим «только чтение» и баннер — по `editable`; окно сам не считает |
| Занятие по слоту `B16` | `POST /me/teacher/groups/:id/lessons/start {date}` создаёт занятие по слоту сегодня и начинает его; в расписании у такого слота `lessonId: null` | «Начать урок» у слота без занятия вызывает этот маршрут |
| Шкала оценок `BR-057` | Шкала центра (5 или 100) — `gradeScale` в ответе `GET /me/teacher/lessons/:id`; у оценки — шкала, по которой она поставлена | Поле оценки по `gradeScale` занятия; старые оценки — по своей шкале |
| Тема занятия `BR-059` | `PUT /me/teacher/lessons/:id/topic {topic, courseItemId}`; по `courseItemId` подставляется название урока программы | Выбор темы из программы курса группы или свой текст |
| Тесты `BR-048` | Вопросы `single`, `multi`, `short`; одна попытка; `deadline`, `isExam`; список тестов группы со сводкой и результаты учеников | Конструктор трёх типов; результаты только просмотр |
| Деньги `BR-027` | Сомони числом с двумя знаками | Показ всегда с двумя знаками; сложение в дирамах |

## Общее для всех этапов

Состояния загрузки, пустое и ошибки; ошибки `{code, message, fields}` под полями; списки длиннее 10 — фильтры в URL, «Сбросить фильтры», `Pager` по 10; цвета только токенами; без `innerHTML`; строки в `ru.ts` и `tg.ts` (тексты tg вычитывает носитель языка); у мутаций с деньгами и баллами — `Idempotency-Key`.

## Кабинет преподавателя

### W0. Общая подготовка (S) — выполнено
- **Деньги:** всегда два знака после запятой («297,50 сомони», «900,00 сомони»), как в `frontend/`; сложение на клиенте — в дирамах (×100 с округлением); общий разбор ввода суммы (запятая или точка, не больше двух знаков, иначе ошибка под полем). Сейчас `formatMoney` (`webapp/src/lib/format.ts`) показывает 297.5 как «297,5».
- **Ключ идемпотентности:** создаётся при открытии формы платежа или начисления, переиспользуется при повторе после сетевой ошибки, новый — после успеха или отмены.
- **Вход сотрудника по паролю:** переключатель «Я сотрудник центра» на форме входа по паролю → `POST /auth/staff/login`, смена временного пароля — `POST /auth/staff/password` (ответы того же формата, что `/auth/login`); `mustChange` как сейчас.
- **Типы:** `Charge.coinRate`, `Charge.maxPoints`; `kind` в записях баллов.
- **Теги RTK Query:** `TeacherSchedule`, `TeacherLesson`, `TeacherGroup`, `PointBudget`, `TeacherTests`, `Homework`, `Courses`, `Salary`, `Chats`, `Children`.
- **Убрать:** `NpsCard`, `sendNps` — ежемесячный опрос исключён (`LRN-PRN-040`), маршрут `/me/nps` на сервере ещё есть.
- **Меню преподавателя** (`navigation.ts`, не больше пяти пунктов): «Сегодня», «Группы», «Материалы», «Чаты», «Доход»; профиль — по аватару в шапке.
- **Документы:** `webapp/README.md` (роль `teacher` и маршруты есть); допущение о целых сомони убрать из `docs/tz/50-api.md` и шапки `pages/student/api/types.ts`.
- **Готово, когда:** «297,50 сомони» показано верно; ввод «52,555» отклонён; `demo_teacher` входит в `/teacher`; NPS-карточки нет.

### W1. «Сегодня» и занятие (L) — выполнено
- Маршруты `/teacher`, `/teacher/lessons/:id`; эндпоинты `GET /me/teacher/schedule?from&to`, `GET /me/teacher/lessons/:id`, `POST /me/teacher/lessons/:id/start`, `POST /me/teacher/groups/:id/lessons/start`, `POST …/finish`, `PUT …/attendance`, `PUT …/topic`.
- Логика из `mobile/lib/core/journal/`: `lesson_timer.dart` (прошло, план, превышение), `lesson_finish_summary.dart` (сводка перед завершением); теги замечаний — `features/teacher/behavior_tags.dart`. Окно отметок — по `editable` с сервера, не по `lesson_window.dart`.
- Экраны по образцу `features/teacher/today_screen.dart`, `lesson_journal_screen.dart`, `lesson_finish_screen.dart`: занятия дня и недели, метка «Перенесено с …» (`movedFrom`), журнал (статус, опоздание, оценка по `gradeScale`, теги), тема из программы курса группы или своим текстом.
- Состояния: слот без занятия — «Начать урок» через слот группы; не начато — только чтение; вне окна — баннер «Журнал только для чтения»; `409` — сообщение сервера. Отметки сохраняются одним запросом по кнопке.
- Готово: критерии `LRN-TCH-010`; повторное «Начать» не меняет время; после «Закончить» — «Проведён» и фактическая длительность; после окна правка отклоняется сервером и интерфейс показывает только чтение.

### W2. Группы, баллы, тесты (M) — выполнено
- Маршруты `/teacher/groups`, `/teacher/groups/:id` (вкладки «Состав», «Занятия», «Баллы», «Тесты», «ДЗ», «Достижения»), `/teacher/tests/new?groupId=`, `/teacher/tests/:id`.
- Эндпоинты `GET /me/teacher/groups[/:id]`, `GET …/lessons?from&to`, `GET …/point-budget`, `POST …/points` (свой `Idempotency-Key` на ученика), `GET …/tests`, `POST /me/teacher/tests`, `GET /me/teacher/tests/:id`, `GET /me/teacher/tests/:id/results`.
- Пакетное начисление — последовательными запросами с остатком после каждого ответа и итогом «начислено N из M»; при ошибке бюджета остальные не отправляются (образец — `group_points_batch_sheet.dart`).
- Конструктор теста (`quiz_builder_screen.dart`): вопросы `single`, `multi`, `short`, срок, «Экзамен», привязка к занятию. Ручной проверки ответов нет.
- Состав без телефонов, долгов и фото детей (`BR-050`).

### W3 и W13. Доход и выплаты (M) — выполнено
- `/teacher/income?period=YYYY-MM`; переключатель месяца стрелками (в `webapp/` нет Ant Design, поэтому `MonthPicker` из `frontend/` не копируется); разметка по образцу `frontend/src/pages/center/salary/components/AccrualsList.tsx`, `EntriesList.tsx` и `mobile` `salary_screen.dart`, `income_tab_view.dart`.
- Эндпоинты: `GET /me/teacher/salary/accruals?period=`, `GET /me/teacher/salary/payouts`, `GET /me/teacher/salary/months?from&to` (статусы месяцев с сервера), `GET /me/teacher/income-certificate?from&to`, `GET /me/teacher/salary/statement.pdf?from&to` (скачивание `fetch` + `Blob` с токеном), `GET/PUT /me/teacher/payout-method`, `GET /me/teacher/ratings`.
- Способ получения: показ только маской (`BR-054`), полные реквизиты вводятся, но обратно не показываются.
- Графики дохода по месяцам — по образцу `features/teacher/income_charts/`, цвета токенами.

### W6. ДЗ: преподаватель (M) — выполнено
- Вкладка «ДЗ» группы и очередь проверки: `POST/GET /me/teacher/groups/:id/homeworks`, `GET /me/teacher/homeworks/:hid/submissions`, `POST …/submissions/:sid/review`, файлы сдачи — `GET /me/teacher/homeworks/:hid/files/:fid` → `{url}`.
- Режим сдачи, срок, `acceptLate`; оценка по шкале центра или «Сдал/Не сдал» (`BR-047`, `BR-058`).
- Экран проверки — `/teacher/groups/:gid/homeworks/:hid`. Отдельного `GET` задания и шкалы в DTO задания нет: задание берётся из списка группы, шкала — из занятия задания (`docs/webapp-api-gaps.md`, раздел 3.1).

### W7. Курсы и материалы: преподаватель (L) — выполнено
- Раздел «Материалы»: «Мои курсы» (`GET/POST /me/teacher/courses`), структура курса (`/courses/:id/modules`, `/lessons`, `/materials`), «Каталог центра» (`GET /me/teacher/catalog`), передача в центр (`POST /me/teacher/courses/:id/transfer`), курс группы (`PUT/DELETE /me/teacher/groups/:id/course`).
- У материалов только структура (тип, название): файлов и версий нет.
- Маршруты: `/teacher/materials` (вкладки в `?tab=`), страница курса `/teacher/materials/courses/:id`; курс группы — в шапке карточки группы. Переданная в центр копия появится в «Каталоге центра» преподавателя, только когда центр откроет к ней доступ (`BR-043`).

### W11, W12. История урока и достижения группы (S) — выполнено
- История в журнале идущего занятия: `GET/PUT /me/teacher/lessons/:id/story` (только в окне отметок).
- Вкладка «Достижения» группы: `GET /me/teacher/groups/:id/achievements?period=`.

### W14. Чат (L) — выполнено
- Раздел «Чаты»: `GET/POST /me/chats`, `GET/POST /me/chats/:did/messages`, `POST /me/chats/:did/read`, `GET /me/chats/unread` (счётчик в меню); новые сообщения — опросом; только текст (`BR-049`).
- Модуль `pages/chats/` общий для ролей (адрес раздела — параметр `base`): ученическая и родительская части W14 — маршрут и пункт меню.

## Родитель и ученик

### W4. Родитель: дети, посещаемость, финансы, оплата баллами (M) — выполнено
- `/parent`, `/parent/children`, `/parent/schedule`, `/parent/finance`; ребёнок выбирается переключателем над содержимым экрана и хранится в `?child=`.
- `GET /me/children`, `GET /me/children/:sid/schedule` (поле `attendance`), `/finance`, `/charges`, `POST /me/children/:sid/pay-points` (`Idempotency-Key`).
- `ScheduleWeek`, `Charges`, `Receipts`, `PayPointsDialog` — вынести из `pages/student/` в общий модуль с параметром источника данных.
- Ключ запроса включает `sid`; чужой `sid` — «Ребёнок не найден».
- Готово: у родителя `+992900000002` переключаются двое детей; оплата баллами в пределах `maxPoints`; повтор с тем же ключом не списывает дважды.

### W5. Ученик: приведение к 2.21 (S) — выполнено
- После сдачи теста нет повторной попытки; оплата баллами подставляет `maxPoints` и шаг `coinRate`; история баллов показывает вид записи; деньги — по W0; программа курса — по прикреплённому курсу группы (`GET /me/materials`).

### W6–W15: ученическая и родительская части

| Этап | Содержание | Маршруты | Размер |
|:--|:--|:--|:--|
| W6. Домашние задания (`BR-047`, `BR-058`) — выполнено | Ученик: сдача текста и до 3 файлов, пересдача до проверки, «Сдано после срока» (вкладка «Задания» в «Учёбе»). Родитель: задания и оценки детей (вкладка «Задания» в расписании) | `GET /me/homeworks`, `POST /me/homeworks/:hid/submit`, `/me/files*`, `GET /me/children/:sid/homeworks` | L |
| W8. Онлайн-оплата и заявка о переводе (`CTR-FIN-060/065`, `BR-053`) — выполнено | Карта — если центр подключил эквайринг; перевод — номер транзакции, 4 цифры, дата, статусы, отзыв; у ученика кнопок нет (`BR-036`) | `/me/children/:sid/charges/:cid/pay-online`, `/payment-intents/:iid`, `/transfer-requests*` | L |
| W9. Награды (`CTR-CIN-020`, `BR-055`) — выполнено | Каталог, обмен, заказы | `/me/rewards*`, `/me/reward-orders`, `/me/children/:sid/rewards*`, `/me/children/:sid/reward-orders` | M |
| W10. Оценка один раз (`LRN-PRN-040`, `BR-051`) — выполнено | Занятие, курс, центр; «Вы уже оценили» | `/me/ratings`, `/me/children/:sid/ratings` | M |
| W11. История урока (`LRN-TCH-060`) — выполнено | Лента и реакции | `/me/stories`, `/me/children/:sid/stories`, `/me/stories/:sid/reaction` | M |
| W12. Достижения (`LRN-PRN-050`) — выполнено | Ученик, родитель | `/me/achievements`, `/me/children/:sid/achievements` | S |
| W14. Чат (`LRN-CHT-010`, `BR-049`) — выполнено | Ученик и родитель — контакты с общим центром | `/me/chats*` | M |
| W15. Профиль и приглашения (`SYS-ACC-050`, `SYS-ACC-040`, `BR-050`) — выполнено | Фото, имя, язык, пароль, телефон с кодом, фото ребёнка; входящие приглашения | `/me/profile*`, `/me/children/:sid/photo*`, `/me/invites*` | M |

Не переносятся из `mobile/`: QR-отметка, инциденты, версии и файлы материалов, ручная проверка ответов теста, ежемесячный NPS, серии дней и лиги, настройки уведомлений, экран помощи, `admin/*`, шаг оплаты наличными.

## Проверка каждого этапа

1. Из `webapp/`: `npm run build` (включая совпадение ключей `ru.ts`/`tg.ts`), `npm run lint`.
2. Ручной прогон на стеке `docker compose` (API `:8080`, демо-данные сида) и `npm run dev` в `webapp/` (порт 5174): ширина смартфона и от 1024 px; пустое, загрузочное и ошибочное состояния; скриншоты ключевых экранов.
3. Демо-учётки — `backend/README.md`, раздел «Демо-доступ»: преподаватель `demo_teacher` (пароль) или по SMS; ученики `+992900000001`, родители `+992900000002`; SMS-код — из лога API (`otp (dev stub)`).
4. Автотестов нет: шаги ручной проверки записываются в описание правки; если экран не открывался — сказать прямо.
5. После этапа — строки этапа в `docs/webapp-api-gaps.md` переводятся в «подключено».

## Риски

- Пакетное начисление баллов не атомарно — показывать итог по каждому ученику.
- Суммирование денег — только в дирамах.
- Вход по SMS упирается в ограничение частоты (`429 LOCKED`).
- Копии компонентов `frontend/` и `webapp/` (`MonthPicker`, `format.ts`) синхронизируются вручную.
- Кабинет преподавателя большой (в `mobile/` — около 90 экранов и виджетов): переносятся структура и сценарии, а не каждый виджет; экраны без серверного API не переносятся.
