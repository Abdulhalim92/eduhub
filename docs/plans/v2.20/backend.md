# План: бэкенд (`backend/`) под спецификацию 2.20

**Статус: закрыт (спецификация 2.21).** Все этапы выполнены; итог — раздел «Закрыто» в конце документа.

Цель — закрыть серверные пробелы спецификации 2.20, чтобы `webapp/` (преподаватель, ученик, родитель), `frontend/` (кабинет центра) и `mobile/` получали реальные данные вместо моков. После каждого этапа демо-данные из `mobile/lib/data/repositories/mock_seed_*.dart` переносятся в `backend/cmd/seed/demo_*.go` с приведением к правилам сервера.

**Основа плана.** Сверено по коду: реестр маршрутов `docs/tz/50-api.md` (237 маршрутов), последняя миграция `0060_drop_money_diram_columns`, `journal/teacher.go` (`StartLesson`, `FinishLesson`, `TeacherSetAttendance`), `journal/attendance.go` (`setAttendance`), `cabinet/rewards.go` и `cabinet/model.go` (`Reward`), `acquiring/service.go`, `pkg/secretbox/secretbox.go`, миграция `0056_staff_account`, `backend/cmd/seed/demo_*.go`.

**Не проверено, читается перед стартом этапа:** схема курсов `marketplace` (`content.go`, `program.go`, миграция `0003`), тесты (`journal/tests.go`, `student/tests.go`), модуль `notify`, реквизиты p2p в `cashier/payments.go`, хранение шкалы оценок центра, тексты `CTR-GRP-010`, `CTR-SCH-010`, `CTR-STF-010`, `CTR-CRM-010`. Если факт расходится с планом — этап перепланируется.

## Ограничения

- **Деньги** (`.claude/rules/money.md`): `money.Somoni`, `NUMERIC(14,2)` с суффиксом `_somoni`, сомони с двумя знаками в API; мутация и проводка — одна транзакция; `Idempotency-Key` на денежных и балльных мутациях; вебхук — дедупликация по id события и проверка подписи до записи; сторно вместо удаления; аудит каждого денежного действия.
- **Баллы** — лоты FIFO по сроку (`BR-030`) с `FOR UPDATE`; механизм есть в `cashier/points.go` (миграции `0022_point_lots`, `0023_lot_burned`).
- **Миграции** — UP и DOWN, без простоя; `CREATE INDEX CONCURRENTLY` — отдельным файлом (образец `0051_groups_branch_id_idx`, `0057_staff_account_idx`); без `ADD COLUMN NOT NULL` без DEFAULT; нумерация с `0061`.
- **Ошибки** — `{code, message, fields}` через `apierr` и `httpx.ShouldBindJSON` / `httpx.BindError`; чужой объект — `404`; центр и роль только из токена.
- **Секреты** (`NFR-SEC-040`) — только `pkg/secretbox` (`Seal`/`Open`, как в `acquiring/service.go`).
- **Время** окна отметок — только серверное, через `internal/clock`.
- **Производительность**: p95 ≤ 300 мс при ~10 000 пользователей; списки по 10.

## Архитектура

Модульный монолит `backend/internal/modules/<module>`, handler → service → repository.

| Модуль | Состояние | Содержимое |
|:--|:--|:--|
| `courses` | новый | Личные курсы преподавателя, разрешения `BR-043`, курс группы `BR-042`; курсы центра и платформы остаются в `marketplace` |
| `journal` | расширяется | Окно отметок, домашние задания, истории урока |
| `messaging` | новый | Чат; не зависит от `auditlog`, тексты в лог не пишет |
| `identity` | расширяется | Приглашения в штат, профиль, смена телефона |
| `cabinet` | расширяется | Каталог наград и заказы |
| `feedback` | новый | Оценки `BR-051`; существующий `nps` не ломается |
| `achievements` | новый | Ежемесячная задача в `internal/scheduler` |
| `acquiring` | расширяется | Инициация оплаты родителем, общий адаптер |
| `cashier` | расширяется | Заявки о переводе, способ получения зарплаты, отметка выплаты, справка о доходе |

Межмодульные вызовы — через узкие интерфейсы у потребителя: `PaymentRecorder` (есть), `PointsSpender`/`PointsRefunder` из `cashier`, `GradeScale` из `centers`, `GroupAccess` из `journal`.

Валидация: синтаксис (обязательность, формат, enum, длина, не больше двух знаков у суммы) — в DTO; семантика (статусы, окна, принадлежность, лимиты, остатки) — только в service. Необязательные поля: в PATCH `*T` (`nil` — не менять), в ответах `null`, слайсы — `[]`.

Уведомления — через `notify`, на языке получателя, после коммита: новое сообщение (без текста), приглашение в штат, низкая оценка, проверено ДЗ, решение по заявке о переводе, выдача заказа награды.

## Инвентаризация

| Функция | Требования | Есть в `backend/` | Пробел |
|:--|:--|:--|:--|
| Курсы центра и платформы | `PLT-MKT-090`, `PLT-MKT-100` | `marketplace/*`; `/centers/:id/courses*`, `/courses/:id/{modules,lessons,materials}` (superadmin, center_admin) | Типы материалов `LRN-TCH-030`; чтение для преподавателя |
| Личные курсы преподавателя | `LRN-TCH-030` | нет | CRUD `/me/teacher/courses`, передача в центр |
| Разрешения на курсы | `BR-043` | нет | Таблица и маршруты |
| Курс группы | `BR-042`, `CTR-GRP-010`, `Q-043` | нет | Прикрепление, замена, открепление, копирование ДЗ и тестов |
| Приглашения в штат | `BR-041`, `SYS-ACC-040` | `staff.account_id` (`0056`), `POST/DELETE /centers/:id/staff`, приостановка (`0053`) | Статусы приглашения, маршруты, задача истечения, резерв места по лимиту |
| Окно отметок | `BR-046` | `StartLesson`/`FinishLesson`, `started_at` (`0058`) | **`setAttendance` окно не проверяет;** центр проводит занятие и ставит отметки через `PATCH /centers/:id/lessons/:lid` и `PUT .../attendance` без «Начать урок»; оценка проверяется как 0..100, а не по шкале центра |
| Исключения расписания, аудитории | `CTR-SCH-010` | `cabinet/schedule.go` | Аудитории, переносы, замены на период, каникулы |
| Домашние задания | `LRN-TCH-050`, `BR-047` | нет | Целиком |
| Тесты с автопроверкой | `BR-048` | `journal/tests.go`, `student/tests.go`, `/me/tests/:tid/submit`, `/me/teacher/tests` | Одна попытка, срок, «Экзамен», типы вопросов, балл в журнал (сверить) |
| История урока | `LRN-TCH-060` | нет | Целиком |
| Чат | `LRN-CHT-010`, `BR-049` | нет | Модуль `messaging` |
| Профиль | `SYS-ACC-050`, `BR-050` | `identity/otp.go` (`cabinet/profile.go` — профиль центра) | Аватар, имя, язык, пароль, смена телефона, фото ребёнка |
| Каталог наград | `CTR-CIN-020`, `BR-055` | `Reward{Name, Category, Price, Status}`, CRUD `/centers/:id/rewards` | Остаток, описание, картинка, заказы, обмен, выдача, отмена; маршруты ученика и родителя |
| Оценка один раз | `LRN-PRN-040`, `BR-051` | `nps` (ежемесячный опрос) | Оценки занятия, курса, центра; тревога директору |
| Достижения | `LRN-PRN-050`, `BR-052` | `internal/scheduler` | Таблица, задача, маршруты |
| Онлайн-оплата родителем | `CTR-FIN-060`, `INT-ACQ-010` | `acquiring/*`: подключения (`secretbox`), вебхук HMAC, `StubProvider`, unmatched | Инициация платежа, связь «намерение → начисление», формат вебхука из конфигурации |
| Заявка о переводе | `CTR-FIN-065`, `BR-053` | p2p с уникальной транзакцией (`0017_p2p`) | Сущность, очередь, маршруты |
| Зарплата: способ, выплата | `CTR-PAY-040`, `BR-054` | `cashier/salary.go`, `salary_self.go`, `/centers/:id/salary/payouts`, `/me/teacher/salary/*` | Реквизиты (шифрование), подтверждение выплаты, частичные выплаты, статус месяца |
| Справка о доходе | `SYS-DOC-010`, `BR-061` | `documents` (PDF) | Выполнено |
| Пробные уроки | `CTR-CRM-010`, `BR-056` | `catalog/leads.go`, `/centers/:id/leads/:lid/:action` | Ждёт решения |

## Уже есть, клиенты не подключены (бэкенд не меняется)

- **Преподаватель:** `GET /me/teacher/schedule`, `/me/teacher/groups`, `/groups/:id`, `/groups/:id/lessons`; `GET /me/teacher/lessons/:id`, `POST .../start`, `POST .../finish`, `PUT .../attendance`; `GET /me/teacher/groups/:id/point-budget`, `POST .../points` (`Idempotency-Key`); `POST /me/teacher/tests`, `GET /me/teacher/tests/:id`; `GET /me/teacher/salary/accruals?period=`, `GET /me/teacher/salary/payouts`; вход `POST /auth/staff/login`, `/auth/staff/password`.
- **Ученик:** `/me/schedule`, `/me/charges`, `POST /me/charges/pay-points`, `/me/finance`, `/me/points`, `/me/tests*`, `/me/materials`, `/me/nps`, `/me/notifications`.
- **Родитель:** `/me/children`, `/me/children/:sid/{charges,finance,schedule,nps}`, `POST /me/children/:sid/pay-points`.
- **Кабинет центра:** `/centers/:id/groups*`, `/staff*`, `/students*`, `/charges*`, `/payments*`, `/cash/*`, `/salary/*`, `/expenses*`, `/discount-*`, `/rewards`, `/coin-rules*`, `/files*`, `/leads*`, `/acquiring/connections`, `/acquiring/unmatched`, журнал `/centers/:id/lessons/*`.

## Порядок работы в каждом этапе

1. Контракт в `docs/tz/50-api.md` (реестр — `python3 docs/postman/generate.py`) и таблицы в `docs/tz/20-data-model.md`.
2. Миграции.
3. Падающий тест с ID правила в имени.
4. Сервис, затем handler.
5. Сидер.
6. Документация: `python3 docs/postman/check_api_sync.py`, `python3 docs/db/tools/build.py`, `docs/frontend-api-gaps.md`, `docs/mobile/README.md`, `docs/tz/85-traceability.md`.
7. Проверка: `go build ./...`, `go vet ./...`, `go test ./... -race -count=1`, `golangci-lint run`, `govulncheck ./...`.

Один пункт ниже — одна задача для исполнителя.

## Этапы

### B2. Окно отметок `BR-046` (S) — выполнено

Требования: `LRN-TCH-010`, `LRN-TCH-020`, `BR-046`. Миграции не нужны (`0058_lesson_started_at`, `conducted_at`).

Контракт: `PUT /me/teacher/lessons/:id/attendance` вне окна — `409 CONFLICT` «Журнал занятия закрыт»; `GET /me/teacher/lessons/:id` получает `editable` и `editableUntil`; `PATCH /centers/:id/lessons/:lid` не переводит занятие в «Проведён»; `PUT /centers/:id/lessons/:lid/attendance` для администратора — `403 FORBIDDEN` (занятие проводится только из кабинета преподавателя). **Требует подтверждения:** меняет поведение `frontend/`.

1. `journal/window.go` — чистая функция `MarksWindow(lesson, now) (open, until)`: не начато — закрыто; идёт — открыто; завершено — до `conducted_at + 1h`. Табличный `TestBR046_MarksWindow` (границы 15:40 / 16:05), все `nil`-ветки.
2. `journal/attendance.go` — проверка окна через `clock`; оценка по шкале центра (5 или 100) вместо `0..100`. Если шкала в `centers` не хранится — новый `Q-NNN`. Тесты `TestBR046_AttendanceRejectedBeforeStart`, `TestBR046_AttendanceRejectedAfterWindow`.
3. `journal/lessons.go`, `handler.go` — закрыть проведение и отметки администратором, оставить чтение. `TestBR046_CenterCannotConduct`; без `started_at` зарплата не начисляется.
4. `journal/teacher.go` — `editable`, `editableUntil` в DTO.

Сидер: `started_at` у прошедших демо-занятий (`demo_learning.go`, `mock_seed_lessons.dart`). Зависимостей нет.

### B1. Курсы: личные, разрешения, курс группы, материалы (L) — выполнено

Принят вариант A: личный курс — строка `courses` с `owner_staff_id` (миграции `0066`–`0071`, включая замену уникальности названия); структура — общими маршрутами `/courses/:id/*`; таблица `group_materials` и копирование ДЗ и тестов курса в группу перенесены в B3. Первый свободный номер миграции — `0072`.

Исходная постановка:

Требования: `LRN-TCH-030`, `PLT-MKT-090`, `PLT-MKT-100`, `CTR-GRP-010`, `BR-042`, `BR-043`, `BR-016`, `Q-043`. До начала — прочитать схему курсов: **вариант A (рекомендован)** — расширить существующую таблицу курсов владельцем; вариант B — отдельные `teacher_courses*`.

Миграции (вариант A, имена уточнить):
- `0061_course_owner` — `courses.owner_kind` (`platform`, `center`, `teacher`), `owner_center_id`, `owner_staff_id`, CHECK согласованности, backfill собственных курсов центра.
- `0062_course_structure` — у `materials`: `kind` (`note`, `video`, `homework`, `test`, `practice`, `pdf`, `slides`, `audio`, `link`), `file_id`, `url`, `lesson_id`.
- `0063_course_permissions` — `course_permissions(center_id, course_id, staff_id, granted_by, created_at, UNIQUE(center_id, course_id, staff_id))`.
- `0064_group_course` — `groups.course_id`, `group_materials` (собственные материалы группы и копии ДЗ и тестов курса).
- `0065_group_course_idx` — индексы `CONCURRENTLY`.

| Метод и путь | Роли | Назначение |
|:--|:--|:--|
| `GET/POST /me/teacher/courses`, `GET/PATCH/DELETE /me/teacher/courses/:cid` | teacher | Личные курсы; удаление прикреплённого — `409` |
| `POST/PATCH/DELETE /me/teacher/courses/:cid/sections[/:sid]`, `.../lessons[/:lid]`, `.../materials[/:mid]` | teacher | Структура; ответ со счётчиками |
| `POST /me/teacher/courses/:cid/transfer {centerId}` | teacher | Передача в каталог центра копией (допущение — дополнить `Q-043`) |
| `GET /me/teacher/catalog?centerId=` | teacher | Разрешённые курсы, только чтение |
| `GET/POST/DELETE /centers/:id/courses/:cid/permissions[/:staffId]` | center_admin | `BR-043` |
| `PUT /centers/:id/groups/:gid/course {courseId, copyHomeworkAndTests}`, `DELETE ...` | center_admin | `BR-042` |
| `PUT/DELETE /me/teacher/groups/:id/course` | teacher | То же для своей группы |
| `GET /me/teacher/groups/:id/materials?kind=&status=&q=&page=` | teacher | «Материалы группы» |
| `GET /me/materials?groupId=&kind=&page=` | student | Расширение маршрута |

Правила: прикрепление — личный курс преподавателя группы или курс центра группы при правах администратора либо разрешении преподавателю; чужой центр — `404`, без разрешения — `409` с пояснением; замена — одна транзакция с `FOR UPDATE` по группе; открепление не трогает `group_materials`; копирование только по `copyHomeworkAndTests`; курс платформы и купленный центр не правит (`BR-016`). Аудит: `course.attached`, `replaced`, `detached`, `permission.granted`, `permission.revoked`, `transferred`.

5. Миграции 0061–0065, модели, repository; `migrate up/down/up`.
6. Личные курсы и структура; `TestLRNTCH030_CreateCourseSectionLessonMaterial`.
7. Разрешения и каталог преподавателя; `TestBR043_UnpermittedCourseHidden`.
8. Курс группы; `TestBR042_AttachForeignCenterRejected`, `TestBR042_DetachKeepsGroupMaterials`, `TestBR042_ReplaceSingleAction`.
9. Материалы группы и ученика с фильтрами и пагинацией; фильтр `video` не действует на ДЗ и тесты.
10. Сидер `demo_courses.go` из `mock_seed_courses.dart`, `mock_seed_content.dart`.

### B3. Домашние задания (M) — выполнено

Отдельный модуль `homework` (миграции `0072`–`0074`): задания и сдачи, правила `BR-047` в сервисе, блокировка задания при сдаче и проверке, маршруты преподавателя, ученика и родителя, копирование ДЗ курса при прикреплении (`copyHomework`, задания с отметкой преподавателя). Таблица `group_materials` не понадобилась: ДЗ группы — строки `homeworks`. Не сделано: загрузка файла учеником (`/me/files`). Первый свободный номер миграции — `0075`.

Исходная постановка:

Требования: `LRN-TCH-050`, `BR-047`. Зависит от B2 (шкала) и B1 (копия из курса).

Миграции: `0066_homework` — `homeworks(…, mode IN ('online','teacher_mark'), deadline, CHECK (mode <> 'online' OR deadline IS NOT NULL))`, `homework_submissions(…, status IN ('not_submitted','submitted','late','reviewed'), text, file_id, grade, passed, comment, UNIQUE(homework_id, student_id))`; `0067_homework_idx`.

| Метод и путь | Роли |
|:--|:--|
| `POST/GET /me/teacher/groups/:id/homeworks` | teacher |
| `GET /me/teacher/homeworks/:hid/submissions`, `POST .../submissions/:sid/review {grade?, passed?, comment?}` | teacher |
| `GET /me/homeworks?status=&page=`, `GET /me/homeworks/:hid`, `POST /me/homeworks/:hid/submit {text?, fileId?}` | student |
| `GET /me/children/:sid/homeworks` | parent |

Правила: режим не меняется; онлайн без срока — `400 fields.deadline`; сдача только в `online`; после срока — `late`; после проверки — `409`; пересдача перезаписывает; файл через `files` (один); оценка по шкале центра, для `teacher_mark` — только `passed`; родитель — через опеку (`identity/guardians.go`); «не сдано» — отсутствие строки.

11. Миграции и модели (`journal/homework.go`).
12. Маршруты преподавателя; `TestBR047_OnlineRequiresDeadline`, `TestBR047_GradeOutOfScaleRejected`.
13. Маршруты ученика и родителя; `TestBR047_LateSubmissionMarked`, `TestBR047_ResubmitUntilReviewed`, `TestBR047_ParentSeesOnlyOwnChildren`.
14. Сидер `demo_homework.go`.

### B4. Тесты только с автопроверкой (S–M) — выполнено

Миграция `0075` (`is_exam`, `deadline`); уникальность `test_submissions(test_id, student_id)` уже была в `0008`. Типы вопросов `single`, `multi`, `short`; ответ ученика — тип `Answer` (число, массив, строка; число по-прежнему принимается); одна попытка (`409`, гонка закрыта `ON CONFLICT DO NOTHING`), срок; списки преподавателя. Копирование тестов курса невозможно: в программе курса тест без вопросов (`Q-043`). Перенос балла в журнал не делался: результаты — в `test_submissions`, достижения (B11) читают их напрямую. Первый свободный номер миграции — `0076`.

Исходная постановка:

15. Прочитать существующие тесты, сделать недостающее: `0068_tests_exam` (`is_exam`, `deadline`), `0069` — уникальный индекс `test_submissions(test_id, student_id)` после разбора дублей. Типы вопросов `single`, `multi`, `short_exact`; балл считает сервер; повтор и после срока — `409`; процент в журнал. `TestBR048_SingleAttempt`, `TestBR048_ServerScoring`, `TestBR048_DeadlineEnforced`. Сидер из `mock_seed_tests.dart`.

### B5. История урока (S) — выполнено

Миграция `0084`, модуль `stories` (`PutStory` под блокировкой занятия и проверкой `MarksWindow`, лента группы с пагинацией, реакции с заменой). Набор реакций и видимость — `Q-048`. Первым свободным номером после B5 был `0085`.

Исходная постановка:

16. `0070_lesson_stories` — `lesson_stories(lesson_id UNIQUE, text 1..2000, …)`, `lesson_story_reactions(story_id, account_id, reaction, PRIMARY KEY(story_id, account_id))`, набор реакций — константа (`Q-048`). Маршруты: `PUT /me/teacher/lessons/:id/story` (только в окне `MarksWindow`), `GET /me/stories`, `GET /me/children/:sid/stories`, `PUT/DELETE /me/stories/:id/reaction`. Только текст, без фото (`BR-050`). `TestLRNTCH060_RejectedOutsideWindow`, `TestLRNTCH060_ReactionReplaced`, `TestLRNTCH060_OtherGroupHidden`. Зависит от B2.

### B6. Приглашения в штат (M) — выполнено

Миграция `0087`: отдельная таблица `staff_invites` (членство и сотрудник создаются при принятии, поэтому `POST /auth/membership` и проверки статуса членства не меняются). Модуль `invites`; лимит — активные + ожидающие непросроченные под блокировкой строки центра (мутационная проверка подтверждена), та же блокировка и подсчёт — в `AddStaff`; отзыв сверх лимита — в `planlimits.ApplyPlanLimits`; задача воркера `staff.invites_expiry`. Первым свободным номером после B6 был `0088`.

Исходная постановка:

17. `0071_staff_invites` — статус приглашения в `staff` (или расширение `staff.status` по факту `0053`), `invited_by`, `invited_at`, `invite_expires_at`; индекс в `0072`. Маршруты: `POST/GET /centers/:id/staff/invites`, `POST .../:iid/revoke`; `GET /me/invites`, `POST /me/invites/:iid/accept|decline`. Правила: лимит = активные + приглашённые под `pg_advisory_xact_lock(center_id)`; филиал обязателен для администратора и кассира (`BR-038`); принять только своё, не истёкшее (проверка по `now`); непринятое не даёт прав (`POST /auth/membership` его пропускает); при понижении тарифа — «Отозван» (`centers/downgrade.go`); задача истечения раз в час. Аудит: `staff.invite.created|accepted|declined|revoked|expired`. `TestBR041_InviteReservesSeat`, `TestBR041_ExpiredCannotAccept`, `TestBR041_ConcurrentInvitesRespectLimit`, `TestBR044_InvitesRevokedOnDowngrade`.

### B7. Профиль пользователя (M) — выполнено

Миграция `0085`: `account_files` (личные файлы вне квоты центра), `accounts.avatar_file_id`, `students.photo_file_id` и `profile_name`, `phone_change_requests` (отдельно от кодов входа). Модуль `profile`; смена телефона — `identity` (частота и блокировка как у кода входа, повторная проверка занятости под блокировкой аккаунта); пароль — `auth.ChangeOwnStaffPassword` поверх смены пароля сотрудника. Проверка содержимого фото по байтам не сделана: загрузка идёт по предподписанной ссылке (`Q-052`). Первым свободным номером после B7 был `0086`.

Исходная постановка:

18. `0073_account_profile` — `accounts.display_name`, `avatar_file_id`, `language`; `students.photo_file_id`; `phone_change_requests`. Личные файлы — отдельный префикс хранилища без квоты центра (проверить `files/service.go`, иначе `Q-NNN`). Маршруты: `GET/PATCH /me/profile`, `POST /me/profile/avatar` (JPEG, PNG, WebP до 5 МБ, MIME по содержимому), `POST /me/profile/password`, `POST /me/profile/phone` и `/phone/confirm`, `PATCH /me/children/:sid/profile`, `POST /me/children/:sid/photo`. Правила: занятый номер — `400 fields.newPhone`; без кода номер не меняется; частота как у OTP; DTO центра, журнала, чата, историй не отдают фото ученика (`BR-050`). Аудит: смена телефона (маска), пароля (без паролей). `TestSYSACC050_PhoneNotChangedWithoutCode`, `TestSYSACC050_PhoneTaken`, `TestBR050_ChildPhotoHiddenFromCenter`.

### B8. Чат, модуль `messaging` (L) — выполнено

Миграция `0086` (индексы в том же файле: таблицы новые). Модуль `messaging`: контакты одним SQL с симметричными правилами (`Q-051`), диалог на пару аккаунтов, курсор сообщений, частота 30 в минуту под блокировкой строки аккаунта отправителя (мутационная проверка подтверждена), идемпотентная отправка, уведомление `chat.message` без текста; транспорт — опрос. Сидер `demo_chats.go`: три диалога демо-преподавателя. Первым свободным номером после B8 был `0087`.

Исходная постановка:

| Транспорт | Плюсы | Минусы |
|:--|:--|:--|
| Polling (рекомендован для первой версии) | Без новой инфраструктуры | Задержка 5–20 с |
| SSE | Простой однонаправленный поток | Долгие соединения через nginx; при нескольких репликах нужен pub/sub (`LISTEN/NOTIFY`) |
| WebSocket | Минимальная задержка | Сложнее всего; без вложений преимуществ нет |

19. `0074_messaging` — `dialogs(account_a < account_b, UNIQUE)`, `messages(dialog_id, sender_account_id, text 1..4000)`, `dialog_reads`; индексы в `0075`. Маршруты (любая роль со своим аккаунтом): `GET /me/contacts`, `GET /me/chats`, `GET /me/chats/unread`, `POST /me/chats {accountId}`, `GET /me/chats/:did/messages?before=&after=&limit=` (курсор), `POST /me/chats/:did/messages` (`Idempotency-Key`), `POST /me/chats/:did/read`. Правила: доступ только участникам, иначе `404`; маршрутов для администратора, платформы и режима поддержки нет (`BR-049`, проверить middleware поддержки); общий центр — при создании диалога и каждой отправке; 30 сообщений в минуту (допущение, `Q-051`). Текст не попадает в логи, аудит и ошибки; уведомление без текста. `TestBR049_OnlyParticipantsRead`, `TestBR049_NoCommonCenterRejected`, `TestBR049_ShadowProfileNotInContacts`, `TestBR049_OwnerCannotRead`, `TestLRNCHT010_ReadResetsUnread`, `TestBR049_MessageTextNotLogged`. Сидер `demo_chats.go` из `mock_seed_teacher_chats.dart`. Аватар — после B7.

### B9. Каталог наград и заказы (M) — выполнено

Миграция `0078`; модуль `rewards` (заказы, каталог ученика и родителя, очередь центра), в `cashier` — `SpendPointsTracked`/`RestorePointSpends` (учёт лотов для возврата с исходным сроком); каталог в `cabinet` расширен, правка награды берёт блокировку строки. Фиксированный порядок блокировок «награда → лоты», мутационная проверка подтвердила, что тест разных учеников ловит отсутствие блокировки награды. Демо-заказы не создаются (без настоящего списания баллов они нарушили бы журнал баллов). Первый свободный номер миграции — `0079`.

Исходная постановка:

20. `0076_reward_orders` — у `rewards`: `description`, `image_file_id`, `remaining` (`NULL` — без ограничения), статус «Скрыта»; `reward_orders(…, points, status IN ('pending','issued','cancelled'), cancel_reason, idempotency_key, UNIQUE(center_id, student_id, idempotency_key))`; индексы в `0077`. Маршруты: `GET /me/rewards`, `GET /me/children/:sid/rewards`, `POST /me/rewards/:rid/redeem`, `POST /me/children/:sid/rewards/:rid/redeem` (`Idempotency-Key`), `GET /me/reward-orders`, `GET /me/children/:sid/reward-orders`, `GET /centers/:id/reward-orders`, `POST .../:oid/issue`, `POST .../:oid/cancel {reason}`; расширить CRUD `/centers/:id/rewards`. Обмен — одна транзакция: `FOR UPDATE` награды → проверка → списание лотов FIFO → `remaining - 1` → заказ; порядок блокировок фиксирован. Отмена только `pending`, с причиной, возврат лотом с исходным сроком. Аудит: `reward.redeemed|order.issued|order.cancelled`. `TestBR055_RedeemDecrementsAndSpends`, `TestBR055_LastUnitConcurrent`, `TestBR055_CancelRestoresLotWithOriginalExpiry`, `TestBR055_IdempotentRedeem`, `TestBR030_ExpiredLotNotSpent`.

### B10. Оценка один раз на объект (S–M) — выполнено

Модуль `feedback` (миграция `0077`): оценка через `INSERT … ON CONFLICT DO NOTHING` (повтор — `409` без гонки), тревога владельцу через `notify` (шаблон `rating.low`, канал `log`) после записи, маршруты ученика, родителя, кабинета центра (с фильтром филиала) и преподавателя. Первый свободный номер миграции — `0078`.

Исходная постановка:

21. `0078_ratings` — `ratings(author_account_id, author_role, student_id, object_kind IN ('lesson','course','center'), object_id, stars 1..5, comment, UNIQUE(author_account_id, student_id, object_kind, object_id))`; индексы в `0079`. Маршруты: `POST /me/ratings`, `POST /me/children/:sid/ratings`, `GET /me/ratings/pending`, `GET /centers/:id/ratings`, `GET /me/teacher/ratings` (средние без имён). Занятие — только проведённое и не пробное; повтор — `409` через unique violation; 1–3 — уведомление директору после коммита. `nps` не удаляется. `TestBR051_OncePerObject`, `TestBR051_NotConductedRejected`, `TestBR051_LowScoreAlertsDirector`. Оценка курса — после B1.

### B11. Достижения (M) — выполнено

Модуль `achievements` (миграция `0076`), задача воркера `achievements.monthly` (прошлый месяц на каждом прогоне, идемпотентно), маршруты ученика, родителя и преподавателя группы. Расчёт внутри центра последовательный по группам (объём мал); параллелизм — на уровне центров через `PerCenterJob`. Первый свободный номер миграции — `0077`.

Исходная постановка:

22. `0080_achievements` — `student_achievements(group_id, student_id, kind IN ('best_grade','best_tests','best_exams','no_absences','best_homework'), period, value, UNIQUE(group_id, student_id, kind, period))`. Задача 1-го числа (Asia/Dushanbe), `errgroup` с `SetLimit(4)`, `ON CONFLICT DO NOTHING`. Маршруты: `GET /me/achievements`, `GET /me/children/:sid/achievements`, `GET /me/teacher/groups/:id/achievements`. `TestBR052_TieAwardsAll`, `TestBR052_NoTestsNoAward`, `TestBR052_RerunIdempotent`. Зависит от B3, B4.

### B12. Онлайн-оплата начисления родителем (M) — выполнено

Миграция `0080`: `acquiring_intents`, у подключения `payment_url` и `webhook_format`. Вебхук разбирается по формату подключения (`parseWebhook`, пути `a.b.c`), прежний формат с `studentId` работает. Платёж по намерению — `cashier.RecordAcquiringChargePayment` (распределение на начисление, без проверки подписки). Доработано: частичная сумма (`CreatePayIntentAmount`), срок жизни 60 минут (миграция `0081`, статус `expired`), демо-подключение центра 1 в сидере (секрет только для dev, описан в `backend/README.md`). Первый свободный номер миграции — `0082`.

Исходная постановка:

23. `0081_acquiring_intents` — `acquiring_intents(charge_id, payer_account_id, amount_somoni, status IN ('created','paid','failed','expired'), provider_order_id UNIQUE, idempotency_key, payment_id)`; у подключений `webhook_format JSONB`. Маршруты: `POST /me/children/:sid/charges/:cid/pay-online` → `{intentId, redirectUrl}` (`Idempotency-Key`, ученик не платит — `BR-036`), `GET /me/children/:sid/payments/intents/:iid`; вебхук — существующий `POST /acquiring/webhooks/:conn`. Сумма — полный остаток (частичная — `Q-053`); вебхук по `provider_order_id` создаёт платёж «Принят» и распределяет на начисление в одной транзакции; любое состояние подписки; `GenericProvider` с форматом из конфигурации, без конфигурации — заглушка. `TestCTRFIN060_WebhookCreatesPaymentOnce`, `TestCTRFIN060_BadSignatureNoPayment`, `TestCTRFIN060_IntentIdempotent`, `TestCTRFIN060_AmountAboveDebtRejected`.

### B13. Заявка родителя о переводе (M) — выполнено

Миграция `0079`; модуль `transfers`. Приём оплаты кассы разделён на `prepareCharge` и `chargeTx` (поведение `Charge` не изменилось, 46 вызовов в тестах кассы зелёные); `RecordTransferPayment` создаёт p2p-платёж тем же путём в транзакции подтверждения. Блокировка заявки сериализует подтверждения (мутационная проверка: без неё параллельный тест падает). Первый свободный номер миграции — `0080`.

Исходная постановка:

24. `0082_transfer_requests` — `transfer_requests(student_id, group_id, period, amount_somoni, tx_id, card_last4, transferred_on, screenshot_file_id, status IN ('pending','confirmed','rejected','withdrawn'), reason, payment_id)`; `0083` — `UNIQUE(center_id, tx_id) WHERE status IN ('pending','confirmed')` и проверка против платежей. Маршруты: `POST/GET /me/children/:sid/transfer-requests`, `POST .../:rid/withdraw`; `GET /centers/:id/transfer-requests`, `POST .../:rid/confirm`, `POST .../:rid/reject {reason}`. Подтверждение — `FOR UPDATE` и платёж p2p через `cashier/payments.go` в той же транзакции; повтор в конечном статусе — прежний результат; администратор — свой филиал. Аудит: `transfer.confirmed|rejected`. `TestBR053_ConfirmCreatesP2PPayment`, `TestBR053_RejectRequiresReason`, `TestBR033_DuplicateTxRejected`, `TestBR053_ConcurrentConfirmOnePayment`.

### B14. Способ получения зарплаты, отметка выплаты, справка (M без PDF) — выполнено

Миграции `0082`–`0083`: `staff_payout_methods` (реквизиты в secretbox, маска), у выплат способ и подтверждение, уникальность «одна выплата за месяц» снята. `MarkSalaryPayout` идемпотентна по ключу, сериализует выплаты блокировкой строки штата (мутационная проверка подтверждена), без суммы выплачивает остаток. Справка о доходе — данные; справка о выплатах в PDF — по `BR-061` (раздел «Закрыто»). Первым свободным номером после B14 был `0084`.

Исходная постановка:

25. `0084_salary_payout_method` — `staff_payout_methods(center_id, staff_id, method IN ('card','wallet','bank','cash'), requisites_enc, requisites_mask)`; у выплат — `method`, `tx_id`, `receipt_note`, `proof_file_id`, `amount_somoni`. Частичные выплаты (`Q-054`) требуют снять уникальность «одна выплата за месяц» (`CTR-PAY-030`) — **согласовать до миграции**. Маршруты: `GET/PUT /me/teacher/payout-method` (маска), `GET /centers/:id/salary/payout-methods/:staffId` (полностью — только владельцу), расширенный `POST /centers/:id/salary/payouts` (`Idempotency-Key`), `GET /me/teacher/salary/months`. Шифрование `secretbox`, маска до шифрования, реквизиты не логируются; безнал без `txId` и наличные без расписки — `400`; сумма выплат ≤ итога. `TestBR054_RequisitesMaskedInResponses`, `TestBR054_OnlyOwnerSeesFull`, `TestBR054_CashlessRequiresTxId`, `TestCTRPAY040_PartialPayoutsStatus`, `TestCTRPAY040_IdempotentPayout`.
26. Справка о доходе (PDF) — выполнено по `BR-061`: `GET /me/teacher/salary/statement.pdf`, `GET /centers/:id/salary/teachers/:sid/statement.pdf`.

### B15. Исключения расписания и аудитории (M) — выполнено

Миграция `0088`: `rooms`, `groups.room_id`, `schedule_exceptions(kind IN ('holiday','move','substitute'))`; `lessons.room_id` не добавлялся — аудитория у группы (`Q-060`). Модуль `schedule`; слоты с учётом исключений строит один генератор в `journal` (`exceptions.go`) для журнала, ученика, расписания преподавателя, «Начать урок» и проверки конфликтов. Первым свободным номером после B15 был `0089`.

Исходная постановка:

27. `0085_rooms_exceptions` — `rooms`, `groups.room_id`, `lessons.room_id`, `schedule_exceptions(kind IN ('move','substitute_period','holiday'), …)`; индексы в `0086`. Маршруты: `GET/POST/PATCH /centers/:id/rooms`, `GET/POST/DELETE /centers/:id/schedule/exceptions`. Конфликты аудитории и преподавателя (`BR-024`), каникулы без занятий. `TestBR024_RoomConflictRejected`, `TestCTRSCH010_HolidaySkipsLessons`. Зависит от B2.

### D. Заявки на пробный урок — выполнено

Миграция `0089`: статусы и источники воронки, `trial_date`, `lost_reason`, `account_id`, `student_id`, `requests` (прежний статус `trial` → `trial_booked`). Правило — `BR-056`; объединение дублей под транзакционной блокировкой по ключу «центр + телефон + имя ребёнка» (мутационная проверка подтверждена). Первый свободный номер миграции — `0090`.

Исходная постановка:

28. Предложение: `leads.source` («Каталог», «Приложение», «Звонок», «Визит», «Соцсети»); статусы `new → contacted → trial_booked → came / no_show → enrolled / lost` (с причиной); ручной ввод сразу в `trial_booked`; объединение дублей по телефону родителя; `POST /me/trial-requests`.

### B0. Доступ администратора и кассира к кабинету центра (M) — выполнено

Детальный план и решения — `b0-access.md`. Миграции `0061`–`0064` заняты этим этапом: номера миграций следующих этапов ниже — ориентировочные и сдвигаются на 4 (первый свободный номер после режима поддержки — `0066`).

Найдено при планировании `frontend/`: все маршруты `/centers/:id/*` закрыты `auth.RequireRole(RoleSuperAdmin, RoleCenterAdmin)` (например, `cashier/handler.go:24`, `cabinet/handler.go:22`), а `center_admin` — это владелец (`auth/model.go`). Токен администратора и кассира после входа по SMS несёт роль членства `admin` или `cashier` (`auth/token.go:73`) и получает `403`. Ограничения по филиалу (`BR-038`) на сервере нет.

29. Матрица «маршрут → роли» по `docs/spec/src/01-roles.md` (владелец, администратор филиала, кассир); middleware принимает роли членства; фильтр по филиалу в сервисах для администратора и кассира (`BR-038`); тесты `TestBR038_AdminSeesOnlyOwnBranch`, `TestRoles_CashierForbiddenOnSalary`.
30. Сидер: демо-администратор и демо-кассир с членствами в демо-центре.

### Режим поддержки «только чтение» (S) — выполнено

Найдено при планировании B0: SuperAdmin в кабинете центра мог менять данные и видел финансы (`PLT-CTR-050`, `BR-022`). Сделано: сессия поддержки на сервере (`support_sessions`, миграция `0065`), middleware `access.SupportGate` — без сессии `403`, только чтение, финансы закрыты; тесты `TestPLTCTR050_*`, `TestBR022_SupportCannotReadFinance`. Первый свободный номер миграции — `0066`.

### B16. Создание занятий по расписанию (S–M) — выполнено

Принят вариант: `POST /me/teacher/groups/:id/lessons/start {date}` создаёт занятие по слоту на сегодня и сразу начинает его (без ночной генерации); блокировка группы и `UNIQUE(group_id, date)` — одно занятие при параллельных нажатиях. Тесты `TestB16_*`.

Исходная постановка:

Найдено при планировании `webapp/`: `GET /me/teacher/schedule` отдаёт слоты групп с `lessonId: null`, если занятие не создано (`journal/teacher.go:198–216`); создать занятие может только администратор (`POST /centers/:id/groups/:gid/lessons`), автоматического создания нет. В реальном центре «Начать урок» по слоту недоступно. Вариант: `POST /me/teacher/lessons/start-slot {groupId, date}` создаёт занятие по расписанию и сразу начинает его, либо ночная генерация занятий на неделю вперёд. Решение — новый `Q-NNN`.

### Дополнительные пробелы для клиентов

- **Шкала оценок центра** — выполнено: `centers.grade_scale`, `GET/PUT /centers/:id/grade-scale`, `gradeScale` у занятия, отметки и сдачи (`BR-057`).
- **Тема занятия** — выполнено: `PUT /me/teacher/lessons/:id/topic {topic, courseItemId}`, тема видна ученику и родителю после начала урока (`BR-059`).
- **Загрузка файла учеником** — выполнено: `POST /me/files`, `fileIds` у сдачи, `homework_submission_files` (`BR-058`).
- **Список тестов преподавателя и результаты учеников** — дополнить B4.
- **История баллов ребёнка для родителя** — выполнено: `GET /me/children/:sid/points`.
- **Вход сотрудника по паролю в Web-приложении** работает через `POST /auth/staff/login` (серверных правок не требует).
- **Расхождения документов с кодом:** доступ к `GET /centers/:id/nps` в реестре (только SuperAdmin) и в коде (`nps/handler.go:26`, ещё и владелец) — проверить `docs/postman/generate.py`; действия воронки заявок в ТЗ (`contacted`, `trial`, `enrolled`, `lost`) и в коде (`trial`, `enroll`, `decline`, `catalog/leads.go:15–19`) — решено в `BR-056`.
- **Журнал аудита центра** — выполнено: `audit_log.center_id` в хеш-цепочке, `GET /centers/:id/audit` (`BR-060`, `SYS-AUD-050`).

## Сквозные требования

- Каждое допущение плана, не описанное в спецификации, — новый `Q-NNN` или дополнение к существующему.
- Безопасность: тексты чата, реквизиты, телефоны, коды и токены не логируются; фото ребёнка не попадает в DTO центра; секреты только через `secretbox`; ограничение частоты для чата и кода смены телефона; чужой объект — `404`.
- Пагинация `page`, `pageSize = 10`, `total`; в чате — курсор.

## Порядок и параллельность

1. B2 и B0 — первыми (B2 закрывает действующую дыру `BR-046`, B0 открывает кабинет администратору и кассиру); затем B16.
2. Параллельные потоки (номера миграций распределены выше): A — B1 → B3 → B4 → B11 → B10; B — B6, B7 → B8; C (деньги) — B9, B13, B12, B14.
3. Затем B5, B15.
4. Заблокированных этапов нет: D выполнен, PDF выполнен по `BR-061`.

Общие точки конфликта — `internal/server` (маршруты), `cmd/seed/main.go`, `docs/tz/50-api.md`: сливаются последовательно.

## Риски

- `nil`-поля (`started_at`, `conducted_at`, `deadline`, `remaining`, `grade`, `passed`, `staff.account_id`) — чистые функции с табличными тестами.
- Конкурентность: последняя единица награды и лоты (фиксированный порядок блокировок), приглашения и лимит (advisory lock), двойное подтверждение заявки и вебхука (`FOR UPDATE`, unique), задача достижений (`errgroup`, отмена `ctx`).
- Шкала оценок — снято: проверка по шкале центра в сервисе (`BR-057`).
- B2 меняет поведение кабинета центра — нужна синхронная правка `frontend/`.
- Схема курсов `marketplace` не проверена — выбор варианта A или B после чтения кода.
- Аватар и квота хранилища центра — хранение личных файлов не решено.
- `secretbox` без ротации ключа (ADR 0016): потеря ключа делает реквизиты нечитаемыми — нужна процедура хранения ключа.
- Частичные выплаты противоречат «отметке один раз за месяц» (`CTR-PAY-030`).
- Открытые вопросы, влияющие на бэкенд: `Q-006`, `Q-032` (внешние провайдеры, см. «Закрыто»).

## Не входит

Клиентские реализации; выбор провайдеров эквайринга, геокодера и SMS (`Q-006`, `Q-032`); SSE и WebSocket, вложения, жалобы и блокировки в чате; сертификаты с QR-проверкой и таджикские шаблоны документов; ротация ключей `secretbox`.

## Закрыто

План закрыт в спецификации 2.21. Сверх этапов B0–B16 и D выполнены решения по открытым вопросам:

| Что | Правило | Сервер |
|:--|:--|:--|
| Шкала оценок центра | `BR-057` | `centers.grade_scale` (5 или 100), `GET/PUT /centers/:id/grade-scale` (менять — владелец, аудит `center.grade_scale_changed`); `grade_scale` у `attendance` и `homework_submissions`, оценка проверяется по шкале центра, старые оценки не пересчитываются |
| Файлы и срок сдачи ДЗ | `BR-058` | `POST /me/files` и `.../confirm` (файл ученика в хранилище центра, квота тарифа, PNG/JPEG/PDF/Office до 10 МБ, `files.student_id`); `homework_submission_files` (до 3 файлов), `fileIds` у сдачи; `homeworks.accept_late` (при `false` — `409` после срока); `GET /me/teacher/homeworks/:hid/files/:fid` |
| Тема занятия | `BR-059` | `lessons.course_item_id`, `courseItemId` в `PUT /me/teacher/lessons/:id/topic` (урок программы курса группы); `topic` в расписании ученика и родителя только у начатого занятия |
| Журнал центра для владельца | `BR-060`, `SYS-AUD-050` | `audit_log.center_id` (явный центр, сущность «центр» или центр запроса) входит в `audit_payload`; `GET /centers/:id/audit` с фильтрами и пагинацией по 10 |
| Нефискальные PDF | `BR-061` | Модуль `documents`, рендер `internal/pdfdoc` (`signintech/gopdf`, Noto Sans в `backend/assets`): квитанция, счёт и акт, справка о выплатах, договор по `centers.contract_template` |

Вынесено из плана как внешняя зависимость: выбор провайдеров онлайн-оплаты, геокодера (`Q-006`) и SMS (`Q-032`). Серверная часть работает на generic-адаптерах по конфигурации; подключение конкретного провайдера — отдельная задача после выбора.

Схема: изменения внесены в базовые миграции `0001`–`0010` (развёрнутых баз нет).
