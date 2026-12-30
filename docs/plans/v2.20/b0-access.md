# B0. Доступ администратора и кассира к кабинету центра

Детальный план этапа B0 из `backend.md`. Цель — дать администратору филиала (`admin`) и кассиру (`cashier`) работу в кабинете центра `/centers/:id/*` по матрице `docs/spec/src/01-roles.md` и ограничить их данные своим филиалом (`BR-038`), не отняв ничего у владельца, SuperAdmin и текущих клиентов.

## Найдено в коде

- Роли: в `backend/internal/auth/model.go` есть `superadmin`, `center_admin` (владелец по веб-входу), `student`, `parent`, `teacher`; констант `owner`, `admin`, `cashier` нет. Токен (`auth/token.go`) несёт `Role`, `TenantID`, `AccountID`, `StudentID`, `StaffID`, филиала нет. Вход по SMS кладёт роль членства (`owner`, `admin`, `cashier`) в токен (`identity/service.go`, `buildSession`).
- **Шире заявленного:** владелец, вошедший по SMS (роль `owner`), тоже получает `403` на всех `/centers/:id/*` — `RequireRole` и `AuthorizeCenter` (`auth/center.go`) принимают только `center_admin`.
- Вход по паролю для сотрудника не-преподавателя отклоняется (`auth/staff.go`): администратор и кассир входят только по SMS.
- `memberships` (`0010_identity`): `role IN (owner, admin, cashier, teacher, student, parent)`, `status IN (active, revoked)`, `branch_id` nullable без внешнего ключа — «обязателен для admin/cashier» нигде не проверяется.
- `staff` (`0006_cabinet`): `role IN (teacher, admin, manager)` — роли `cashier` нет, филиала нет.
- Центр берётся из пути и сверяется с `TenantID` (`centerCtx` → `auth.AuthorizeCenter`, 13 модулей); сервисы получают только `centerID`.
- `CenterOwnerSettlementOnly` (`middleware/centergate.go`) ограничивает только `center_admin`: SMS-владелец, администратор и кассир с токеном до блокировки проходят мимо.
- Режим поддержки не ограничен «только чтением» на уровне маршрутов (`PLT-CTR-050`, `BR-022`) — отдельный пробел, вне B0.

Филиал у сущностей: `groups.branch_id` и `teacher_shifts.branch_id` есть; `lessons`, `students`, `payments`, `catalog_leads` — через группу; у `cash_shifts`, `expenses` филиала нет; `files`, курсы, тесты — общие для центра.

## Решение

Гибрид: списки ролей в регистрации маршрутов каждого модуля (как сейчас, генератор реестра подхватывает их сам) + матричный интеграционный тест полноты: каждый маршрут `/centers/:id*` из `engine.Routes()` обязан иметь строку в эталонной таблице «метод + путь → {владелец, администратор, кассир}», иначе тест падает.

Фильтр по филиалу — тип `access.Scope{CenterID, Role, BranchID *int64}`, который строит только middleware `CenterScope`: для `admin` и `cashier` — один запрос по индексу `uq_membership` (`branch_id`, `status`); для владельца и SuperAdmin — весь центр без запроса. Филиал в токен не кладётся: перевод и отзыв срабатывают сразу. Нет филиала, членство отозвано, центр не совпадает — `403` (fail closed). Объект чужого филиала внутри центра — `404`. Решение о доступе к объекту принимает только сервис, внутри транзакции мутации.

Права определяет рабочая роль из токена (`30-auth-rbac.md`); объединения прав нескольких ролей (`BR-040`) в B0 нет.

## Матрица

О — владелец (`center_admin` или `owner`), А — администратор (свой филиал), А* — администратор (весь центр), К — кассир (свой филиал), Ч — только чтение. SuperAdmin сохраняет текущий доступ.

| Модуль | Маршруты | Доступ |
|:--|:--|:--|
| Касса | `GET cash/settings` | О, А, К (Ч) |
| | `PUT cash/settings` | О |
| | смены: открыть, текущая, закрыть, карточка | О, А, К |
| | `POST/GET payments` | О, А, К |
| | `refund`, `reconcile` | О, А |
| | `points/pay` | О, А, К |
| | `points/burn` | О |
| Зарплата | `salary/*` | О (`BR-054`) |
| Расходы | `POST/GET expenses`, `reverse` | О, А |
| | `expenses/recurring*` | О |
| Отчёты | `reports/profit` | О |
| | `reports/debtors` | О, А, К |
| Начисления и скидки | `charges*`, `transfer-debt`, назначение и отзыв скидок | О, А |
| | `GET discount-rules` | О, А (Ч) |
| | создание и архив правил скидок | О |
| Кабинет | `GET /cabinet/centers`, `GET profile` | О, А, К (свой центр) |
| | `people`, `dashboard`, `schedule`, `staff`, `users`, `students`, `groups*`, `access` | О, А |
| | `POST/DELETE staff` | О — любые роли; А — только `teacher` |
| | `GET rewards`, `GET coin-rules` | О, А (Ч) |
| | изменение наград и автоправил | О |
| | `analytics` | О |
| | `POST students/:sid/coin` | О (А — нет, см. вопрос 8) |
| Журнал | занятия группы, карточка занятия, создание занятия, замена, смены преподавателя, бюджет баллов | О, А |
| | `POST groups/:gid/points` | О (А — нет, см. вопрос 8) |
| | тесты центра | О, А* |
| Заявки | `leads*` | О, А |
| Файлы, инвентарь, курсы | `files*`, `inventory*`, `courses*`, просмотр заявок на курс | О, А* |
| | покупка курса, оплата онлайн | О (деньги платформе) |
| Филиалы | `GET branches`, `PUT branches/:bid` | О, А (свой) |
| | `POST branches` | О |
| Отзывы | `GET nps` | О, А |
| Опекуны | `students/:sid/guardians*` | О, А |
| Эквайринг | подключения, несопоставленные | О |
| Баланс и счета | `settlement`, `invoices*`, `topup-request` | О |

Маршруты платформы (`centers`, `finance`, `integrations`, смена тарифа) — только SuperAdmin, без изменений.

## Вопросы, по которым нужно решение

| № | Вопрос | Предложение |
|:--|:--|:--|
| 1 | Права нескольких ролей (`BR-040`) | Действует рабочая роль, выбранная при входе; объединение — отдельной задачей |
| 2 | Кассовая смена | Одна открытая смена на кассира; смена привязана к филиалу кассира |
| 3 | Ученик без группы | Колонка `students.branch_id`: при создании администратором — его филиал; новый ученик без филиала виден владельцу |
| 4 | Платёж без группы | Филиал по ученику |
| 5 | Заявка из каталога без группы | Филиал по карточке филиала в каталоге; заявка без филиала видна владельцу и всем администраторам центра |
| 6 | Отзывы | Филиал через группу занятия |
| 7 | Филиал сотрудника, роль `cashier` в штате | Преподаватель — через свои группы; администратор и кассир — по членству; добавить `cashier` в `staff.role`, чтобы приостановка по тарифу (`BR-044`) работала и для кассира |
| 8 | Ручное начисление баллов центром (`students/:sid/coin`, `groups/:gid/points`) | Противоречит `BR-030` («начислить баллы администратором вручную нельзя»): закрыть для администратора сейчас; убрать маршруты и для владельца — отдельным решением |

## Шаги

1. `auth`: константы `RoleOwner`, `RoleAdmin`, `RoleCashier`, подписи ролей; `AuthorizeCenter` и `HasCabinet` принимают владельца по SMS, администратора и кассира. Тест `auth/center_test.go`. (S)
2. Пакет `access` и middleware `CenterScope`: загрузка филиала из членства, fail closed. Тесты на `branch_id NULL`, `revoked`, владельца без запроса. (M)
3. `CenterOwnerSettlementOnly` для всех ролей центра. (S)
4. Миграции с `0061`: `cash_shifts.branch_id`, `expenses.branch_id`, `students.branch_id` (по вопросу 3), `cashier` в `staff.role`; индексы `CONCURRENTLY` отдельными файлами; DOWN у каждой. (S)
5. `cabinet`: роли и фильтр (`groups`, `users`, `students`, `people`, `dashboard`, `schedule`, `staff`, `access`); администратор назначает только `teacher`. `TestBR038_AdminSeesOnlyOwnBranch`, `TestBR038_AdminCannotMoveGroupToOtherBranch`, `TestRoles_AdminCannotAppointCashier`. (M)
6. `cashier`: смены и платежи с фильтром; возврат и сверка — О, А; зарплата и повторяющиеся расходы — О. `TestRoles_CashierForbiddenOnSalary`, `TestRoles_AdminForbiddenOnSalary`, `TestRoles_CashierCannotRefund`, `TestBR038_CashierPaymentForeignBranchStudent404`, `TestBR038_CashierShiftBoundToBranch`, повтор `Idempotency-Key` под `-race`. (M, деньги)
7. `cashier`: начисления, скидки, расходы, должники; прибыль — О. `TestBR038_AdminExpensesOwnBranchOnly`, `TestBR038_CashierDebtorsOwnBranch`, `TestRoles_CashierCannotCorrectCharge`. (M)
8. `journal`, опекуны, заявки, отзывы, филиалы. `TestBR038_AdminLessonsOtherBranch404`, `TestBR038_AdminLeadsOwnBranch`, `TestBR038_AdminBranchCardOwnOnly`. (S–M)
9. `files`, `inventory`, `marketplace`, `acquiring`, `billing` — только роли. `TestRoles_AcquiringOwnerOnly`, `TestRoles_CoursePurchaseOwnerOnly`. (S)
10. `integration/center_roles_matrix_test.go`: перебор маршрутов × ролей и полнота эталона. (M)
11. Сидер: демо-администратор и демо-кассир (членства с филиалом, строка `staff`), второй филиал с группой; телефоны сверить со свободными; повторный запуск без дублей. (S)
12. Документация: реестр (`generate.py`, `check_api_sync.py`), `docs/tz/30-auth-rbac.md` (фильтр филиала, `404` на чужой филиал, fail closed), `docs/frontend-api-gaps.md`, `docs/webapp-api-gaps.md`; решения по вопросам 1–8 — в спецификацию (`Q-NNN` или правки требований). (S)

После каждого шага из `backend/`: `go build ./...`, `go vet ./...`, `go test ./... -race -count=1`, `golangci-lint run`.

## Риски

- **Повышение привилегий:** администратор создаёт администратора или кассира, меняет настройки центра или ключи эквайринга — такие маршруты только у владельца, ограничение роли в `staffAdd`, матричный тест.
- **Доступ к чужому филиалу по id:** проверка каждой ссылки (`studentId`, `groupId`, `shiftId`) в сервисе внутри транзакции, `404`, тесты `…OtherBranch404`.
- **Зарплата и реквизиты** (`BR-054`) — только владелец.
- **`nil`:** `TenantID`, `AccountID`, `branch_id` — указатели; `Scope` строится только в middleware, ограниченный scope не пропускает объект без филиала.
- **Клиенты:** `cabinet = true` для администратора и кассира и новые `403/404` меняют поведение `frontend/` — фиксируется в `docs/frontend-api-gaps.md`.
- **Нумерация миграций:** раннер не применяет версии ниже текущей — B0 занимает `0061`, номера остальных этапов `backend.md` сдвигаются.

## Не входит

Режим поддержки «только чтение и без финансов» (`PLT-CTR-050`, `BR-022`); приглашения в штат (B6); журнал аудита центра с фильтром по филиалу; объединение прав ролей (`BR-040`); роли команды платформы; изменения клиентов.
