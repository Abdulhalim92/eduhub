# Схема базы данных

Фактическая схема PostgreSQL бэкенда (`backend/`) после миграции `0010`: 88 таблиц, 867 полей, 197 внешних ключей. Снимок снят с локальной базы, в которой применены все миграции, поэтому учитывает и `CREATE TABLE`, и последующие `ALTER`.

- Источник правды — миграции `backend/internal/migrate/migrations/`. Этот документ их не заменяет; после новой миграции его пересобирают командой `python3 docs/db/tools/build.py` (временная база, рабочая не затрагивается).
- Целевая модель данных описана в `docs/tz/20-data-model.md`; расхождения с ней собраны в разделе [«Расхождения с моделью данных ТЗ»](#расхождения-с-моделью-данных-тз).
- Назначения таблиц и описания полей составлены по комментариям миграций. Описания с пометкой *(по названию)* выведены из имени поля, в миграциях они не прокомментированы.
- Допустимые значения полей взяты из CHECK-ограничений базы.
- Интерактивная версия с поиском: [`schema.html`](schema.html).

## Расхождения с моделью данных ТЗ

| Правило в `20-data-model.md` | Фактическая схема |
|:--|:--|
| RLS на каждой таблице центра, тест на таблицу без политики | RLS есть у `students` (политики `students_tenant_isolation`). У остальных 60 таблиц с колонкой центра изоляция держится на условиях `WHERE` в репозиториях. |
| Составные ключи (`tenant_id`, `id`) | База не мешает связать строку с объектом другого центра: изоляция обеспечивается кодом. |
| Идентификаторы UUID v7 | `id bigint` (identity) у 65 таблиц, `text` у 4 (`invoices`, `plans`, `sms_packages`, `sms_sales`); у 19 таблиц ключ без колонки `id`. |
| Колонка центра `tenant_id` | `center_id` в 56 таблицах; `tenant_id` в `catalog_leads`, `memberships`, `nps_responses`, `student_guardians`, `users`. |
| Деньги `NUMERIC(14,2)` в сомони, суффикс `_somoni` | 32 колонок `*_somoni` — все `numeric(14,2)`, как требует `BR-027`. |
| Баллы — целые числа | `integer` в `group_point_budgets.amount`, `point_grants.amount`, `point_lots.amount`, `point_lots.remaining`, `students.coin`. |
| Финансовые журналы только на добавление | Триггеры `ledger` (`trg_ledger_no_update`) и `audit_log` (`trg_audit_log_chain`, `trg_audit_log_no_update`) запрещают изменение; у `audit_log` хеш-цепочка sha256. |

## Домены и связи между ними

Блоки — домены (группировка по назначению, в базе её нет), стрелки — внешние ключи из одного домена в другой с их количеством. Ключи на `centers` (центр-владелец записи) учтены в стрелках к домену «Платформа и тарифы».

```mermaid
flowchart LR
    D0["Платформа и тарифы<br/>10 табл."]
    D1["Идентификация и доступ<br/>11 табл."]
    D2["Люди центра<br/>4 табл."]
    D3["Каталог и маркетплейс<br/>7 табл."]
    D4["Учёба и журнал<br/>18 табл."]
    D5["Деньги: счета и платежи<br/>14 табл."]
    D6["Касса и расходы<br/>6 табл."]
    D7["Зарплата<br/>5 табл."]
    D8["Баллы и награды<br/>8 табл."]
    D9["Сообщения<br/>3 табл."]
    D10["Аудит<br/>2 табл."]
    D1 -->|3| D0
    D1 -->|1| D2
    D2 -->|6| D0
    D2 -->|5| D1
    D2 -->|1| D4
    D3 -->|7| D0
    D3 -->|3| D1
    D3 -->|5| D2
    D3 -->|2| D4
    D4 -->|15| D0
    D4 -->|2| D1
    D4 -->|15| D2
    D4 -->|6| D3
    D5 -->|13| D0
    D5 -->|2| D1
    D5 -->|6| D2
    D5 -->|5| D4
    D5 -->|1| D6
    D6 -->|8| D0
    D6 -->|1| D1
    D7 -->|5| D0
    D7 -->|5| D2
    D7 -->|3| D4
    D8 -->|7| D0
    D8 -->|1| D1
    D8 -->|5| D2
    D8 -->|5| D4
    D9 -->|4| D1
    D10 -->|1| D0
    D10 -->|1| D1
```

## Содержание

- [Платформа и тарифы](#платформа-и-тарифы): [`branch_submissions`](#branch_submissions), [`branches`](#branches), [`center_integrations`](#center_integrations), [`center_profiles`](#center_profiles), [`centers`](#centers), [`managers`](#managers), [`plans`](#plans), [`platform_settings`](#platform_settings), [`sms_packages`](#sms_packages), [`sms_sales`](#sms_sales)
- [Идентификация и доступ](#идентификация-и-доступ): [`access_credentials`](#access_credentials), [`account_files`](#account_files), [`accounts`](#accounts), [`connect_requests`](#connect_requests), [`login_attempts`](#login_attempts), [`memberships`](#memberships), [`otp_codes`](#otp_codes), [`phone_change_requests`](#phone_change_requests), [`revoked_tokens`](#revoked_tokens), [`telegram_links`](#telegram_links), [`users`](#users)
- [Люди центра](#люди-центра): [`staff`](#staff), [`staff_invites`](#staff_invites), [`student_guardians`](#student_guardians), [`students`](#students)
- [Каталог и маркетплейс](#каталог-и-маркетплейс): [`catalog_leads`](#catalog_leads), [`course_access`](#course_access), [`course_permissions`](#course_permissions), [`course_requests`](#course_requests), [`courses`](#courses), [`nps_responses`](#nps_responses), [`ratings`](#ratings)
- [Учёба и журнал](#учёба-и-журнал): [`attendance`](#attendance), [`files`](#files), [`groups`](#groups), [`homework_submission_files`](#homework_submission_files), [`homework_submissions`](#homework_submissions), [`homeworks`](#homeworks), [`lesson_stories`](#lesson_stories), [`lesson_story_reactions`](#lesson_story_reactions), [`lessons`](#lessons), [`material_reminders`](#material_reminders), [`material_views`](#material_views), [`material_visibility`](#material_visibility), [`notifications`](#notifications), [`rooms`](#rooms), [`schedule_exceptions`](#schedule_exceptions), [`test_attempts`](#test_attempts), [`test_submissions`](#test_submissions), [`tests`](#tests)
- [Деньги: счета и платежи](#деньги-счета-и-платежи): [`acquiring_connections`](#acquiring_connections), [`acquiring_intents`](#acquiring_intents), [`acquiring_unmatched`](#acquiring_unmatched), [`charges`](#charges), [`discount_assignments`](#discount_assignments), [`discount_rules`](#discount_rules), [`idempotency_keys`](#idempotency_keys), [`invoice_events`](#invoice_events), [`invoices`](#invoices), [`ledger`](#ledger), [`lesson_balances`](#lesson_balances), [`payments`](#payments), [`topup_requests`](#topup_requests), [`transfer_requests`](#transfer_requests)
- [Касса и расходы](#касса-и-расходы): [`asset_issues`](#asset_issues), [`assets`](#assets), [`cash_settings`](#cash_settings), [`cash_shifts`](#cash_shifts), [`expenses`](#expenses), [`recurring_expenses`](#recurring_expenses)
- [Зарплата](#зарплата): [`salary_accruals`](#salary_accruals), [`salary_entries`](#salary_entries), [`salary_payouts`](#salary_payouts), [`salary_schemes`](#salary_schemes), [`staff_payout_methods`](#staff_payout_methods)
- [Баллы и награды](#баллы-и-награды): [`coin_rule_grants`](#coin_rule_grants), [`coin_rules`](#coin_rules), [`group_point_budgets`](#group_point_budgets), [`point_grants`](#point_grants), [`point_lots`](#point_lots), [`reward_orders`](#reward_orders), [`rewards`](#rewards), [`student_achievements`](#student_achievements)
- [Сообщения](#сообщения): [`dialog_reads`](#dialog_reads), [`dialogs`](#dialogs), [`messages`](#messages)
- [Аудит](#аудит): [`audit_log`](#audit_log), [`support_sessions`](#support_sessions)

## Платформа и тарифы

```mermaid
erDiagram
    branch_submissions {
        bigint id PK
        bigint center_id FK
        bigint branch_id FK
    }
    branches {
        bigint id PK
        bigint center_id FK
    }
    center_integrations {
        bigint center_id PK,FK
        text kind PK
    }
    center_profiles {
        bigint center_id PK,FK
    }
    centers {
        bigint id PK
        text plan_id FK
        bigint manager_id FK
        text offer_plan_id FK
        text scheduled_plan_id FK
    }
    managers {
        bigint id PK
    }
    plans {
        text id PK
    }
    platform_settings {
        text key PK
    }
    sms_packages {
        text id PK
    }
    sms_sales {
        text id PK
        bigint center_id FK
        text package_id FK
    }
    branches |o--o{ branch_submissions : "branch_id"
    centers ||--o{ branch_submissions : "center_id"
    centers ||--o{ branches : "center_id"
    centers ||--o{ center_integrations : "center_id"
    centers ||--o| center_profiles : "center_id"
    managers |o--o{ centers : "manager_id"
    plans |o--o{ centers : "offer_plan_id"
    plans ||--o{ centers : "plan_id"
    plans |o--o{ centers : "scheduled_plan_id"
    centers ||--o{ sms_sales : "center_id"
    sms_packages ||--o{ sms_sales : "package_id"
```

В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### branch_submissions

Заявки центров на публикацию филиала в каталоге и очередь модерации: адрес, координаты центра и геокодера, описания на трёх языках.

Требования: PLT-MOD· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `city` | `text` | NOT NULL | Город. |
| `district` | `text` | NOT NULL | Район. По умолчанию: `'Центр'::text`. |
| `address` | `text` | NOT NULL | Адрес. |
| `phone` | `text` | NOT NULL | Телефон филиала. По умолчанию: `''::text`. |
| `gps_lat` | `double precision` | NOT NULL | Широта, указанная центром. |
| `gps_lng` | `double precision` | NOT NULL | Долгота, указанная центром. |
| `geo_lat` | `double precision` | NOT NULL | Широта по геокодеру. |
| `geo_lng` | `double precision` | NOT NULL | Долгота по геокодеру. |
| `desc_ru` | `text` | NOT NULL | Описание на русском. По умолчанию: `''::text`. |
| `desc_tj` | `text` | NOT NULL | Описание на таджикском. По умолчанию: `''::text`. |
| `desc_en` | `text` | NOT NULL | Описание на английском. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Статус записи. Значения: `pending`, `published`, `returned`, `rejected`. |
| `reason` | `text` | NOT NULL | Причина возврата или отклонения. По умолчанию: `''::text`. |
| `gps_ok` | `boolean` | NOT NULL | Точка центра совпала с геокодером. По умолчанию: `false`. |
| `submitted_at` | `timestamp with time zone` | NOT NULL | Когда подана заявка. По умолчанию: `now()`. |
| `submitted_by` | `text` | NOT NULL | Кто подал. По умолчанию: `''::text`. |
| `decided_at` | `timestamp with time zone` |  | Когда модератор принял решение. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал, к которому относится заявка на публикацию. |

<details><summary>Ограничения и индексы</summary>

```sql
branch_submissions_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'published'::text, 'returned'::text, 'rejected'::text])))
CREATE INDEX idx_branch_submissions_center ON public.branch_submissions USING btree (center_id)
CREATE INDEX idx_branch_submissions_status ON public.branch_submissions USING btree (status)
```

</details>

### branches

Филиалы центра как самостоятельные записи: основной филиал, статус «действует» или «приостановлен» при выходе за лимит тарифа. Статус не зависит от публикации в каталоге.

Требования: CTR-ORG-010, BR-044· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название. |
| `is_main` | `boolean` | NOT NULL | Основной филиал центра; у центра не больше одного. По умолчанию: `false`. |
| `status` | `text` | NOT NULL | Состояние филиала: active — действует, suspended — приостановлен сверх лимита тарифа. Значения: `active`, `suspended`. По умолчанию: `'active'::text`. |
| `suspended_reason` | `text` |  | Причина приостановки: plan_downgrade — переход на «Старт» при неоплате, plan_change — смена тарифа. Значения: `plan_downgrade`, `plan_change`. |
| `suspended_at` | `timestamp with time zone` |  | Когда филиал приостановлен; NULL — действует. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`branch_submissions`](#branch_submissions) (branch_id), [`cash_shifts`](#cash_shifts) (branch_id), [`expenses`](#expenses) (branch_id), [`groups`](#groups) (branch_id), [`memberships`](#memberships) (branch_id), [`rooms`](#rooms) (branch_id), [`schedule_exceptions`](#schedule_exceptions) (branch_id), [`staff_invites`](#staff_invites) (branch_id), [`students`](#students) (branch_id)

<details><summary>Ограничения и индексы</summary>

```sql
branches_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'suspended'::text])))
branches_suspended_reason_check: CHECK ((suspended_reason = ANY (ARRAY['plan_downgrade'::text, 'plan_change'::text])))
CREATE INDEX idx_branches_center_status ON public.branches USING btree (center_id, status, created_at, id)
CREATE UNIQUE INDEX uq_branches_center_main ON public.branches USING btree (center_id) WHERE is_main
CREATE UNIQUE INDEX uq_branches_center_name ON public.branches USING btree (center_id, lower(name))
```

</details>

### center_integrations

Включение интеграций (SMS, Telegram, push, эквайринг) для отдельного центра. Нет строки — интеграция выключена; ключи шлюзов хранятся в конфиге окружения.

Требования: PLT-CTR-040· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | PK<br>FK → [`centers`](#centers) | Центр, которому принадлежит запись. |
| `kind` | `text` | PK | Вид интеграции. Значения: `sms`, `telegram`, `push`, `acquiring`. |
| `enabled` | `boolean` | NOT NULL | Интеграция включена для центра. По умолчанию: `false`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
center_integrations_kind_check: CHECK ((kind = ANY (ARRAY['sms'::text, 'telegram'::text, 'push'::text, 'acquiring'::text])))
```

</details>

### center_profiles

Публичный профиль центра для каталога: направление, описание, год основания, логотип и баннер. Одна строка на центр.

Требования: CTR-*· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | PK<br>FK → [`centers`](#centers) | Центр (одна строка на центр). |
| `direction` | `text` | NOT NULL | Направление обучения. По умолчанию: `''::text`. |
| `description` | `text` | NOT NULL | Описание центра для каталога. По умолчанию: `''::text`. |
| `founded_year` | `integer` |  | Год основания. |
| `logo` | `text` | NOT NULL | Логотип (ссылка или ключ файла, по названию). По умолчанию: `''::text`. |
| `banner` | `text` | NOT NULL | Баннер (ссылка или ключ файла, по названию). По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

### centers

Учебные центры, подключённые к платформе: тариф, баланс на платформе, подписка, использование лимитов, статус.

Требования: PLT-CTR, BR-034· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `name` | `text` | NOT NULL | Название центра, уникально на платформе. |
| `city` | `text` | NOT NULL | Город. |
| `owner` | `text` | NOT NULL | Имя владельца центра. |
| `phone` | `text` | NOT NULL | Контактный телефон центра. |
| `plan_id` | `text` | FK → [`plans`](#plans)<br>NOT NULL | Текущий тариф. |
| `staff_used` | `integer` | NOT NULL | Сколько сотрудников использовано из лимита тарифа. По умолчанию: `0`. |
| `storage_used_gb` | `integer` | NOT NULL | Занятый объём хранилища, ГБ (по факту загруженных файлов). По умолчанию: `0`. |
| `branches_used` | `integer` | NOT NULL | Сколько филиалов использовано из лимита. По умолчанию: `0`. |
| `last_login_at` | `timestamp with time zone` |  | Последний вход в кабинет центра; NULL — ещё не входил. |
| `lessons_7d` | `integer` | NOT NULL | Число занятий за последние 7 дней, метрика активности *(по названию)*. По умолчанию: `0`. |
| `status` | `text` | NOT NULL | Решение платформы о центре: active или blocked. Блокировка сильнее любого состояния подписки. Значения: `active`, `blocked`. По умолчанию: `'active'::text`. |
| `expires_at` | `timestamp with time zone` |  | Когда истекает оплаченный период; NULL — бессрочно (бесплатный тариф). |
| `manager_id` | `bigint` | FK → [`managers`](#managers) | Закреплённый менеджер платформы. |
| `contacted` | `boolean` | NOT NULL | Менеджер связался с центром *(по названию)*. По умолчанию: `false`. |
| `reminded` | `boolean` | NOT NULL | Центру отправлено напоминание *(по названию)*. По умолчанию: `false`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `offer_plan_id` | `text` | FK → [`plans`](#plans) | Адресное предложение сменить тариф; NULL — предложения нет. |
| `subscription_state` | `text` | NOT NULL | Состояние подписки (active, grace, read_only, suspended); пересчитывает воркер от expires_at. По умолчанию: `'active'::text`. |
| `scheduled_plan_id` | `text` | FK → [`plans`](#plans) | Тариф для запланированного понижения после окончания оплаченного периода; NULL — не запланировано. |
| `downgraded_at` | `timestamp with time zone` |  | Когда центр автоматически переведён на тариф «Старт» при неоплате; NULL — не переводился. |
| `balance_somoni` | `numeric(14,2)` | NOT NULL | Баланс центра на платформе; кэш, источник истины — ledger; сомони с точностью до дирама. По умолчанию: `0`. |
| `overdraft_limit_somoni` | `numeric(14,2)` | NOT NULL | Лимит овердрафта; в первой версии всегда 0 (BR-005/BR-006); сомони с точностью до дирама. По умолчанию: `0`. |
| `grade_scale` | `smallint` | NOT NULL | Шкала оценок центра: 5 или 100, по умолчанию 5; меняет владелец (BR-057). По умолчанию: `5`. |
| `contract_template` | `text` | NOT NULL | Текст договора с родителем с полями {ребёнок}, {родитель}, {группа}, {цена}, {дата}; пусто — договор не формируется (BR-061). По умолчанию: `''::text`. |

**Ссылаются сюда:** [`acquiring_connections`](#acquiring_connections) (center_id), [`acquiring_intents`](#acquiring_intents) (center_id), [`acquiring_unmatched`](#acquiring_unmatched) (center_id), [`asset_issues`](#asset_issues) (center_id), [`assets`](#assets) (center_id), [`branch_submissions`](#branch_submissions) (center_id), [`branches`](#branches) (center_id), [`cash_settings`](#cash_settings) (center_id), [`cash_shifts`](#cash_shifts) (center_id), [`catalog_leads`](#catalog_leads) (tenant_id), [`center_integrations`](#center_integrations) (center_id), [`center_profiles`](#center_profiles) (center_id), [`charges`](#charges) (center_id), [`coin_rule_grants`](#coin_rule_grants) (center_id), [`coin_rules`](#coin_rules) (center_id), [`course_access`](#course_access) (center_id), [`course_permissions`](#course_permissions) (center_id), [`course_requests`](#course_requests) (center_id), [`courses`](#courses) (owner_center_id), [`discount_assignments`](#discount_assignments) (center_id), [`discount_rules`](#discount_rules) (center_id), [`expenses`](#expenses) (center_id), [`files`](#files) (center_id), [`groups`](#groups) (center_id), [`homeworks`](#homeworks) (center_id), [`invoices`](#invoices) (center_id), [`ledger`](#ledger) (center_id), [`lesson_stories`](#lesson_stories) (center_id), [`lessons`](#lessons) (center_id), [`material_reminders`](#material_reminders) (center_id), [`material_views`](#material_views) (center_id), [`material_visibility`](#material_visibility) (center_id), [`memberships`](#memberships) (tenant_id), [`notifications`](#notifications) (center_id), [`nps_responses`](#nps_responses) (tenant_id), [`payments`](#payments) (center_id), [`point_grants`](#point_grants) (center_id), [`point_lots`](#point_lots) (center_id), [`ratings`](#ratings) (center_id), [`recurring_expenses`](#recurring_expenses) (center_id), [`reward_orders`](#reward_orders) (center_id), [`rewards`](#rewards) (center_id), [`rooms`](#rooms) (center_id), [`salary_accruals`](#salary_accruals) (center_id), [`salary_entries`](#salary_entries) (center_id), [`salary_payouts`](#salary_payouts) (center_id), [`salary_schemes`](#salary_schemes) (center_id), [`schedule_exceptions`](#schedule_exceptions) (center_id), [`sms_sales`](#sms_sales) (center_id), [`staff`](#staff) (center_id), [`staff_invites`](#staff_invites) (center_id), [`staff_payout_methods`](#staff_payout_methods) (center_id), [`student_achievements`](#student_achievements) (center_id), [`student_guardians`](#student_guardians) (tenant_id), [`students`](#students) (center_id), [`support_sessions`](#support_sessions) (center_id), [`tests`](#tests) (center_id), [`topup_requests`](#topup_requests) (center_id), [`transfer_requests`](#transfer_requests) (center_id), [`users`](#users) (tenant_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (name)
centers_branches_used_check: CHECK ((branches_used >= 0))
centers_contract_template_check: CHECK ((char_length(contract_template) <= 20000))
centers_grade_scale_check: CHECK ((grade_scale = ANY (ARRAY[5, 100])))
centers_overdraft_limit_somoni_check: CHECK ((overdraft_limit_somoni >= (0)::numeric))
centers_staff_used_check: CHECK ((staff_used >= 0))
centers_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
centers_storage_used_gb_check: CHECK ((storage_used_gb >= 0))
CREATE INDEX idx_centers_city ON public.centers USING btree (city)
CREATE INDEX idx_centers_plan_id ON public.centers USING btree (plan_id)
CREATE INDEX idx_centers_status ON public.centers USING btree (status)
```

</details>

### managers

Менеджеры платформы, которые сопровождают центры (закрепляются за центром в centers.manager_id).

Требования: PLT-CTR· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `name` | `text` | NOT NULL | Имя менеджера платформы, уникально. |
| `active` | `boolean` | NOT NULL | Менеджер работает. По умолчанию: `true`. |

**Ссылаются сюда:** [`centers`](#centers) (manager_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (name)
```

</details>

### plans

Тарифы платформы: цена, лимиты (сотрудники, хранилище, филиалы) и включённые модули.

Требования: PLT-TRF· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `text` | PK | Код тарифа (строка, например free). |
| `name` | `text` | NOT NULL | Название тарифа, уникально. |
| `limit_staff` | `integer` | NOT NULL | Лимит сотрудников. |
| `limit_storage_gb` | `integer` | NOT NULL | Лимит файлового хранилища, ГБ. |
| `limit_branches` | `integer` | NOT NULL | Лимит филиалов. |
| `module_payroll` | `boolean` | NOT NULL | Включён модуль зарплат. По умолчанию: `false`. |
| `module_inventory` | `boolean` | NOT NULL | Включён модуль инвентаря. По умолчанию: `false`. |
| `module_crm` | `boolean` | NOT NULL | Включён модуль CRM (лиды). По умолчанию: `false`. |
| `active` | `boolean` | NOT NULL | Тариф доступен для выбора. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Цена тарифа за период; сомони с точностью до дирама. По умолчанию: `0`. |

**Ссылаются сюда:** [`centers`](#centers) (offer_plan_id), [`centers`](#centers) (plan_id), [`centers`](#centers) (scheduled_plan_id), [`invoices`](#invoices) (plan_from_id), [`invoices`](#invoices) (plan_to_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (name)
plans_limit_branches_check: CHECK ((limit_branches >= 1))
plans_limit_staff_check: CHECK ((limit_staff >= 1))
plans_limit_storage_gb_check: CHECK ((limit_storage_gb >= 1))
plans_price_somoni_check: CHECK ((price_somoni >= (0)::numeric))
```

</details>

### platform_settings

Настройки платформы в формате ключ–значение; допустимые ключи задаются в коде. Первый ключ — возраст самостоятельного входа ребёнка.

Требования: BR-036· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `key` | `text` | PK | Ключ настройки (допустимые ключи заданы в коде). |
| `value` | `text` | NOT NULL | Значение настройки строкой. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

### sms_packages

Каталог SMS-пакетов, которые платформа продаёт центрам.

Требования: PLT-SMS· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `text` | PK | Код пакета. |
| `sms` | `integer` | NOT NULL | Число SMS в пакете. |
| `description` | `text` | NOT NULL | Описание пакета. По умолчанию: `''::text`. |
| `active` | `boolean` | NOT NULL | Пакет продаётся. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Сумма в сомони с точностью до дирама. |

**Ссылаются сюда:** [`sms_sales`](#sms_sales) (package_id)

<details><summary>Ограничения и индексы</summary>

```sql
sms_packages_price_somoni_check: CHECK ((price_somoni >= (0)::numeric))
sms_packages_sms_check: CHECK ((sms > 0))
```

</details>

### sms_sales

Продажи и бонусные начисления SMS-пакетов центрам с остатком SMS. Цена фиксируется в строке продажи: смена цены пакета действует только на новые продажи.

Требования: PLT-SMS, BR-020· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `text` | PK | Номер продажи (из последовательности sms_sale_seq). |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `package_id` | `text` | FK → [`sms_packages`](#sms_packages)<br>NOT NULL | Проданный пакет. |
| `sms` | `integer` | NOT NULL | Сколько SMS начислено. |
| `remaining` | `integer` | NOT NULL | Остаток неизрасходованных SMS. |
| `bought_at` | `timestamp with time zone` | NOT NULL | Когда куплен пакет. По умолчанию: `now()`. |
| `status` | `text` | NOT NULL | paid — оплачен, bonus — подарен. Значения: `paid`, `bonus`. |
| `method` | `text` | NOT NULL | Способ оплаты. По умолчанию: `''::text`. |
| `reference` | `text` | NOT NULL | Номер документа или транзакции для сверки. По умолчанию: `''::text`. |
| `reason` | `text` | NOT NULL | Причина действия, видна в истории и журнале. По умолчанию: `''::text`. |
| `actor_name` | `text` | NOT NULL | Кто выполнил действие (имя для истории). По умолчанию: `''::text`. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Цена на момент продажи; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
sms_sales_remaining_check: CHECK ((remaining >= 0))
sms_sales_status_check: CHECK ((status = ANY (ARRAY['paid'::text, 'bonus'::text])))
CREATE INDEX idx_sms_sales_center ON public.sms_sales USING btree (center_id)
CREATE INDEX idx_sms_sales_package ON public.sms_sales USING btree (package_id)
CREATE INDEX idx_sms_sales_status ON public.sms_sales USING btree (status)
```

</details>

## Идентификация и доступ

```mermaid
erDiagram
    access_credentials {
        bigint id PK
    }
    account_files {
        bigint id PK
        bigint account_id FK
        bigint student_id FK
    }
    accounts {
        bigint id PK
        bigint avatar_file_id FK
    }
    connect_requests {
        bigint id PK
    }
    login_attempts {
        text login PK
    }
    memberships {
        bigint id PK
        bigint account_id FK
        bigint tenant_id FK
        bigint branch_id FK
    }
    otp_codes {
        text phone PK
    }
    phone_change_requests {
        bigint account_id PK,FK
    }
    revoked_tokens {
        text jti PK
    }
    telegram_links {
        bigint account_id PK,FK
    }
    users {
        bigint id PK
        bigint tenant_id FK
    }
    accounts ||--o{ account_files : "account_id"
    students |o--o{ account_files : "student_id"
    account_files |o--o{ accounts : "avatar_file_id"
    accounts ||--o{ memberships : "account_id"
    branches |o--o{ memberships : "branch_id"
    accounts ||--o| phone_change_requests : "account_id"
    accounts ||--o| telegram_links : "account_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (2) не показаны; таблицы из других доменов показаны без полей: [`students`](#students), [`branches`](#branches). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### access_credentials

Логины и пароли (bcrypt) сотрудников и учеников, выданные центром. Логин уникален на платформе.

Требования: BR-025· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `owner_kind` | `text` | NOT NULL | Чья учётка: сотрудника или ученика. Значения: `staff`, `student`. |
| `owner_id` | `bigint` | NOT NULL | id в staff или students, в зависимости от owner_kind (без FK). |
| `login` | `text` | NOT NULL | Логин, уникален на платформе. |
| `password_hash` | `text` | NOT NULL | Хеш пароля (bcrypt). |
| `must_change` | `boolean` | NOT NULL | При входе нужно сменить пароль. По умолчанию: `true`. |
| `issued_at` | `timestamp with time zone` | NOT NULL | Когда выданы данные для входа. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (login)
UNIQUE (owner_kind, owner_id)
access_credentials_owner_kind_check: CHECK ((owner_kind = ANY (ARRAY['staff'::text, 'student'::text])))
```

</details>

### account_files

Личные файлы аккаунта: аватар и фото ребёнка; вне квоты центра, загрузка по предподписанной ссылке.

Требования: SYS-ACC-050, BR-050· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Кто загрузил. |
| `kind` | `text` | NOT NULL | avatar или child_photo. Значения: `avatar`, `child_photo`. |
| `student_id` | `bigint` | FK → [`students`](#students) | Ребёнок (для child_photo). |
| `content_type` | `text` | NOT NULL | image/jpeg, image/png или image/webp. Значения: `image/jpeg`, `image/png`, `image/webp`. |
| `size_bytes` | `bigint` | NOT NULL | Размер, до 5 МБ. |
| `storage_key` | `text` | NOT NULL | Ключ объекта в хранилище (префикс personal/). |
| `status` | `text` | NOT NULL | pending до подтверждения загрузки, затем uploaded. Значения: `pending`, `uploaded`. По умолчанию: `'pending'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`accounts`](#accounts) (avatar_file_id), [`students`](#students) (photo_file_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (storage_key)
account_files_check: CHECK (((kind = 'child_photo'::text) = (student_id IS NOT NULL)))
account_files_content_type_check: CHECK ((content_type = ANY (ARRAY['image/jpeg'::text, 'image/png'::text, 'image/webp'::text])))
account_files_kind_check: CHECK ((kind = ANY (ARRAY['avatar'::text, 'child_photo'::text])))
account_files_size_bytes_check: CHECK (((size_bytes >= 1) AND (size_bytes <= 5242880)))
account_files_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'uploaded'::text])))
CREATE INDEX idx_account_files_account ON public.account_files USING btree (account_id)
```

</details>

### accounts

Единый аккаунт человека по номеру телефона (E.164) для мобильного входа по SMS-коду. Роли задаются членствами, а не аккаунтом.

Требования: BR-035, BR-036· создана в `0004_identity`· изменена в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `phone` | `text` | NOT NULL | Номер телефона в формате E.164, уникален. |
| `display_name` | `text` | NOT NULL | Отображаемое имя. По умолчанию: `''::text`. |
| `locale` | `text` | NOT NULL | Язык интерфейса и уведомлений. Значения: `ru`, `tg`. По умолчанию: `'ru'::text`. |
| `status` | `text` | NOT NULL | Аккаунт активен или заблокирован. Значения: `active`, `blocked`. По умолчанию: `'active'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `avatar_file_id` | `bigint` | FK → [`account_files`](#account_files) | Аватар (account_files). |

**Ссылаются сюда:** [`account_files`](#account_files) (account_id), [`acquiring_intents`](#acquiring_intents) (payer_account_id), [`cash_shifts`](#cash_shifts) (opened_by), [`catalog_leads`](#catalog_leads) (account_id), [`dialog_reads`](#dialog_reads) (account_id), [`dialogs`](#dialogs) (account_a), [`dialogs`](#dialogs) (account_b), [`lesson_story_reactions`](#lesson_story_reactions) (account_id), [`memberships`](#memberships) (account_id), [`messages`](#messages) (sender_account_id), [`notifications`](#notifications) (account_id), [`nps_responses`](#nps_responses) (rater_account_id), [`phone_change_requests`](#phone_change_requests) (account_id), [`ratings`](#ratings) (author_account_id), [`reward_orders`](#reward_orders) (ordered_by_account_id), [`staff`](#staff) (account_id), [`staff_invites`](#staff_invites) (account_id), [`student_guardians`](#student_guardians) (account_id), [`students`](#students) (account_id), [`telegram_links`](#telegram_links) (account_id), [`transfer_requests`](#transfer_requests) (parent_account_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (phone)
accounts_locale_check: CHECK ((locale = ANY (ARRAY['ru'::text, 'tg'::text])))
accounts_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
```

</details>

### connect_requests

Заявки на подключение нового центра. Самостоятельной регистрации нет: SuperAdmin рассматривает заявку и создаёт центр.

Требования: PLT-CTR-070, PLT-CTR-020· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_name` | `text` | NOT NULL | Название будущего центра. |
| `city` | `text` | NOT NULL | Город. |
| `direction` | `text` | NOT NULL | Направление обучения. |
| `owner_name` | `text` | NOT NULL | Имя владельца. |
| `phone` | `text` | NOT NULL | Телефон: одна заявка на рассмотрении на номер. |
| `email` | `text` | NOT NULL | Email. По умолчанию: `''::text`. |
| `comment` | `text` | NOT NULL | Комментарий заявителя. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Статус записи. Значения: `pending`, `processed`, `declined`. По умолчанию: `'pending'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `center_id` | `bigint` |  | Центр, созданный по заявке (без FK). |
| `decline_reason` | `text` | NOT NULL | Причина отклонения. По умолчанию: `''::text`. |
| `processed_at` | `timestamp with time zone` |  | Когда заявка рассмотрена. |

<details><summary>Ограничения и индексы</summary>

```sql
connect_requests_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'processed'::text, 'declined'::text])))
CREATE INDEX idx_connect_requests_status ON public.connect_requests USING btree (status)
```

</details>

### login_attempts

Защита от подбора пароля: после 5 неудач подряд логин блокируется на 15 минут.

Требования: BR-025, SYS-ACC-020· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `login` | `text` | PK | Логин. |
| `fail_count` | `integer` | NOT NULL | Неудачных попыток подряд. По умолчанию: `0`. |
| `locked_until` | `timestamp with time zone` |  | До какого момента вход заблокирован. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

### memberships

Членства: роль аккаунта в конкретном центре. У человека может быть несколько ролей, по строке на роль.

Требования: BR-035, BR-038, BR-040· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт человека. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, в котором действует роль. |
| `role` | `text` | NOT NULL | Роль в центре. Значения: `owner`, `admin`, `cashier`, `teacher`, `student`, `parent`. |
| `status` | `text` | NOT NULL | active или revoked (роль отозвана). Значения: `active`, `revoked`. По умолчанию: `'active'::text`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал; обязателен для admin и cashier, проверяется в сервисе (BR-038). |
| `created_by` | `text` | NOT NULL | Кто создал запись. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
memberships_role_check: CHECK ((role = ANY (ARRAY['owner'::text, 'admin'::text, 'cashier'::text, 'teacher'::text, 'student'::text, 'parent'::text])))
memberships_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'revoked'::text])))
CREATE INDEX idx_memberships_tenant ON public.memberships USING btree (tenant_id, role)
CREATE UNIQUE INDEX uq_membership ON public.memberships USING btree (account_id, tenant_id, role)
```

</details>

### otp_codes

Одноразовые коды входа по SMS: хеш кода, срок жизни, счётчик попыток. Одна строка на телефон.

Требования: SYS-ACC-030· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `phone` | `text` | PK | Телефон, на который отправлен код. |
| `code_hash` | `text` | NOT NULL | Хеш кода (сам код не хранится). |
| `expires_at` | `timestamp with time zone` | NOT NULL | До какого момента код действует. |
| `attempts` | `integer` | NOT NULL | Число попыток ввода. По умолчанию: `0`. |
| `requested_at` | `timestamp with time zone` | NOT NULL | Когда код запрошен. По умолчанию: `now()`. |

### phone_change_requests

Запрос смены телефона: хэш кода, отправленного на новый номер; отдельно от кодов входа.

Требования: SYS-ACC-050, BR-025· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `account_id` | `bigint` | PK<br>FK → [`accounts`](#accounts) | Аккаунт, меняющий номер. |
| `new_phone` | `text` | NOT NULL | Новый номер (E.164). |
| `code_hash` | `text` | NOT NULL | Хэш кода (bcrypt). |
| `expires_at` | `timestamp with time zone` | NOT NULL | Срок кода или окончание блокировки. |
| `attempts` | `integer` | NOT NULL | Неверных попыток. По умолчанию: `0`. |
| `requested_at` | `timestamp with time zone` | NOT NULL | Когда отправлен код (частота запросов). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_phone_change_requests_phone ON public.phone_change_requests USING btree (new_phone)
```

</details>

### revoked_tokens

Отозванные refresh-токены (выход из системы): хранится только идентификатор jti, не сам токен. Записи после истечения срока удаляет воркер.

Требования: SYS-ACC-030· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `jti` | `text` | PK | Уникальный идентификатор отозванного токена (claim jti). |
| `revoked_at` | `timestamp with time zone` | NOT NULL | Когда токен отозван (UTC). По умолчанию: `now()`. |
| `expires_at` | `timestamp with time zone` | NOT NULL | Когда истекает срок токена; после него запись можно удалить. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_revoked_tokens_expires_at ON public.revoked_tokens USING btree (expires_at)
```

</details>

### telegram_links

Привязка аккаунта к чату Telegram для доставки уведомлений: пользователь делится контактом с ботом, аккаунт находится по телефону.

Требования: INT-NTF-010· создана в `0004_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `account_id` | `bigint` | PK<br>FK → [`accounts`](#accounts) | Аккаунт (один аккаунт — один чат). |
| `chat_id` | `bigint` | NOT NULL | id чата Telegram, уникален. |
| `linked_at` | `timestamp with time zone` | NOT NULL | Когда привязан. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE UNIQUE INDEX uq_telegram_chat ON public.telegram_links USING btree (chat_id)
```

</details>

### users

Веб-учётки с входом по логину и паролю: SuperAdmin и сотрудники центров. tenant_id изолирует данные центра, NULL у SuperAdmin.

Требования: BR-022, BR-025, SYS-ACC· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `login` | `text` | NOT NULL | Логин в нижнем регистре, уникален. |
| `password_hash` | `text` | NOT NULL | Хеш пароля (bcrypt). |
| `role` | `text` | NOT NULL | Роль веб-учётки. Значения: `superadmin`, `center_admin`, `cashier`, `teacher`, `student`, `parent`. |
| `name` | `text` | NOT NULL | Имя пользователя. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers) | Центр пользователя; NULL у SuperAdmin. |
| `must_change_password` | `boolean` | NOT NULL | При следующем входе нужно сменить пароль. По умолчанию: `true`. |
| `active` | `boolean` | NOT NULL | Учётка включена. По умолчанию: `true`. |
| `password_changed_at` | `timestamp with time zone` |  | Когда пароль меняли последний раз. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `temp_password_expires_at` | `timestamp with time zone` |  | Срок временного пароля (24 часа с выдачи); NULL — срок не задан. |

**Ссылаются сюда:** [`support_sessions`](#support_sessions) (user_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (login)
users_login_check: CHECK ((login ~ '^[a-z0-9][a-z0-9._-]{3,31}$'::text))
users_role_check: CHECK ((role = ANY (ARRAY['superadmin'::text, 'center_admin'::text, 'cashier'::text, 'teacher'::text, 'student'::text, 'parent'::text])))
CREATE INDEX idx_users_tenant_id ON public.users USING btree (tenant_id)
```

</details>

## Люди центра

```mermaid
erDiagram
    staff {
        bigint id PK
        bigint center_id FK
        bigint account_id FK
    }
    staff_invites {
        bigint id PK
        bigint center_id FK
        bigint account_id FK
        bigint branch_id FK
        bigint staff_id FK
    }
    student_guardians {
        bigint id PK
        bigint tenant_id FK
        bigint student_id FK
        bigint account_id FK
    }
    students {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint account_id FK
        bigint branch_id FK
        bigint photo_file_id FK
    }
    accounts |o--o{ staff : "account_id"
    accounts ||--o{ staff_invites : "account_id"
    branches |o--o{ staff_invites : "branch_id"
    staff |o--o{ staff_invites : "staff_id"
    accounts ||--o{ student_guardians : "account_id"
    students ||--o{ student_guardians : "student_id"
    accounts |o--o{ students : "account_id"
    branches |o--o{ students : "branch_id"
    groups |o--o{ students : "group_id"
    account_files |o--o{ students : "photo_file_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (4) не показаны; таблицы из других доменов показаны без полей: [`accounts`](#accounts), [`branches`](#branches), [`groups`](#groups), [`account_files`](#account_files). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### staff

Сотрудники центра (преподаватели, администраторы и кассиры): роль, филиал, статус, даты найма и увольнения.

Требования: CTR-*· создана в `0005_staff`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | ФИО сотрудника. |
| `role` | `text` | NOT NULL | Роль в центре. Значения: `teacher`, `admin`, `cashier`. |
| `phone` | `text` | NOT NULL | Телефон. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Работает или уволен. Значения: `active`, `dismissed`, `suspended`. |
| `hired_at` | `timestamp with time zone` | NOT NULL | Дата найма. По умолчанию: `now()`. |
| `dismissed_at` | `timestamp with time zone` |  | Дата увольнения. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `suspended_reason` | `text` |  | Причина приостановки сотрудника сверх лимита тарифа: plan_downgrade или plan_change. Значения: `plan_downgrade`, `plan_change`. |
| `suspended_at` | `timestamp with time zone` |  | Когда сотрудник приостановлен; NULL — не приостановлен. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт сотрудника по телефону для входа в Web-приложение; NULL — не привязан. |

**Ссылаются сюда:** [`course_permissions`](#course_permissions) (staff_id), [`courses`](#courses) (owner_staff_id), [`files`](#files) (staff_id), [`groups`](#groups) (teacher_id), [`homework_submissions`](#homework_submissions) (reviewed_by_staff_id), [`homeworks`](#homeworks) (created_by_staff_id), [`lesson_stories`](#lesson_stories) (teacher_id), [`lessons`](#lessons) (teacher_id), [`material_reminders`](#material_reminders) (staff_id), [`material_visibility`](#material_visibility) (updated_by), [`salary_accruals`](#salary_accruals) (teacher_id), [`salary_entries`](#salary_entries) (teacher_id), [`salary_payouts`](#salary_payouts) (teacher_id), [`salary_schemes`](#salary_schemes) (teacher_id), [`schedule_exceptions`](#schedule_exceptions) (substitute_teacher_id), [`staff_invites`](#staff_invites) (staff_id), [`staff_payout_methods`](#staff_payout_methods) (staff_id)

<details><summary>Ограничения и индексы</summary>

```sql
staff_role_check: CHECK ((role = ANY (ARRAY['teacher'::text, 'admin'::text, 'cashier'::text])))
staff_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'dismissed'::text, 'suspended'::text])))
staff_suspended_reason_check: CHECK ((suspended_reason = ANY (ARRAY['plan_downgrade'::text, 'plan_change'::text])))
CREATE INDEX idx_staff_account_id ON public.staff USING btree (account_id)
CREATE INDEX idx_staff_center ON public.staff USING btree (center_id)
CREATE INDEX idx_staff_status ON public.staff USING btree (status)
```

</details>

### staff_invites

Приглашение в штат существующего аккаунта: резервирует место по лимиту, 7 дней на ответ; сотрудник и членство создаются при принятии.

Требования: BR-041, SYS-ACC-040, BR-023· создана в `0005_staff`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Приглашённый аккаунт. |
| `role` | `text` | NOT NULL | teacher, admin или cashier. Значения: `teacher`, `admin`, `cashier`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал (обязателен для admin и cashier, BR-038). |
| `status` | `text` | NOT NULL | invited, accepted, declined, revoked или expired. Значения: `invited`, `accepted`, `declined`, `revoked`, `expired`. По умолчанию: `'invited'::text`. |
| `invited_by` | `text` | NOT NULL | Кто пригласил. По умолчанию: `''::text`. |
| `invited_at` | `timestamp with time zone` | NOT NULL | Когда отправлено. По умолчанию: `now()`. |
| `expires_at` | `timestamp with time zone` | NOT NULL | Срок ответа (7 дней). |
| `responded_at` | `timestamp with time zone` |  | Когда закрыто. |
| `staff_id` | `bigint` | FK → [`staff`](#staff) | Сотрудник, созданный при принятии. |

<details><summary>Ограничения и индексы</summary>

```sql
staff_invites_check: CHECK (((role = 'teacher'::text) OR (branch_id IS NOT NULL)))
staff_invites_role_check: CHECK ((role = ANY (ARRAY['teacher'::text, 'admin'::text, 'cashier'::text])))
staff_invites_status_check: CHECK ((status = ANY (ARRAY['invited'::text, 'accepted'::text, 'declined'::text, 'revoked'::text, 'expired'::text])))
CREATE INDEX idx_staff_invites_account ON public.staff_invites USING btree (account_id, status)
CREATE INDEX idx_staff_invites_center ON public.staff_invites USING btree (center_id, status)
CREATE UNIQUE INDEX uq_staff_invites_pending ON public.staff_invites USING btree (center_id, account_id) WHERE (status = 'invited'::text)
```

</details>

### student_guardians

Связь родителя или опекуна (аккаунт) с учеником. У ребёнка может быть несколько родителей, у родителя — несколько детей.

Требования: LRN-PRN-010/020, BR-036· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись (то же, что center_id в других таблицах). |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт родителя или опекуна. |
| `relation` | `text` | NOT NULL | Кем приходится ученику (мама, папа, опекун…). По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | active или revoked (связь снята). Значения: `active`, `revoked`. По умолчанию: `'active'::text`. |
| `created_by` | `text` | NOT NULL | Кто создал запись. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
student_guardians_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'revoked'::text])))
CREATE INDEX idx_guardians_account ON public.student_guardians USING btree (account_id, status)
CREATE INDEX idx_guardians_tenant ON public.student_guardians USING btree (tenant_id)
CREATE UNIQUE INDEX uq_guardian ON public.student_guardians USING btree (student_id, account_id)
```

</details>

### students

Ученики центра: контакты, группа, баллы, переплата, привязка к аккаунту. Единственная таблица с включённым RLS.

Требования: CTR-*, LRN-PRN-010· создана в `0007_learning`· RLS включён.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | ФИО ученика. |
| `phone` | `text` | NOT NULL | Телефон ученика. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Ученик активен или заблокирован. Значения: `active`, `blocked`. |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Основная группа ученика. |
| `joined_at` | `timestamp with time zone` | NOT NULL | Когда зачислен. По умолчанию: `now()`. |
| `coin` | `integer` | NOT NULL | Баллы ученика; кэш суммы remaining активных point_lots. По умолчанию: `0`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт для входа; NULL — профиль ребёнка без своего входа. |
| `birth_date` | `date` |  | Дата рождения; нужна для возрастного порога самостоятельного входа (BR-036). |
| `overpay_somoni` | `numeric(14,2)` | NOT NULL | Переплата ученика; на другие месяцы не распределяется; сомони с точностью до дирама. По умолчанию: `0`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал ученика (BR-038): задаётся при создании администратором; NULL — виден только владельцу. |
| `photo_file_id` | `bigint` | FK → [`account_files`](#account_files) | Фото ребёнка от родителя; центру не отдаётся (BR-050). |
| `profile_name` | `text` | NOT NULL | Имя ребёнка в профиле семьи; ФИО ведёт центр. По умолчанию: `''::text`. |

**Ссылаются сюда:** [`account_files`](#account_files) (student_id), [`acquiring_intents`](#acquiring_intents) (student_id), [`attendance`](#attendance) (student_id), [`catalog_leads`](#catalog_leads) (student_id), [`charges`](#charges) (student_id), [`coin_rule_grants`](#coin_rule_grants) (student_id), [`discount_assignments`](#discount_assignments) (student_id), [`files`](#files) (student_id), [`homework_submissions`](#homework_submissions) (student_id), [`lesson_balances`](#lesson_balances) (student_id), [`material_views`](#material_views) (student_id), [`nps_responses`](#nps_responses) (student_id), [`payments`](#payments) (student_id), [`point_grants`](#point_grants) (student_id), [`point_lots`](#point_lots) (student_id), [`ratings`](#ratings) (student_id), [`reward_orders`](#reward_orders) (student_id), [`student_achievements`](#student_achievements) (student_id), [`student_guardians`](#student_guardians) (student_id), [`test_attempts`](#test_attempts) (student_id), [`test_submissions`](#test_submissions) (student_id), [`transfer_requests`](#transfer_requests) (student_id)

<details><summary>Ограничения и индексы</summary>

```sql
students_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
CREATE INDEX idx_students_account ON public.students USING btree (account_id)
CREATE INDEX idx_students_branch_id ON public.students USING btree (branch_id)
CREATE INDEX idx_students_center ON public.students USING btree (center_id)
CREATE INDEX idx_students_group ON public.students USING btree (group_id)
POLICY students_tenant_isolation USING (center_id = (NULLIF(current_setting('app.tenant_id'::text, true), ''::text))::bigint) WITH CHECK (center_id = (NULLIF(current_setting('app.tenant_id'::text, true), ''::text))::bigint)
```

</details>

## Каталог и маркетплейс

```mermaid
erDiagram
    catalog_leads {
        bigint id PK
        bigint tenant_id FK
        bigint group_id FK
        bigint account_id FK
        bigint student_id FK
    }
    course_access {
        bigint id PK
        bigint center_id FK
        bigint course_id FK
    }
    course_permissions {
        bigint id PK
        bigint center_id FK
        bigint course_id FK
        bigint staff_id FK
    }
    course_requests {
        bigint id PK
        bigint center_id FK
        bigint course_id FK
    }
    courses {
        bigint id PK
        bigint owner_center_id FK
        bigint owner_staff_id FK
        bigint cover_file_id FK
    }
    nps_responses {
        bigint id PK
        bigint tenant_id FK
        bigint student_id FK
        bigint rater_account_id FK
    }
    ratings {
        bigint id PK
        bigint center_id FK
        bigint author_account_id FK
        bigint student_id FK
    }
    accounts |o--o{ catalog_leads : "account_id"
    groups |o--o{ catalog_leads : "group_id"
    students |o--o{ catalog_leads : "student_id"
    courses ||--o{ course_access : "course_id"
    courses ||--o{ course_permissions : "course_id"
    staff ||--o{ course_permissions : "staff_id"
    courses ||--o{ course_requests : "course_id"
    files |o--o{ courses : "cover_file_id"
    staff |o--o{ courses : "owner_staff_id"
    accounts |o--o{ nps_responses : "rater_account_id"
    students ||--o{ nps_responses : "student_id"
    accounts ||--o{ ratings : "author_account_id"
    students ||--o{ ratings : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (7) не показаны; таблицы из других доменов показаны без полей: [`accounts`](#accounts), [`groups`](#groups), [`students`](#students), [`staff`](#staff), [`files`](#files). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### catalog_leads

Лиды центра из публичного каталога: заявка на пробный урок без аккаунта, воронка статусов до зачисления.

Требования: LRN-CAT-010, CTR-CRM-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись (то же, что center_id в других таблицах). |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Желаемая группа (необязательно). |
| `name` | `text` | NOT NULL | ФИО ученика. |
| `phone` | `text` | NOT NULL | Телефон родителя (E.164). |
| `source` | `text` | NOT NULL | Источник заявки, по умолчанию catalog. Значения: `catalog`, `app`, `call`, `visit`, `social`. По умолчанию: `'catalog'::text`. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Этап воронки. Значения: `new`, `contacted`, `trial_booked`, `came`, `no_show`, `enrolled`, `lost`. По умолчанию: `'new'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `parent_name` | `text` | NOT NULL | Имя родителя; при зачислении становится именем его аккаунта. По умолчанию: `''::text`. |
| `trial_date` | `date` |  | Дата пробного урока. |
| `lost_reason` | `text` | NOT NULL | Причина отказа. По умолчанию: `''::text`. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт родителя (заявка из Web-приложения). |
| `student_id` | `bigint` | FK → [`students`](#students) | Ученик, созданный при зачислении. |
| `requests` | `integer` | NOT NULL | Обращений, объединённых в заявку (BR-056). По умолчанию: `1`. |

<details><summary>Ограничения и индексы</summary>

```sql
catalog_leads_lost_reason_check: CHECK ((char_length(lost_reason) <= 300))
catalog_leads_requests_check: CHECK ((requests >= 1))
catalog_leads_source_check: CHECK ((source = ANY (ARRAY['catalog'::text, 'app'::text, 'call'::text, 'visit'::text, 'social'::text])))
catalog_leads_status_check: CHECK ((status = ANY (ARRAY['new'::text, 'contacted'::text, 'trial_booked'::text, 'came'::text, 'no_show'::text, 'enrolled'::text, 'lost'::text])))
CREATE INDEX idx_catalog_leads_account ON public.catalog_leads USING btree (account_id) WHERE (account_id IS NOT NULL)
CREATE INDEX idx_catalog_leads_open_phone ON public.catalog_leads USING btree (tenant_id, phone) WHERE (status <> ALL (ARRAY['enrolled'::text, 'lost'::text]))
CREATE INDEX idx_catalog_leads_tenant ON public.catalog_leads USING btree (tenant_id, status)
```

</details>

### course_access

Доступы центров к курсам магазина: источник (счёт, баланс, бонус), отзыв, версия курса на момент передачи. Один активный доступ на пару центр–курс.

Требования: BR-014, BR-015· создана в `0006_catalog`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `course_id` | `bigint` | FK → [`courses`](#courses)<br>NOT NULL | Курс магазина. |
| `source` | `text` | NOT NULL | Откуда доступ: оплата счёта, списание с баланса или бонус. Значения: `invoice`, `balance`, `bonus`. |
| `invoice_id` | `text` |  | Счёт, по которому выдан доступ (без FK). |
| `reason` | `text` | NOT NULL | Причина действия, видна в истории и журнале. По умолчанию: `''::text`. |
| `granted_at` | `timestamp with time zone` | NOT NULL | Когда выдан доступ. По умолчанию: `now()`. |
| `status` | `text` | NOT NULL | active или revoked. Значения: `active`, `revoked`. |
| `revoked_at` | `timestamp with time zone` |  | Когда отозван. |
| `revoke_reason` | `text` | NOT NULL | Причина отзыва. По умолчанию: `''::text`. |
| `version_lessons` | `integer` | NOT NULL | Число уроков курса на момент передачи (BR-015). По умолчанию: `0`. |
| `version_tests` | `integer` | NOT NULL | Число тестов курса на момент передачи. По умолчанию: `0`. |

<details><summary>Ограничения и индексы</summary>

```sql
course_access_source_check: CHECK ((source = ANY (ARRAY['invoice'::text, 'balance'::text, 'bonus'::text])))
course_access_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'revoked'::text])))
CREATE INDEX idx_course_access_center ON public.course_access USING btree (center_id)
CREATE INDEX idx_course_access_course ON public.course_access USING btree (course_id)
CREATE UNIQUE INDEX uq_course_access_active ON public.course_access USING btree (center_id, course_id) WHERE (status = 'active'::text)
```

</details>

### course_permissions

Разрешения преподавателям на курсы каталога центра: преподаватель видит в «Каталоге центра» и прикрепляет к своим группам только разрешённые курсы.

Требования: BR-043· создана в `0006_catalog`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `course_id` | `bigint` | FK → [`courses`](#courses)<br>NOT NULL | Курс магазина. |
| `staff_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель центра, которому открыт курс. |
| `granted_by` | `bigint` |  | Кто выдал разрешение (users.id); NULL — сидер или неизвестно. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (center_id, course_id, staff_id)
```

</details>

### course_requests

Заявки центров на покупку курса из магазина и решение по ним.

Требования: Маркетплейс· создана в `0006_catalog`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `course_id` | `bigint` | FK → [`courses`](#courses)<br>NOT NULL | Курс магазина. |
| `status` | `text` | NOT NULL | new → invoiced → fulfilled или rejected. Значения: `new`, `invoiced`, `fulfilled`, `rejected`. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `invoice_id` | `text` |  | Выставленный счёт (без FK). |
| `reason` | `text` | NOT NULL | Причина отклонения. По умолчанию: `''::text`. |
| `decided_at` | `timestamp with time zone` |  | Когда принято решение. |

<details><summary>Ограничения и индексы</summary>

```sql
course_requests_status_check: CHECK ((status = ANY (ARRAY['new'::text, 'invoiced'::text, 'fulfilled'::text, 'rejected'::text])))
CREATE INDEX idx_course_requests_center ON public.course_requests USING btree (center_id)
CREATE INDEX idx_course_requests_course ON public.course_requests USING btree (course_id)
CREATE INDEX idx_course_requests_status ON public.course_requests USING btree (status)
```

</details>

### courses

Курсы магазина методик: платформенные (owner_center_id = NULL) и собственные курсы центров. Программа (модули → уроки → материалы) хранится JSONB-документом.

Требования: BR-014, BR-015· создана в `0006_catalog`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `title` | `text` | NOT NULL | Название курса (уникально среди курсов платформы и отдельно у каждого центра). |
| `direction` | `text` | NOT NULL | Направление. |
| `description` | `text` | NOT NULL | Описание курса. По умолчанию: `''::text`. |
| `note` | `text` | NOT NULL | Служебная заметка. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | draft — черновик, published — в магазине, private — скрыт. Значения: `draft`, `published`, `private`. |
| `owner_center_id` | `bigint` | FK → [`centers`](#centers) | Центр-владелец; NULL — курс платформы. |
| `lessons` | `integer` | NOT NULL | Число уроков в программе. По умолчанию: `0`. |
| `tests` | `integer` | NOT NULL | Число тестов в программе. По умолчанию: `0`. |
| `buyers_other` | `integer` | NOT NULL | Демо-счётчик покупателей вне системы. По умолчанию: `0`. |
| `content` | `jsonb` | NOT NULL | Программа курса: дерево модулей, уроков и материалов (JSONB). По умолчанию: `'{"modules": []}'::jsonb`. |
| `content_seq` | `bigint` | NOT NULL | Счётчик id узлов программы. По умолчанию: `1`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Цена курса для центров; сомони с точностью до дирама. По умолчанию: `0`. |
| `owner_staff_id` | `bigint` | FK → [`staff`](#staff) | Личный курс преподавателя (staff.id); NULL — курс платформы или каталога центра. |
| `cover_file_id` | `bigint` | FK → [`files`](#files) | Файл обложки в хранилище центра-владельца (files.id, ADR 0019); NULL — стандартная обложка по направлению. Через API не задаётся, его ставят демо-данные. |

**Ссылаются сюда:** [`course_access`](#course_access) (course_id), [`course_permissions`](#course_permissions) (course_id), [`course_requests`](#course_requests) (course_id), [`groups`](#groups) (course_id), [`homeworks`](#homeworks) (source_course_id), [`material_reminders`](#material_reminders) (course_id), [`material_views`](#material_views) (course_id), [`material_visibility`](#material_visibility) (course_id), [`tests`](#tests) (source_course_id)

<details><summary>Ограничения и индексы</summary>

```sql
courses_owner_staff_has_center: CHECK (((owner_staff_id IS NULL) OR (owner_center_id IS NOT NULL)))
courses_price_somoni_check: CHECK ((price_somoni >= (0)::numeric))
courses_status_check: CHECK ((status = ANY (ARRAY['draft'::text, 'published'::text, 'private'::text])))
CREATE INDEX idx_courses_direction ON public.courses USING btree (direction)
CREATE INDEX idx_courses_owner ON public.courses USING btree (owner_center_id)
CREATE INDEX idx_courses_owner_staff ON public.courses USING btree (owner_staff_id) WHERE (owner_staff_id IS NOT NULL)
CREATE INDEX idx_courses_status ON public.courses USING btree (status)
CREATE UNIQUE INDEX uq_courses_center_catalog_title ON public.courses USING btree (owner_center_id, lower(title)) WHERE ((owner_center_id IS NOT NULL) AND (owner_staff_id IS NULL))
CREATE UNIQUE INDEX uq_courses_platform_title ON public.courses USING btree (lower(title)) WHERE (owner_center_id IS NULL)
CREATE UNIQUE INDEX uq_courses_teacher_title ON public.courses USING btree (owner_staff_id, lower(title)) WHERE (owner_staff_id IS NOT NULL)
```

</details>

### nps_responses

Оценки качества уроков (1–5 звёзд): ежемесячный опрос и опрос после пробного занятия. Оценка 1–3 помечается тревожной.

Требования: LRN-PRN-040, CTR-ANL-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись (то же, что center_id в других таблицах). |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `rater_account_id` | `bigint` | FK → [`accounts`](#accounts) | Кто оценил (ученик или родитель). |
| `kind` | `text` | NOT NULL | monthly — ежемесячный опрос, trial — после пробного занятия. Значения: `monthly`, `trial`. |
| `period` | `date` |  | Для monthly — первое число месяца. |
| `stars` | `integer` | NOT NULL | Оценка 1–5. |
| `comment` | `text` | NOT NULL | Комментарий к оценке. По умолчанию: `''::text`. |
| `alert` | `boolean` | NOT NULL | Оценка 1–3 — сигнал директору. По умолчанию: `false`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
nps_responses_kind_check: CHECK ((kind = ANY (ARRAY['monthly'::text, 'trial'::text])))
nps_responses_stars_check: CHECK (((stars >= 1) AND (stars <= 5)))
CREATE INDEX idx_nps_tenant ON public.nps_responses USING btree (tenant_id, created_at)
CREATE UNIQUE INDEX uq_nps_monthly ON public.nps_responses USING btree (tenant_id, student_id, period) WHERE (kind = 'monthly'::text)
```

</details>

### ratings

Оценки проведённого занятия, курса группы и центра: один раз на объект от каждого родителя (за ребёнка) и ученика; 1–3 звезды — тревога директору.

Требования: LRN-PRN-040, BR-051· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `author_account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт автора (родитель или ученик со своим входом). |
| `author_role` | `text` | NOT NULL | parent или student. Значения: `parent`, `student`. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик, за которого или которым поставлена оценка. |
| `object_kind` | `text` | NOT NULL | lesson, course или center. Значения: `lesson`, `course`, `center`. |
| `object_id` | `bigint` | NOT NULL | Занятие, курс или центр. |
| `stars` | `smallint` | NOT NULL | Оценка от 1 до 5. |
| `comment` | `text` | NOT NULL | Необязательный комментарий (до 1000 символов). По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (author_account_id, student_id, object_kind, object_id)
ratings_author_role_check: CHECK ((author_role = ANY (ARRAY['parent'::text, 'student'::text])))
ratings_comment_check: CHECK ((length(comment) <= 1000))
ratings_object_kind_check: CHECK ((object_kind = ANY (ARRAY['lesson'::text, 'course'::text, 'center'::text])))
ratings_stars_check: CHECK (((stars >= 1) AND (stars <= 5)))
CREATE INDEX idx_ratings_center ON public.ratings USING btree (center_id, created_at DESC)
CREATE INDEX idx_ratings_object ON public.ratings USING btree (object_kind, object_id)
```

</details>

## Учёба и журнал

```mermaid
erDiagram
    attendance {
        bigint id PK
        bigint lesson_id FK
        bigint student_id FK
    }
    files {
        bigint id PK
        bigint center_id FK
        bigint student_id FK
        bigint staff_id FK
    }
    groups {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint branch_id FK
        bigint course_id FK
        bigint room_id FK
    }
    homework_submission_files {
        bigint submission_id PK,FK
        bigint file_id PK,FK
    }
    homework_submissions {
        bigint id PK
        bigint homework_id FK
        bigint student_id FK
        bigint reviewed_by_staff_id FK
    }
    homeworks {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint lesson_id FK
        bigint source_course_id FK
        bigint created_by_staff_id FK
    }
    lesson_stories {
        bigint id PK
        bigint center_id FK
        bigint lesson_id FK
        bigint group_id FK
        bigint teacher_id FK
    }
    lesson_story_reactions {
        bigint story_id PK,FK
        bigint account_id PK,FK
    }
    lessons {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint teacher_id FK
    }
    material_reminders {
        bigint center_id FK
        bigint group_id PK,FK
        bigint course_id PK,FK
        bigint material_id PK
        date day PK
        bigint staff_id FK
    }
    material_views {
        bigint center_id FK
        bigint student_id PK,FK
        bigint course_id PK,FK
        bigint material_id PK
    }
    material_visibility {
        bigint center_id FK
        bigint group_id PK,FK
        bigint course_id PK,FK
        bigint material_id PK
        bigint updated_by FK
    }
    notifications {
        bigint id PK
        bigint account_id FK
        bigint center_id FK
    }
    rooms {
        bigint id PK
        bigint center_id FK
        bigint branch_id FK
    }
    schedule_exceptions {
        bigint id PK
        bigint center_id FK
        bigint branch_id FK
        bigint group_id FK
        bigint substitute_teacher_id FK
    }
    test_attempts {
        bigint id PK
        bigint test_id FK
        bigint student_id FK
    }
    test_submissions {
        bigint id PK
        bigint test_id FK
        bigint student_id FK
    }
    tests {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint lesson_id FK
        bigint source_course_id FK
    }
    lessons ||--o{ attendance : "lesson_id"
    students ||--o{ attendance : "student_id"
    staff |o--o{ files : "staff_id"
    students |o--o{ files : "student_id"
    branches |o--o{ groups : "branch_id"
    courses |o--o{ groups : "course_id"
    rooms |o--o{ groups : "room_id"
    staff |o--o{ groups : "teacher_id"
    files ||--o{ homework_submission_files : "file_id"
    homework_submissions ||--o{ homework_submission_files : "submission_id"
    homeworks ||--o{ homework_submissions : "homework_id"
    staff |o--o{ homework_submissions : "reviewed_by_staff_id"
    students ||--o{ homework_submissions : "student_id"
    staff |o--o{ homeworks : "created_by_staff_id"
    groups ||--o{ homeworks : "group_id"
    lessons |o--o{ homeworks : "lesson_id"
    courses |o--o{ homeworks : "source_course_id"
    groups ||--o{ lesson_stories : "group_id"
    lessons ||--o| lesson_stories : "lesson_id"
    staff ||--o{ lesson_stories : "teacher_id"
    accounts ||--o{ lesson_story_reactions : "account_id"
    lesson_stories ||--o{ lesson_story_reactions : "story_id"
    groups ||--o{ lessons : "group_id"
    staff |o--o{ lessons : "teacher_id"
    courses ||--o{ material_reminders : "course_id"
    groups ||--o{ material_reminders : "group_id"
    staff |o--o{ material_reminders : "staff_id"
    courses ||--o{ material_views : "course_id"
    students ||--o{ material_views : "student_id"
    courses ||--o{ material_visibility : "course_id"
    groups ||--o{ material_visibility : "group_id"
    staff |o--o{ material_visibility : "updated_by"
    accounts ||--o{ notifications : "account_id"
    branches ||--o{ rooms : "branch_id"
    branches |o--o{ schedule_exceptions : "branch_id"
    groups |o--o{ schedule_exceptions : "group_id"
    staff |o--o{ schedule_exceptions : "substitute_teacher_id"
    students ||--o{ test_attempts : "student_id"
    tests ||--o{ test_attempts : "test_id"
    students ||--o{ test_submissions : "student_id"
    tests ||--o{ test_submissions : "test_id"
    groups |o--o{ tests : "group_id"
    lessons |o--o{ tests : "lesson_id"
    courses |o--o{ tests : "source_course_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (12) не показаны; таблицы из других доменов показаны без полей: [`students`](#students), [`staff`](#staff), [`branches`](#branches), [`courses`](#courses), [`accounts`](#accounts). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### attendance

Отметки посещаемости и оценки ученика на занятии. Одна строка на пару занятие–ученик.

Требования: LRN-TCH· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons)<br>NOT NULL | Занятие. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `status` | `text` | NOT NULL | Присутствовал, опоздал, отсутствовал или уважительная причина. Значения: `present`, `late`, `absent`, `excused`. |
| `late_min` | `integer` | NOT NULL | Опоздание, минуты. По умолчанию: `0`. |
| `grade` | `integer` |  | Оценка за занятие от 0 до шкалы центра; NULL — без оценки. |
| `grade_scale` | `smallint` |  | Шкала, по которой поставлена оценка: 5 или 100; NULL — оценки нет (BR-057). |
| `tags` | `text` | NOT NULL | Метки преподавателя (строкой, по названию). По умолчанию: `''::text`. |
| `comment` | `text` | NOT NULL | Свой текст комментария преподавателя к отметке, до 500 знаков; родитель получает уведомление (BR-063). По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (lesson_id, student_id)
attendance_comment_check: CHECK ((char_length(comment) <= 500))
attendance_grade_scale_check: CHECK ((grade_scale = ANY (ARRAY[5, 100])))
attendance_status_check: CHECK ((status = ANY (ARRAY['present'::text, 'late'::text, 'absent'::text, 'excused'::text])))
CREATE INDEX idx_attendance_student ON public.attendance USING btree (student_id)
```

</details>

### files

Метаданные файлов центра. Содержимое лежит в объектном хранилище по storage_key, загрузка и скачивание — по предподписанным ссылкам.

Требования: ADR 0019· создана в `0002_platform`· изменена в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `kind` | `text` | NOT NULL | Назначение файла *(по названию)*; homework — файл сдачи ДЗ учеником. По умолчанию: `''::text`. |
| `content_type` | `text` | NOT NULL | MIME-тип. |
| `size_bytes` | `bigint` | NOT NULL | Размер, байт. |
| `storage_key` | `text` | NOT NULL | Ключ объекта в хранилище, уникален. |
| `status` | `text` | NOT NULL | pending — ожидает загрузки, uploaded — загружен. Значения: `pending`, `uploaded`. По умолчанию: `'pending'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `student_id` | `bigint` | FK → [`students`](#students) | Ученик, загрузивший файл для сдачи ДЗ (BR-058); NULL — файл сотрудника центра. |
| `name` | `text` | NOT NULL | Имя файла для подписи (без пути и управляющих символов, до 200 знаков); пустое — имя не передано. По умолчанию: `''::text`. |
| `staff_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель, загрузивший файл материала курса (BR-065); NULL — не он. |

**Ссылаются сюда:** [`courses`](#courses) (cover_file_id), [`homework_submission_files`](#homework_submission_files) (file_id), [`rewards`](#rewards) (image_file_id), [`salary_payouts`](#salary_payouts) (proof_file_id), [`transfer_requests`](#transfer_requests) (screenshot_file_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (storage_key)
files_size_bytes_check: CHECK ((size_bytes >= 0))
files_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'uploaded'::text])))
CREATE INDEX idx_files_center ON public.files USING btree (center_id)
CREATE INDEX idx_files_staff ON public.files USING btree (staff_id) WHERE (staff_id IS NOT NULL)
CREATE INDEX idx_files_student ON public.files USING btree (student_id) WHERE (student_id IS NOT NULL)
```

</details>

### groups

Учебные группы центра: курс, филиал, преподаватель, расписание, вместимость, цена и правила начисления баллов.

Требования: CTR-GRP-010, BR-028· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название группы. |
| `course` | `text` | NOT NULL | Курс или предмет (текстом). |
| `teacher_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель (сотрудник центра). |
| `status` | `text` | NOT NULL | active или archived. Значения: `active`, `archived`. |
| `days` | `text` | NOT NULL | Дни недели через запятую, 0–6, например "0,2,4". По умолчанию: `''::text`. |
| `start_time` | `text` | NOT NULL | Время начала занятия (строкой). |
| `duration_min` | `integer` | NOT NULL | Длительность занятия, минуты. |
| `hw_points` | `integer` | NOT NULL | Баллы за домашнее задание. По умолчанию: `0`. |
| `visit_points` | `integer` | NOT NULL | Баллы за посещение. По умолчанию: `0`. |
| `exam_day` | `integer` | NOT NULL | День экзамена *(по названию)*. По умолчанию: `0`. |
| `exam_points` | `integer` | NOT NULL | Баллы за экзамен. По умолчанию: `0`. |
| `capacity` | `integer` | NOT NULL | Вместимость группы. По умолчанию: `16`. |
| `starts_at` | `date` |  | Дата старта курса. |
| `ends_at` | `date` |  | Дата окончания курса. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал, в котором занимается группа. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Цена группы в месяц, база для начислений; 0 — цена не задана; сомони с точностью до дирама. По умолчанию: `0`. |
| `course_id` | `bigint` | FK → [`courses`](#courses) | Прикреплённый курс группы (BR-042); NULL — курс не прикреплён. |
| `room_id` | `bigint` | FK → [`rooms`](#rooms) | Аудитория группы (филиал группы). |

**Ссылаются сюда:** [`catalog_leads`](#catalog_leads) (group_id), [`charges`](#charges) (group_id), [`group_point_budgets`](#group_point_budgets) (group_id), [`homeworks`](#homeworks) (group_id), [`lesson_balances`](#lesson_balances) (group_id), [`lesson_stories`](#lesson_stories) (group_id), [`lessons`](#lessons) (group_id), [`material_reminders`](#material_reminders) (group_id), [`material_visibility`](#material_visibility) (group_id), [`payments`](#payments) (group_id), [`point_grants`](#point_grants) (group_id), [`salary_schemes`](#salary_schemes) (group_id), [`schedule_exceptions`](#schedule_exceptions) (group_id), [`student_achievements`](#student_achievements) (group_id), [`students`](#students) (group_id), [`tests`](#tests) (group_id), [`transfer_requests`](#transfer_requests) (group_id)

<details><summary>Ограничения и индексы</summary>

```sql
groups_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_groups_branch_id ON public.groups USING btree (branch_id)
CREATE INDEX idx_groups_center ON public.groups USING btree (center_id)
CREATE INDEX idx_groups_course_id ON public.groups USING btree (course_id) WHERE (course_id IS NOT NULL)
CREATE INDEX idx_groups_teacher ON public.groups USING btree (teacher_id)
```

</details>

### homework_submission_files

Файлы онлайн-сдачи ДЗ: до 3 файлов центра, загруженных самим учеником; пересдача заменяет набор.

Требования: LRN-TCH-050, BR-058· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `submission_id` | `bigint` | PK<br>FK → [`homework_submissions`](#homework_submissions) | Сдача. |
| `file_id` | `bigint` | PK<br>FK → [`files`](#files) | Файл центра, загруженный учеником. |
| `position` | `smallint` | NOT NULL | Порядок файла в сдаче (1–3). |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (submission_id, "position")
homework_submission_files_position_check: CHECK ((("position" >= 1) AND ("position" <= 3)))
CREATE INDEX idx_homework_submission_files_file ON public.homework_submission_files USING btree (file_id)
```

</details>

### homework_submissions

Сдачи и проверка домашних заданий: строка появляется при первой сдаче или отметке, её отсутствие — «Не сдано». Пересдача до проверки заменяет ответ.

Требования: LRN-TCH-050, BR-047· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `homework_id` | `bigint` | FK → [`homeworks`](#homeworks)<br>NOT NULL | Задание. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `status` | `text` | NOT NULL | submitted, late (после срока), reviewed (оценено), marked (отметка преподавателя). Значения: `submitted`, `late`, `reviewed`, `marked`. |
| `text` | `text` | NOT NULL | Текст ответа ученика (онлайн-сдача). По умолчанию: `''::text`. |
| `submitted_at` | `timestamp with time zone` |  | Время последней сдачи. |
| `grade` | `smallint` |  | Оценка онлайн-сдачи от 0 до шкалы центра (BR-057). |
| `grade_scale` | `smallint` |  | Шкала, по которой поставлена оценка: 5 или 100; NULL — оценки нет (BR-057). |
| `passed` | `boolean` |  | «Сдал» или «Не сдал» для задания с отметкой преподавателя. |
| `comment` | `text` | NOT NULL | Комментарий преподавателя. По умолчанию: `''::text`. |
| `reviewed_by_staff_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель, проверивший работу. |
| `reviewed_at` | `timestamp with time zone` |  | Время проверки или отметки. |

**Ссылаются сюда:** [`homework_submission_files`](#homework_submission_files) (submission_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (homework_id, student_id)
homework_submissions_grade_check: CHECK (((grade >= 0) AND (grade <= 100)))
homework_submissions_grade_scale_check: CHECK ((grade_scale = ANY (ARRAY[5, 100])))
homework_submissions_status_check: CHECK ((status = ANY (ARRAY['submitted'::text, 'late'::text, 'reviewed'::text, 'marked'::text])))
CREATE INDEX idx_homework_submissions_student ON public.homework_submissions USING btree (student_id)
```

</details>

### homeworks

Домашние задания группы: режим онлайн-сдачи (срок обязателен, оценка) или отметки преподавателя («Сдал/Не сдал»); режим не меняется. Копия ДЗ из курса группы помечена источником.

Требования: LRN-TCH-050, BR-047· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons) | Занятие. |
| `title` | `text` | NOT NULL | Название задания (2–200 символов). |
| `body` | `text` | NOT NULL | Описание задания. По умолчанию: `''::text`. |
| `mode` | `text` | NOT NULL | online — сдача в Web-приложении до срока с оценкой; teacher_mark — сдача вживую, отметка «Сдал/Не сдал». Значения: `online`, `teacher_mark`. |
| `deadline` | `timestamp with time zone` |  | Срок сдачи; обязателен для онлайн-сдачи, после него сдача помечается «после срока». |
| `accept_late` | `boolean` | NOT NULL | Принимать сдачу после срока с пометкой; false — сдача после срока отклоняется (BR-058). По умолчанию: `true`. |
| `source_course_id` | `bigint` | FK → [`courses`](#courses) | Курс, из которого скопировано задание (BR-042); NULL — задание преподавателя. |
| `source_material_id` | `bigint` |  | Материал программы курса, из которого скопировано задание. |
| `created_by_staff_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель, создавший задание (или прикрепивший курс при копировании). |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`homework_submissions`](#homework_submissions) (homework_id)

<details><summary>Ограничения и индексы</summary>

```sql
homeworks_check: CHECK (((mode <> 'online'::text) OR (deadline IS NOT NULL)))
homeworks_mode_check: CHECK ((mode = ANY (ARRAY['online'::text, 'teacher_mark'::text])))
homeworks_title_check: CHECK (((length(btrim(title)) >= 2) AND (length(btrim(title)) <= 200)))
CREATE INDEX idx_homeworks_group_created ON public.homeworks USING btree (group_id, created_at DESC)
CREATE UNIQUE INDEX uq_homeworks_course_material ON public.homeworks USING btree (group_id, source_course_id, source_material_id) WHERE (source_material_id IS NOT NULL)
```

</details>

### lesson_stories

История урока: текст преподавателя о занятии, одна на занятие; пишется только в окне отметок, видна ученикам группы и их родителям.

Требования: LRN-TCH-060, BR-046, BR-050· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons)<br>NOT NULL | Занятие (одна история на занятие). |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа занятия: кому видна история. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Кто опубликовал или последним правил. |
| `text` | `text` | NOT NULL | Текст, 1–2000 знаков; фото и вложений нет (BR-050). |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Последняя правка в окне отметок. По умолчанию: `now()`. |

**Ссылаются сюда:** [`lesson_story_reactions`](#lesson_story_reactions) (story_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (lesson_id)
lesson_stories_text_check: CHECK (((char_length(text) >= 1) AND (char_length(text) <= 2000)))
CREATE INDEX idx_lesson_stories_group ON public.lesson_stories USING btree (group_id, created_at DESC, id DESC)
```

</details>

### lesson_story_reactions

Реакции на историю урока: одна на аккаунт, набор фиксирован.

Требования: LRN-TCH-060, Q-048· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `story_id` | `bigint` | PK<br>FK → [`lesson_stories`](#lesson_stories) | История. |
| `account_id` | `bigint` | PK<br>FK → [`accounts`](#accounts) | Ученик со своим входом или родитель. |
| `reaction` | `text` | NOT NULL | like, love, clap, smile или wow. Значения: `like`, `love`, `clap`, `smile`, `wow`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
lesson_story_reactions_reaction_check: CHECK ((reaction = ANY (ARRAY['like'::text, 'love'::text, 'clap'::text, 'smile'::text, 'wow'::text])))
```

</details>

### lessons

Конкретные занятия группы: автоматически из расписания или внеплановые. Одно занятие на группу в день.

Требования: LRN-TCH· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель (сотрудник центра). |
| `date` | `date` | NOT NULL | Дата занятия. |
| `start_time` | `text` | NOT NULL | Время начала. По умолчанию: `''::text`. |
| `duration_min` | `integer` | NOT NULL | Длительность, минуты. По умолчанию: `0`. |
| `status` | `text` | NOT NULL | planned — запланировано, conducted — проведено. Значения: `planned`, `conducted`. |
| `ad_hoc` | `boolean` | NOT NULL | Внеплановое занятие, создано вручную. По умолчанию: `false`. |
| `conducted_at` | `timestamp with time zone` |  | Когда отмечено проведённым. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `started_at` | `timestamp with time zone` |  | Когда преподаватель нажал «Начать урок»; фактическая длительность = conducted_at − started_at. |
| `topic` | `text` | NOT NULL | Тема занятия: свободный текст до 200 символов или название урока программы курса; пустая — не указана; ученику и родителю видна после «Начать урок» (LRN-TCH-010, BR-059). По умолчанию: `''::text`. |
| `course_item_id` | `bigint` |  | Урок программы курса группы (id в courses.content), из которого взята тема; NULL — свободный текст (BR-059). |

**Ссылаются сюда:** [`attendance`](#attendance) (lesson_id), [`homeworks`](#homeworks) (lesson_id), [`lesson_stories`](#lesson_stories) (lesson_id), [`point_grants`](#point_grants) (lesson_id), [`salary_accruals`](#salary_accruals) (lesson_id), [`tests`](#tests) (lesson_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (group_id, date)
lessons_status_check: CHECK ((status = ANY (ARRAY['planned'::text, 'conducted'::text])))
lessons_topic_check: CHECK ((char_length(topic) <= 200))
CREATE INDEX idx_lessons_center ON public.lessons USING btree (center_id)
```

</details>

### material_reminders

Напоминания «открой материал»: по материалу группы не чаще раза в сутки.

Требования: LRN-TCH-030, BR-065· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | PK<br>FK → [`groups`](#groups) | Группа. |
| `course_id` | `bigint` | PK<br>FK → [`courses`](#courses) | Курс магазина. |
| `material_id` | `bigint` | PK | Id материала в программе курса. |
| `day` | `date` | PK | День отправки (Asia/Dushanbe). |
| `sent` | `integer` | NOT NULL | Сколько ученикам отправлено. |
| `staff_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель, отправивший напоминание. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

### material_views

Первое открытие материала курса учеником; запись не меняется.

Требования: LRN-TCH-030, BR-065· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `student_id` | `bigint` | PK<br>FK → [`students`](#students) | Ученик. |
| `course_id` | `bigint` | PK<br>FK → [`courses`](#courses) | Курс магазина. |
| `material_id` | `bigint` | PK | Id материала в программе курса. |
| `opened_at` | `timestamp with time zone` | NOT NULL | Когда ученик впервые открыл материал. По умолчанию: `now()`. |

### material_visibility

Видимость материала курса в группе: «Черновик» или «Опубликован», дата открытия; нет строки — опубликован без даты.

Требования: LRN-TCH-030, BR-065· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | PK<br>FK → [`groups`](#groups) | Группа. |
| `course_id` | `bigint` | PK<br>FK → [`courses`](#courses) | Курс, к программе которого относится материал. |
| `material_id` | `bigint` | PK | Id материала в программе курса (уникален внутри курса). |
| `status` | `text` | NOT NULL | published — ученики группы видят; draft — скрыт. Значения: `published`, `draft`. |
| `open_at` | `date` |  | Дата открытия для учеников (Asia/Dushanbe); NULL — сразу. |
| `updated_by` | `bigint` | FK → [`staff`](#staff) | Преподаватель, изменивший видимость. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
material_visibility_status_check: CHECK ((status = ANY (ARRAY['published'::text, 'draft'::text])))
```

</details>

### notifications

Уведомления на языке получателя с каналом доставки и статусом. Идемпотентность по event_key; при сбое канала уведомление остаётся failed и повторяется.

Требования: INT-NTF-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт человека. |
| `center_id` | `bigint` | FK → [`centers`](#centers) | Центр-источник; NULL — уведомление платформы. |
| `event_key` | `text` | NOT NULL | Ключ события для идемпотентности, уникален. |
| `channel` | `text` | NOT NULL | Канал доставки. |
| `template_key` | `text` | NOT NULL | Шаблон сообщения. |
| `lang` | `text` | NOT NULL | Язык сообщения. |
| `body` | `text` | NOT NULL | Готовый текст сообщения. |
| `status` | `text` | NOT NULL | pending, sent или failed. Значения: `pending`, `sent`, `failed`. По умолчанию: `'pending'::text`. |
| `attempts` | `integer` | NOT NULL | Попыток доставки. По умолчанию: `0`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `sent_at` | `timestamp with time zone` |  | Когда доставлено. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (event_key)
notifications_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'sent'::text, 'failed'::text])))
CREATE INDEX idx_notifications_account ON public.notifications USING btree (account_id, created_at)
CREATE INDEX idx_notifications_failed ON public.notifications USING btree (status) WHERE (status = 'failed'::text)
```

</details>

### rooms

Аудитория филиала: вместимость, архив; занятость проверяется по группам.

Требования: CTR-SCH-010, BR-024· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `branch_id` | `bigint` | FK → [`branches`](#branches)<br>NOT NULL | Филиал аудитории. |
| `name` | `text` | NOT NULL | Название, уникально в филиале без учёта регистра. |
| `capacity` | `integer` | NOT NULL | Вместимость (1..500). |
| `status` | `text` | NOT NULL | active или archived. Значения: `active`, `archived`. По умолчанию: `'active'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`groups`](#groups) (room_id)

<details><summary>Ограничения и индексы</summary>

```sql
rooms_capacity_check: CHECK (((capacity >= 1) AND (capacity <= 500)))
rooms_name_check: CHECK (((char_length(name) >= 1) AND (char_length(name) <= 60)))
rooms_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_rooms_center ON public.rooms USING btree (center_id, branch_id)
CREATE UNIQUE INDEX uq_rooms_branch_name ON public.rooms USING btree (branch_id, lower(name))
```

</details>

### schedule_exceptions

Исключение расписания: каникулы или праздник (центр или филиал), перенос занятия группы, замена преподавателя на период.

Требования: CTR-SCH-010, CTR-SCH-020· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `kind` | `text` | NOT NULL | holiday, move или substitute. Значения: `holiday`, `move`, `substitute`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал каникул (null — весь центр). |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Группа переноса или замены. |
| `date` | `date` | NOT NULL | Начало периода или исходный день переноса. |
| `date_to` | `date` | NOT NULL | Конец периода (у переноса равен date). |
| `new_date` | `date` |  | Новый день переноса. |
| `new_start_time` | `text` |  | Новое время начала (ЧЧ:ММ). |
| `substitute_teacher_id` | `bigint` | FK → [`staff`](#staff) | Преподаватель замены. |
| `reason` | `text` | NOT NULL | Причина (до 200 символов). По умолчанию: `''::text`. |
| `created_by` | `text` | NOT NULL | Кто создал. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
schedule_exceptions_check: CHECK ((date_to >= date))
schedule_exceptions_check1: CHECK (((kind = 'holiday'::text) OR (group_id IS NOT NULL)))
schedule_exceptions_check2: CHECK (((kind <> 'move'::text) OR ((new_date IS NOT NULL) AND (new_start_time IS NOT NULL) AND (date_to = date))))
schedule_exceptions_check3: CHECK (((kind <> 'substitute'::text) OR (substitute_teacher_id IS NOT NULL)))
schedule_exceptions_kind_check: CHECK ((kind = ANY (ARRAY['holiday'::text, 'move'::text, 'substitute'::text])))
schedule_exceptions_reason_check: CHECK ((char_length(reason) <= 200))
CREATE INDEX idx_schedule_exceptions_center ON public.schedule_exceptions USING btree (center_id, date_to, date)
CREATE INDEX idx_schedule_exceptions_group ON public.schedule_exceptions USING btree (group_id) WHERE (group_id IS NOT NULL)
CREATE UNIQUE INDEX uq_schedule_exceptions_move ON public.schedule_exceptions USING btree (group_id, date) WHERE (kind = 'move'::text)
```

</details>

### test_attempts

Попытки ученика по тесту (BR-048): вопросы попытки, ответы и результат. Попытка расходуется при начале; незавершённая у пары тест–ученик одна.

Требования: LRN-TCH-030· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `test_id` | `bigint` | FK → [`tests`](#tests)<br>NOT NULL | Тест. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `question_idx` | `jsonb` | NOT NULL | Индексы вопросов теста в порядке показа в попытке. |
| `answers` | `jsonb` |  | Ответы по вопросам попытки; NULL — попытка не сдана. |
| `score_pct` | `integer` |  | Результат попытки, %. |
| `started_at` | `timestamp with time zone` | NOT NULL | Начало попытки. По умолчанию: `now()`. |
| `submitted_at` | `timestamp with time zone` |  | Сдача попытки; NULL — не завершена. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_test_attempts_student ON public.test_attempts USING btree (test_id, student_id)
CREATE UNIQUE INDEX uq_test_attempts_open ON public.test_attempts USING btree (test_id, student_id) WHERE (submitted_at IS NULL)
```

</details>

### test_submissions

Лучший результат ученика по тесту (BR-048): одна строка на пару тест–ученик, обновляется только более высоким результатом.

Требования: LRN-TCH-030· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `test_id` | `bigint` | FK → [`tests`](#tests)<br>NOT NULL | Тест. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `answers` | `jsonb` | NOT NULL | Ответы ученика (JSONB). По умолчанию: `'[]'::jsonb`. |
| `score_pct` | `integer` | NOT NULL | Результат, %. По умолчанию: `0`. |
| `graded_at` | `timestamp with time zone` | NOT NULL | Когда проверено. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (test_id, student_id)
```

</details>

### tests

Тесты с автопроверкой для группы или занятия; вопросы с вариантами и правильным ответом в JSONB.

Требования: LRN-TCH-030· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Группа. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons) | Занятие. |
| `title` | `text` | NOT NULL | Название теста. |
| `questions` | `jsonb` | NOT NULL | Вопросы: [{text, options[], correct}]. По умолчанию: `'[]'::jsonb`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `is_exam` | `boolean` | NOT NULL | Пометка «Экзамен»: учитывается в достижениях отдельно (BR-052). По умолчанию: `false`. |
| `deadline` | `timestamp with time zone` |  | Срок сдачи теста; после него сдача отклоняется. NULL — без срока. |
| `opens_at` | `date` |  | Дата открытия по Душанбе (BR-048); до неё тест ученикам не виден; NULL — сразу. |
| `max_attempts` | `integer` | NOT NULL | Число попыток: 1, 2, 3, 5 или 0 — без ограничений (BR-048). По умолчанию: `1`. |
| `pass_pct` | `integer` |  | Проходной балл, %, для отметки «Сдал / Не сдал»; NULL — без него. |
| `draw_count` | `integer` |  | Случайных вопросов на попытку (BR-066); NULL — все вопросы. |
| `source_course_id` | `bigint` | FK → [`courses`](#courses) | Курс, из теста которого выдан тест (BR-066). |
| `source_material_id` | `bigint` |  | Материал-тест в программе курса, из которого выдан тест. |

**Ссылаются сюда:** [`test_attempts`](#test_attempts) (test_id), [`test_submissions`](#test_submissions) (test_id)

<details><summary>Ограничения и индексы</summary>

```sql
tests_draw_count_check: CHECK ((draw_count >= 1))
tests_max_attempts_check: CHECK ((max_attempts = ANY (ARRAY[0, 1, 2, 3, 5])))
tests_pass_pct_check: CHECK (((pass_pct >= 1) AND (pass_pct <= 100)))
CREATE INDEX idx_tests_center ON public.tests USING btree (center_id)
CREATE INDEX idx_tests_group ON public.tests USING btree (group_id) WHERE (group_id IS NOT NULL)
```

</details>

## Деньги: счета и платежи

```mermaid
erDiagram
    acquiring_connections {
        bigint id PK
        bigint center_id FK
    }
    acquiring_intents {
        bigint id PK
        bigint center_id FK
        bigint connection_id FK
        bigint charge_id FK
        bigint student_id FK
        bigint payer_account_id FK
        bigint payment_id FK
    }
    acquiring_unmatched {
        bigint id PK
        bigint center_id FK
    }
    charges {
        bigint id PK
        bigint center_id FK
        bigint student_id FK
        bigint group_id FK
    }
    discount_assignments {
        bigint id PK
        bigint center_id FK
        bigint rule_id FK
        bigint student_id FK
    }
    discount_rules {
        bigint id PK
        bigint center_id FK
    }
    idempotency_keys {
        text endpoint PK
        text key PK
    }
    invoice_events {
        bigint id PK
        text invoice_id FK
    }
    invoices {
        text id PK
        bigint center_id FK
        text plan_from_id FK
        text plan_to_id FK
    }
    ledger {
        bigint id PK
        bigint center_id FK
        text invoice_id FK
    }
    lesson_balances {
        bigint student_id PK,FK
        bigint group_id PK,FK
    }
    payments {
        bigint id PK
        bigint center_id FK
        bigint student_id FK
        bigint group_id FK
        bigint shift_id FK
        bigint charge_id FK
    }
    topup_requests {
        bigint id PK
        bigint center_id FK
    }
    transfer_requests {
        bigint id PK
        bigint center_id FK
        bigint student_id FK
        bigint group_id FK
        bigint screenshot_file_id FK
        bigint payment_id FK
        bigint parent_account_id FK
    }
    charges ||--o{ acquiring_intents : "charge_id"
    acquiring_connections ||--o{ acquiring_intents : "connection_id"
    accounts ||--o{ acquiring_intents : "payer_account_id"
    payments |o--o{ acquiring_intents : "payment_id"
    students ||--o{ acquiring_intents : "student_id"
    groups ||--o{ charges : "group_id"
    students ||--o{ charges : "student_id"
    discount_rules ||--o{ discount_assignments : "rule_id"
    students ||--o{ discount_assignments : "student_id"
    invoices ||--o{ invoice_events : "invoice_id"
    plans |o--o{ invoices : "plan_from_id"
    plans |o--o{ invoices : "plan_to_id"
    invoices |o--o{ ledger : "invoice_id"
    groups ||--o{ lesson_balances : "group_id"
    students ||--o{ lesson_balances : "student_id"
    charges |o--o{ payments : "charge_id"
    groups |o--o{ payments : "group_id"
    cash_shifts |o--o{ payments : "shift_id"
    students ||--o{ payments : "student_id"
    groups ||--o{ transfer_requests : "group_id"
    accounts ||--o{ transfer_requests : "parent_account_id"
    payments |o--o{ transfer_requests : "payment_id"
    files |o--o{ transfer_requests : "screenshot_file_id"
    students ||--o{ transfer_requests : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (11) не показаны; таблицы из других доменов показаны без полей: [`accounts`](#accounts), [`students`](#students), [`groups`](#groups), [`plans`](#plans), [`cash_shifts`](#cash_shifts), [`files`](#files). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### acquiring_connections

Подключения центра к эквайрингу: публичный токен в адресе вебхука и секрет подписи, зашифрованный AES-GCM.

Требования: INT-ACQ-010, NFR-SEC-040· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `conn_token` | `text` | NOT NULL | Публичный токен подключения в адресе вебхука. |
| `secret_enc` | `bytea` | NOT NULL | Секрет подписи вебхука, зашифрованный AES-GCM. |
| `provider` | `text` | NOT NULL | Провайдер эквайринга. По умолчанию: `'stub'::text`. |
| `active` | `boolean` | NOT NULL | Подключение действует. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `payment_url` | `text` | NOT NULL | Страница оплаты провайдера (https); пусто — без страницы. По умолчанию: `''::text`. |
| `webhook_format` | `jsonb` | NOT NULL | Пути полей JSON вебхука провайдера (eventId, orderRef, amount, status, paidValue, …). По умолчанию: `'{}'::jsonb`. |

**Ссылаются сюда:** [`acquiring_intents`](#acquiring_intents) (connection_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (conn_token)
CREATE INDEX idx_acquiring_connections_center ON public.acquiring_connections USING btree (center_id)
```

</details>

### acquiring_intents

Намерения онлайн-оплаты начисления родителем: номер заказа у провайдера, сумма (остаток долга), статус; оплата по вебхуку создаёт платёж эквайринга с распределением на начисление.

Требования: CTR-FIN-060, INT-ACQ-010· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `connection_id` | `bigint` | FK → [`acquiring_connections`](#acquiring_connections)<br>NOT NULL | Подключение эквайринга центра. |
| `charge_id` | `bigint` | FK → [`charges`](#charges)<br>NOT NULL | Начисление месяца, которое оплачивается. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ребёнок. |
| `payer_account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт родителя-плательщика. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма к оплате — остаток долга на момент создания. |
| `order_ref` | `text` | NOT NULL | Номер заказа у провайдера (уникален). |
| `status` | `text` | NOT NULL | created, paid, failed или expired. Значения: `created`, `paid`, `failed`, `expired`. |
| `payment_id` | `bigint` | FK → [`payments`](#payments) | Платёж эквайринга после оплаты. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `paid_at` | `timestamp with time zone` |  | Время оплаты. |
| `expires_at` | `timestamp with time zone` |  | Срок жизни неоплаченного намерения (60 минут); после — «Истекло», поздняя оплата всё равно засчитывается. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (order_ref)
acquiring_intents_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
acquiring_intents_check: CHECK (((status <> 'paid'::text) OR (payment_id IS NOT NULL)))
acquiring_intents_status_check: CHECK ((status = ANY (ARRAY['created'::text, 'paid'::text, 'failed'::text, 'expired'::text])))
CREATE INDEX idx_acquiring_intents_charge ON public.acquiring_intents USING btree (charge_id) WHERE (charge_id IS NOT NULL)
CREATE INDEX idx_acquiring_intents_student ON public.acquiring_intents USING btree (student_id, created_at DESC)
```

</details>

### acquiring_unmatched

Платежи из вебхука эквайринга, для которых не нашёлся ученик; очередь ручного разбора.

Требования: INT-ACQ-010· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `conn_token` | `text` | NOT NULL | Токен подключения, с которого пришло событие. |
| `event_id` | `text` | NOT NULL | id события провайдера. |
| `student_ref` | `text` | NOT NULL | Ссылка на ученика из платежа, по которой не нашлось совпадения. По умолчанию: `''::text`. |
| `payload` | `text` | NOT NULL | Исходное тело события. По умолчанию: `''::text`. |
| `resolved` | `boolean` | NOT NULL | Разобрано вручную. По умолчанию: `false`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма платежа; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_acquiring_unmatched_center ON public.acquiring_unmatched USING btree (center_id, resolved)
```

</details>

### charges

Начисления ученику за месяц по связке ученик + группа. Долг = total − paid; просрочка — с 1-го числа следующего месяца.

Требования: CTR-FIN-050, BR-028/029/032· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа. |
| `period` | `date` | NOT NULL | Месяц начисления (первое число). |
| `source` | `text` | NOT NULL | monthly — ежемесячная задача, manual — вручную. Значения: `monthly`, `manual`. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `base_somoni` | `numeric(14,2)` | NOT NULL | Цена группы на момент создания; сомони с точностью до дирама. |
| `total_somoni` | `numeric(14,2)` | NOT NULL | Сумма после ручных корректировок и скидок; сомони с точностью до дирама. |
| `paid_somoni` | `numeric(14,2)` | NOT NULL | Сколько погашено платежами; сомони с точностью до дирама. По умолчанию: `0`. |
| `discount_somoni` | `numeric(14,2)` | NOT NULL | Скидка (снимок); к оплате = база − скидки; сомони с точностью до дирама. По умолчанию: `0`. |

**Ссылаются сюда:** [`acquiring_intents`](#acquiring_intents) (charge_id), [`payments`](#payments) (charge_id)

<details><summary>Ограничения и индексы</summary>

```sql
charges_source_check: CHECK ((source = ANY (ARRAY['monthly'::text, 'manual'::text])))
CREATE INDEX idx_charges_center_period ON public.charges USING btree (center_id, period)
CREATE UNIQUE INDEX uq_charge_period ON public.charges USING btree (center_id, student_id, group_id, period)
```

</details>

### discount_assignments

Назначение правила скидки ученику администратором, причина обязательна. Одно активное назначение правила на ученика.

Требования: CTR-FIN-100, BR-037· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `rule_id` | `bigint` | FK → [`discount_rules`](#discount_rules)<br>NOT NULL | Правило скидки. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `reason` | `text` | NOT NULL | Причина назначения, обязательна. |
| `status` | `text` | NOT NULL | active или revoked. Значения: `active`, `revoked`. По умолчанию: `'active'::text`. |
| `created_by` | `bigint` |  | Кто создал запись. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `revoked_at` | `timestamp with time zone` |  | Когда снята. |

<details><summary>Ограничения и индексы</summary>

```sql
discount_assignments_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'revoked'::text])))
CREATE INDEX idx_discount_assign_student ON public.discount_assignments USING btree (center_id, student_id, status)
CREATE UNIQUE INDEX uq_discount_active ON public.discount_assignments USING btree (center_id, student_id, rule_id) WHERE (status = 'active'::text)
```

</details>

### discount_rules

Правила ручных скидок, которые задаёт владелец центра: процент или фиксированная сумма, срок действия.

Требования: CTR-FIN-100, BR-037· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название правила. |
| `kind` | `text` | NOT NULL | percent — процент, fixed — фиксированная сумма. Значения: `percent`, `fixed`. |
| `percent` | `integer` | NOT NULL | Процент скидки (1–100) для kind = percent. По умолчанию: `0`. |
| `valid_until` | `timestamp with time zone` |  | Срок действия; NULL — бессрочно. |
| `status` | `text` | NOT NULL | active или archived. Значения: `active`, `archived`. По умолчанию: `'active'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма скидки для kind = fixed; сомони с точностью до дирама. По умолчанию: `0`. |

**Ссылаются сюда:** [`discount_assignments`](#discount_assignments) (rule_id)

<details><summary>Ограничения и индексы</summary>

```sql
discount_rules_kind_check: CHECK ((kind = ANY (ARRAY['percent'::text, 'fixed'::text])))
discount_rules_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_discount_rules_center ON public.discount_rules USING btree (center_id, status)
```

</details>

### idempotency_keys

Ключи идемпотентности денежных операций: повтор запроса с тем же ключом возвращает сохранённый ответ. Сюда же идёт дедупликация событий эквайринга.

Требования: money.md· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `endpoint` | `text` | PK | Эндпоинт операции. |
| `key` | `text` | PK | Ключ из заголовка Idempotency-Key или id события. |
| `status_code` | `integer` | NOT NULL | HTTP-код сохранённого ответа. |
| `response` | `jsonb` | NOT NULL | Сохранённый ответ. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

### invoice_events

История событий счёта: выставлен → напоминание → оплата → применено (или отмена, отсрочка).

Требования: PLT-BIL· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `invoice_id` | `text` | FK → [`invoices`](#invoices)<br>NOT NULL | Счёт платформы. |
| `at` | `timestamp with time zone` | NOT NULL | Время события. По умолчанию: `now()`. |
| `type` | `text` | NOT NULL | Вид события. Значения: `issued`, `reminded`, `paid`, `applied`, `cancelled`, `deferred`. |
| `actor_name` | `text` | NOT NULL | Кто выполнил действие (имя для истории). По умолчанию: `''::text`. |
| `actor_role` | `text` | NOT NULL | Роль того, кто выполнил действие. По умолчанию: `''::text`. |
| `text` | `text` | NOT NULL | Текст события для истории. По умолчанию: `''::text`. |

<details><summary>Ограничения и индексы</summary>

```sql
invoice_events_type_check: CHECK ((type = ANY (ARRAY['issued'::text, 'reminded'::text, 'paid'::text, 'applied'::text, 'cancelled'::text, 'deferred'::text])))
CREATE INDEX idx_invoice_events_invoice ON public.invoice_events USING btree (invoice_id, at)
```

</details>

### invoices

Счета платформы центру: продление, смена тарифа, покупка курса, пробный период. Номера вида INV-N.

Требования: PLT-BIL· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `text` | PK | Номер счёта INV-N (последовательность invoice_number_seq). |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `kind` | `text` | NOT NULL | За что счёт: продление, смена тарифа, курс, пробный период. Значения: `renewal`, `plan_change`, `course`, `trial`. |
| `purpose` | `text` | NOT NULL | Назначение платежа текстом. |
| `status` | `text` | NOT NULL | pending, paid, cancelled или trial. Значения: `pending`, `paid`, `cancelled`, `trial`. |
| `issued_at` | `timestamp with time zone` | NOT NULL | Когда выставлен. По умолчанию: `now()`. |
| `due_at` | `timestamp with time zone` |  | Срок оплаты. |
| `paid_at` | `timestamp with time zone` |  | Когда оплачен. |
| `paid_via` | `text` |  | Как оплачен: manual, balance или online. |
| `method` | `text` |  | Способ оплаты *(по названию)*. |
| `channel` | `text` |  | Канал: bank, cash, card, balance, online или promo. |
| `reference` | `text` | NOT NULL | Номер документа или транзакции для сверки. По умолчанию: `''::text`. |
| `reason` | `text` | NOT NULL | Причина отмены или ручного действия. По умолчанию: `''::text`. |
| `reminded_at` | `timestamp with time zone` |  | Когда отправлено напоминание. |
| `plan_from_id` | `text` | FK → [`plans`](#plans) | Смена тарифа: прежний тариф. |
| `plan_from_name` | `text` |  | Название прежнего тарифа. |
| `plan_to_id` | `text` | FK → [`plans`](#plans) | Смена тарифа: новый тариф. |
| `plan_to_name` | `text` |  | Название нового тарифа. |
| `plan_from_expires_at` | `timestamp with time zone` |  | Когда истекал прежний тариф. |
| `deferred` | `boolean` | NOT NULL | Смена отложена до конца оплаченного периода. По умолчанию: `false`. |
| `course_id` | `bigint` |  | Курс для счёта вида course (без FK). |
| `payment` | `jsonb` |  | Платёжные данные: только маска карты и id транзакции, без номеров и токенов. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `accept_suspension` | `boolean` | NOT NULL | При смене тарифа подтверждена приостановка сотрудников и филиалов сверх лимита. По умолчанию: `false`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма счёта; сомони с точностью до дирама. |

**Ссылаются сюда:** [`invoice_events`](#invoice_events) (invoice_id), [`ledger`](#ledger) (invoice_id)

<details><summary>Ограничения и индексы</summary>

```sql
invoices_amount_somoni_check: CHECK ((amount_somoni >= (0)::numeric))
invoices_kind_check: CHECK ((kind = ANY (ARRAY['renewal'::text, 'plan_change'::text, 'course'::text, 'trial'::text])))
invoices_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'paid'::text, 'cancelled'::text, 'trial'::text])))
CREATE INDEX idx_invoices_center_id ON public.invoices USING btree (center_id)
CREATE INDEX idx_invoices_kind ON public.invoices USING btree (kind)
CREATE INDEX idx_invoices_status ON public.invoices USING btree (status)
```

</details>

### ledger

Журнал проводок по балансу центра на платформе. Источник истины для centers.balance_somoni, только добавление; ошибка исправляется сторно.

Требования: BR-010, PLT-BAL-030· создана в `0003_audit_billing`· триггеры `trg_ledger_no_update`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `at` | `timestamp with time zone` | NOT NULL | Время проводки. По умолчанию: `now()`. |
| `type` | `text` | NOT NULL | topup — пополнение, charge — списание, storno — сторно. Значения: `topup`, `charge`, `storno`. |
| `method` | `text` | NOT NULL | Способ оплаты. По умолчанию: `''::text`. |
| `reference` | `text` | NOT NULL | Номер документа или транзакции для сверки. По умолчанию: `''::text`. |
| `invoice_id` | `text` | FK → [`invoices`](#invoices) | Связанный счёт. |
| `actor_name` | `text` | NOT NULL | Кто выполнил действие (имя для истории). По умолчанию: `''::text`. |
| `comment` | `text` | NOT NULL | Комментарий к проводке. По умолчанию: `''::text`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма со знаком: пополнение +, списание −; сомони с точностью до дирама. |
| `balance_after_somoni` | `numeric(14,2)` | NOT NULL | Баланс центра после проводки; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
ledger_type_check: CHECK ((type = ANY (ARRAY['topup'::text, 'charge'::text, 'storno'::text])))
CREATE INDEX idx_ledger_center_at ON public.ledger USING btree (center_id, at DESC, id DESC)
```

</details>

### lesson_balances

Оплаченные, но ещё не проведённые уроки ученика в группе.

Требования: CTR-FIN· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `student_id` | `bigint` | PK<br>FK → [`students`](#students) | Ученик. |
| `group_id` | `bigint` | PK<br>FK → [`groups`](#groups) | Группа. |
| `paid` | `integer` | NOT NULL | Число оплаченных непроведённых уроков. По умолчанию: `0`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
lesson_balances_paid_check: CHECK ((paid >= 0))
```

</details>

### payments

Платежи учеников в кассу центра: сумма, скидка баллами, способ оплаты, смена, возврат, сверка, привязка к начислению. Деньги центра отделены от баланса на платформе.

Требования: CTR-FIN, BR-022, BR-029, BR-033, BR-040· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Группа. |
| `purpose` | `text` | NOT NULL | Назначение платежа. По умолчанию: `''::text`. |
| `discount_coin` | `integer` | NOT NULL | Сколько баллов списано в счёт скидки. По умолчанию: `0`. |
| `method` | `text` | NOT NULL | Наличные, POS, карта, перевод (p2p), эквайринг или баллы. Значения: `cash`, `pos`, `card`, `p2p`, `acq`, `points`. |
| `lessons` | `integer` | NOT NULL | Сколько уроков оплачено. По умолчанию: `0`. |
| `shift_id` | `bigint` | FK → [`cash_shifts`](#cash_shifts) | Кассовая смена. |
| `status` | `text` | NOT NULL | paid или refunded. Значения: `paid`, `refunded`. |
| `refund_reason` | `text` | NOT NULL | Причина возврата. По умолчанию: `''::text`. |
| `receipt_no` | `text` | NOT NULL | Номер чека (последовательность receipt_no_seq). |
| `cashier_name` | `text` | NOT NULL | Кассир. По умолчанию: `''::text`. |
| `refunded_at` | `timestamp with time zone` |  | Когда сделан возврат. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `recorded_by` | `bigint` |  | Кто внёс платёж (uid без FK), для проверки самосверки. |
| `reconciled_at` | `timestamp with time zone` |  | Когда платёж сверен. |
| `reconciled_by` | `bigint` |  | Кто сверил (uid без FK). |
| `self_reconciled` | `boolean` | NOT NULL | Сверил тот же, кто внёс. По умолчанию: `false`. |
| `tx_no` | `text` | NOT NULL | Номер транзакции перевода; уникален в центре, если заполнен (BR-033). По умолчанию: `''::text`. |
| `card_last4` | `text` | NOT NULL | Последние 4 цифры карты или кошелька. По умолчанию: `''::text`. |
| `paid_at` | `timestamp with time zone` |  | Дата перевода. |
| `charge_id` | `bigint` | FK → [`charges`](#charges) | Начисление, которое гасит платёж. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма до скидки; сомони с точностью до дирама. |
| `discount_somoni` | `numeric(14,2)` | NOT NULL | Скидка баллами; сомони с точностью до дирама. По умолчанию: `0`. |
| `final_somoni` | `numeric(14,2)` | NOT NULL | Итог к оплате; сомони с точностью до дирама. |
| `overpay_somoni` | `numeric(14,2)` | NOT NULL | Часть платежа, ушедшая в переплату (нужна для сторно); сомони с точностью до дирама. По умолчанию: `0`. |

**Ссылаются сюда:** [`acquiring_intents`](#acquiring_intents) (payment_id), [`transfer_requests`](#transfer_requests) (payment_id)

<details><summary>Ограничения и индексы</summary>

```sql
payments_amount_somoni_check: CHECK ((amount_somoni >= (0)::numeric))
payments_final_somoni_check: CHECK ((final_somoni >= (0)::numeric))
payments_lessons_check: CHECK ((lessons >= 0))
payments_method_check: CHECK ((method = ANY (ARRAY['cash'::text, 'pos'::text, 'card'::text, 'p2p'::text, 'acq'::text, 'points'::text])))
payments_status_check: CHECK ((status = ANY (ARRAY['paid'::text, 'refunded'::text])))
CREATE INDEX idx_payments_center ON public.payments USING btree (center_id)
CREATE INDEX idx_payments_charge ON public.payments USING btree (charge_id) WHERE (charge_id IS NOT NULL)
CREATE INDEX idx_payments_shift ON public.payments USING btree (shift_id)
CREATE INDEX idx_payments_student ON public.payments USING btree (student_id)
CREATE UNIQUE INDEX uq_payment_tx ON public.payments USING btree (center_id, tx_no) WHERE (tx_no <> ''::text)
```

</details>

### topup_requests

Запросы центра на пополнение баланса на платформе. Пополнение проводит платформа, после чего запрос закрывается.

Требования: CTR-STL-010· создана в `0003_audit_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | pending или resolved. Значения: `pending`, `resolved`. По умолчанию: `'pending'::text`. |
| `created_by` | `text` | NOT NULL | Кто создал запись. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `resolved_by` | `text` |  | Кто на платформе закрыл запрос. |
| `resolved_at` | `timestamp with time zone` |  | Когда закрыт. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Запрошенная сумма пополнения; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
topup_requests_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
topup_requests_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'resolved'::text])))
CREATE INDEX idx_topup_requests_center ON public.topup_requests USING btree (center_id, status)
```

</details>

### transfer_requests

Заявки родителей о переводе: не платёж; подтверждение создаёт p2p-платёж «Принят» (payment_id), отклонение — с причиной. Номер транзакции уникален среди действующих заявок центра.

Требования: CTR-FIN-065, BR-053, BR-033· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ребёнок. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа начисления. |
| `period` | `date` | NOT NULL | Месяц начисления (первое число). |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма перевода, сомони. |
| `tx_no` | `text` | NOT NULL | Номер транзакции перевода (уникален в центре, BR-033). |
| `card_last4` | `character(4)` | NOT NULL | Последние 4 цифры карты или кошелька (только маска). |
| `transferred_on` | `date` | NOT NULL | Дата перевода. |
| `screenshot_file_id` | `bigint` | FK → [`files`](#files) | Скриншот перевода (файл центра), необязательно. |
| `status` | `text` | NOT NULL | pending, confirmed, rejected или withdrawn. Значения: `pending`, `confirmed`, `rejected`, `withdrawn`. |
| `reason` | `text` | NOT NULL | Причина отклонения (видит родитель). По умолчанию: `''::text`. |
| `decided_by` | `bigint` |  | Кто подтвердил или отклонил (users.id). |
| `decided_at` | `timestamp with time zone` |  | Время решения. |
| `payment_id` | `bigint` | FK → [`payments`](#payments) | Платёж, созданный при подтверждении. |
| `parent_account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт родителя, подавшего заявку. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
transfer_requests_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
transfer_requests_card_last4_check: CHECK ((card_last4 ~ '^[0-9]{4}$'::text))
transfer_requests_check: CHECK (((status <> 'rejected'::text) OR (length(btrim(reason)) >= 5)))
transfer_requests_check1: CHECK (((status <> 'confirmed'::text) OR (payment_id IS NOT NULL)))
transfer_requests_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'confirmed'::text, 'rejected'::text, 'withdrawn'::text])))
transfer_requests_tx_no_check: CHECK ((length(btrim(tx_no)) > 0))
CREATE INDEX idx_transfer_requests_center ON public.transfer_requests USING btree (center_id, status, created_at DESC)
CREATE INDEX idx_transfer_requests_screenshot ON public.transfer_requests USING btree (screenshot_file_id) WHERE (screenshot_file_id IS NOT NULL)
CREATE INDEX idx_transfer_requests_student ON public.transfer_requests USING btree (student_id, created_at DESC)
CREATE UNIQUE INDEX uq_transfer_requests_tx ON public.transfer_requests USING btree (center_id, tx_no) WHERE (status = ANY (ARRAY['pending'::text, 'confirmed'::text]))
```

</details>

## Касса и расходы

```mermaid
erDiagram
    asset_issues {
        bigint id PK
        bigint center_id FK
        bigint asset_id FK
    }
    assets {
        bigint id PK
        bigint center_id FK
    }
    cash_settings {
        bigint center_id PK,FK
    }
    cash_shifts {
        bigint id PK
        bigint center_id FK
        bigint branch_id FK
        bigint opened_by FK
    }
    expenses {
        bigint id PK
        bigint center_id FK
        bigint recurring_id FK
        bigint branch_id FK
    }
    recurring_expenses {
        bigint id PK
        bigint center_id FK
    }
    assets ||--o{ asset_issues : "asset_id"
    branches |o--o{ cash_shifts : "branch_id"
    accounts |o--o{ cash_shifts : "opened_by"
    branches |o--o{ expenses : "branch_id"
    recurring_expenses |o--o{ expenses : "recurring_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (6) не показаны; таблицы из других доменов показаны без полей: [`branches`](#branches), [`accounts`](#accounts). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### asset_issues

Выдача инвентаря ученику или сотруднику с отметкой возврата.

Требования: CTR-AST-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `asset_id` | `bigint` | FK → [`assets`](#assets)<br>NOT NULL | Выданный предмет. |
| `holder_kind` | `text` | NOT NULL | Кому выдан: ученику или сотруднику. Значения: `student`, `staff`. |
| `holder_id` | `bigint` | NOT NULL | id в students или staff, в зависимости от holder_kind (без FK). |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | issued или returned. Значения: `issued`, `returned`. По умолчанию: `'issued'::text`. |
| `issued_at` | `timestamp with time zone` | NOT NULL | Когда выдан. По умолчанию: `now()`. |
| `returned_at` | `timestamp with time zone` |  | Когда возвращён. |

<details><summary>Ограничения и индексы</summary>

```sql
asset_issues_holder_kind_check: CHECK ((holder_kind = ANY (ARRAY['student'::text, 'staff'::text])))
asset_issues_status_check: CHECK ((status = ANY (ARRAY['issued'::text, 'returned'::text])))
CREATE INDEX idx_asset_issues_center ON public.asset_issues USING btree (center_id)
CREATE INDEX idx_asset_issues_open ON public.asset_issues USING btree (center_id) WHERE (status = 'issued'::text)
```

</details>

### assets

Реестр единиц инвентаря центра. Модуль включается тарифом (plans.module_inventory).

Требования: CTR-AST-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название предмета. |
| `category` | `text` | NOT NULL | Категория. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | available — на месте, issued — выдан. Значения: `available`, `issued`. По умолчанию: `'available'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`asset_issues`](#asset_issues) (asset_id)

<details><summary>Ограничения и индексы</summary>

```sql
assets_status_check: CHECK ((status = ANY (ARRAY['available'::text, 'issued'::text])))
CREATE INDEX idx_assets_center ON public.assets USING btree (center_id)
```

</details>

### cash_settings

Настройки кассы центра: курс баллов, максимальная скидка баллами, срок жизни баллов, порог крупного сторно. Одна строка на центр.

Требования: CTR-SET-010· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | PK<br>FK → [`centers`](#centers) | Центр (одна строка на центр). |
| `coin_rate` | `integer` | NOT NULL | Сколько баллов равны 1 сомони. По умолчанию: `10`. |
| `max_discount_pct` | `integer` | NOT NULL | Максимальная доля оплаты баллами, %. По умолчанию: `25`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `coin_ttl_days` | `integer` | NOT NULL | Срок жизни новых лотов баллов, дни. По умолчанию: `180`. |
| `large_reversal_somoni` | `numeric(14,2)` | NOT NULL | Порог крупного сторно в сомони с точностью до дирама: от этой суммы поднимается сигнал security.alert; 0 — выключено. По умолчанию: `1000`. |

<details><summary>Ограничения и индексы</summary>

```sql
cash_settings_coin_rate_check: CHECK ((coin_rate >= 1))
cash_settings_max_discount_pct_check: CHECK (((max_discount_pct >= 0) AND (max_discount_pct <= 100)))
```

</details>

### cash_shifts

Кассовые смены: кто открыл, время открытия и закрытия.

Требования: CTR-FIN· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `cashier_name` | `text` | NOT NULL | Кассир. По умолчанию: `''::text`. |
| `opened_at` | `timestamp with time zone` | NOT NULL | Открытие смены. По умолчанию: `now()`. |
| `closed_at` | `timestamp with time zone` |  | Закрытие смены. |
| `status` | `text` | NOT NULL | open или closed. Значения: `open`, `closed`. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал кассира (BR-038); NULL — смена владельца на весь центр. |
| `opened_by` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт, открывший смену: одна открытая смена на кассира. |

**Ссылаются сюда:** [`payments`](#payments) (shift_id)

<details><summary>Ограничения и индексы</summary>

```sql
cash_shifts_status_check: CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])))
CREATE INDEX idx_cash_shifts_branch_id ON public.cash_shifts USING btree (branch_id)
CREATE INDEX idx_cash_shifts_center ON public.cash_shifts USING btree (center_id)
```

</details>

### expenses

Расходы центра по категориям: разовые и созданные из шаблонов повторяющихся. Отмена — сторно с причиной, исходная запись остаётся.

Требования: CTR-FIN-080, BR-031· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `category` | `text` | NOT NULL | Категория расхода. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `spent_on` | `date` | NOT NULL | Дата расхода. |
| `period` | `date` |  | Для созданных из шаблона — первое число месяца. |
| `recurring_id` | `bigint` | FK → [`recurring_expenses`](#recurring_expenses) | Шаблон, из которого создан расход. |
| `status` | `text` | NOT NULL | active или reversed (сторнирован). Значения: `active`, `reversed`. По умолчанию: `'active'::text`. |
| `reversal_reason` | `text` | NOT NULL | Причина сторно. По умолчанию: `''::text`. |
| `reversed_at` | `timestamp with time zone` |  | Когда сторнирован. |
| `recorded_by` | `bigint` |  | Кто внёс (uid без FK). |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма расхода; сомони с точностью до дирама. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал расхода (BR-038); NULL — расход центра, виден только владельцу. |

<details><summary>Ограничения и индексы</summary>

```sql
expenses_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
expenses_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'reversed'::text])))
CREATE INDEX idx_expenses_branch_id ON public.expenses USING btree (branch_id)
CREATE INDEX idx_expenses_center ON public.expenses USING btree (center_id, spent_on)
CREATE UNIQUE INDEX uq_expense_recurring_period ON public.expenses USING btree (center_id, recurring_id, period) WHERE (recurring_id IS NOT NULL)
```

</details>

### recurring_expenses

Шаблоны повторяющихся расходов; за каждый месяц из шаблона создаётся одна запись в expenses.

Требования: CTR-FIN-080· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `category` | `text` | NOT NULL | Категория. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `active` | `boolean` | NOT NULL | Шаблон действует. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `disabled_at` | `timestamp with time zone` |  | Когда отключён. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма за месяц; сомони с точностью до дирама. |

**Ссылаются сюда:** [`expenses`](#expenses) (recurring_id)

<details><summary>Ограничения и индексы</summary>

```sql
recurring_expenses_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
CREATE INDEX idx_recurring_expenses_center ON public.recurring_expenses USING btree (center_id)
```

</details>

## Зарплата

```mermaid
erDiagram
    salary_accruals {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint lesson_id FK
    }
    salary_entries {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
    }
    salary_payouts {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint proof_file_id FK
    }
    salary_schemes {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint group_id FK
    }
    staff_payout_methods {
        bigint center_id PK,FK
        bigint staff_id PK,FK
    }
    lessons ||--o| salary_accruals : "lesson_id"
    staff ||--o{ salary_accruals : "teacher_id"
    staff ||--o{ salary_entries : "teacher_id"
    files |o--o{ salary_payouts : "proof_file_id"
    staff ||--o{ salary_payouts : "teacher_id"
    groups |o--o{ salary_schemes : "group_id"
    staff ||--o{ salary_schemes : "teacher_id"
    staff ||--o{ staff_payout_methods : "staff_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (5) не показаны; таблицы из других доменов показаны без полей: [`lessons`](#lessons), [`staff`](#staff), [`files`](#files), [`groups`](#groups). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### salary_accruals

Начисления зарплаты преподавателю за проведённое занятие. Одно начисление на занятие.

Требования: CTR-PAY· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons)<br>NOT NULL | Занятие. |
| `scheme_type` | `text` | NOT NULL | Тип схемы, по которой считали. |
| `detail` | `text` | NOT NULL | Расшифровка расчёта. По умолчанию: `''::text`. |
| `at` | `timestamp with time zone` | NOT NULL | Когда начислено. По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Начислено за занятие; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (lesson_id)
CREATE INDEX idx_salary_accruals_teacher ON public.salary_accruals USING btree (teacher_id, at)
```

</details>

### salary_entries

Ручные записи зарплаты за период: аванс, штраф, премия с обязательной причиной.

Требования: CTR-PAY-030· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `kind` | `text` | NOT NULL | advance — аванс, fine — штраф, bonus — премия. Значения: `advance`, `fine`, `bonus`. |
| `reason` | `text` | NOT NULL | Причина, обязательна. |
| `period` | `date` | NOT NULL | Период ведомости (первое число месяца). |
| `created_by` | `text` | NOT NULL | Кто создал запись. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Сумма, всегда положительная; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
salary_entries_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
salary_entries_kind_check: CHECK ((kind = ANY (ARRAY['advance'::text, 'fine'::text, 'bonus'::text])))
CREATE INDEX idx_salary_entries_center_period ON public.salary_entries USING btree (center_id, period, teacher_id)
```

</details>

### salary_payouts

Отметки выплаты зарплаты за период (ведомость закрыта). Одна на центр, преподавателя и период.

Требования: CTR-PAY-030· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `period` | `date` | NOT NULL | Период ведомости. |
| `paid_by` | `text` | NOT NULL | Кто отметил выплату. По умолчанию: `''::text`. |
| `paid_at` | `timestamp with time zone` | NOT NULL | Когда выплачено. По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Выплаченная сумма; сомони с точностью до дирама. |
| `method` | `text` | NOT NULL | Способ выплаты: card, wallet, bank или cash. Значения: `card`, `wallet`, `bank`, `cash`. По умолчанию: `'cash'::text`. |
| `tx_no` | `text` | NOT NULL | Номер транзакции безналичной выплаты. По умолчанию: `''::text`. |
| `receipt_note` | `text` | NOT NULL | Расписка о получении наличных. По умолчанию: `''::text`. |
| `proof_file_id` | `bigint` | FK → [`files`](#files) | Файл подтверждения выплаты (необязательно). |

<details><summary>Ограничения и индексы</summary>

```sql
salary_payouts_method_check: CHECK ((method = ANY (ARRAY['card'::text, 'wallet'::text, 'bank'::text, 'cash'::text])))
CREATE INDEX idx_salary_payouts_proof ON public.salary_payouts USING btree (proof_file_id) WHERE (proof_file_id IS NOT NULL)
CREATE INDEX idx_salary_payouts_teacher_period ON public.salary_payouts USING btree (center_id, teacher_id, period)
```

</details>

### salary_schemes

Схемы оплаты преподавателя: фикс за занятие, за присутствующего ученика или процент от выручки. Схема по умолчанию или для конкретной группы.

Требования: CTR-PAY· создана в `0009_finance`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Группа; NULL — схема по умолчанию для преподавателя. |
| `type` | `text` | NOT NULL | fixed — за занятие, perhead — за присутствующего, revshare — процент. Значения: `fixed`, `perhead`, `revshare`. |
| `percent` | `integer` | NOT NULL | revshare: процент. По умолчанию: `0`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `rate_somoni` | `numeric(14,2)` | NOT NULL | fixed: ставка за занятие; perhead: за присутствующего ученика; сомони с точностью до дирама. По умолчанию: `0`. |
| `lesson_price_somoni` | `numeric(14,2)` | NOT NULL | revshare: цена урока на ученика; сомони с точностью до дирама. По умолчанию: `0`. |

<details><summary>Ограничения и индексы</summary>

```sql
salary_schemes_type_check: CHECK ((type = ANY (ARRAY['fixed'::text, 'perhead'::text, 'revshare'::text])))
CREATE UNIQUE INDEX uq_salary_scheme ON public.salary_schemes USING btree (teacher_id, COALESCE(group_id, (0)::bigint))
```

</details>

### staff_payout_methods

Способ получения зарплаты преподавателем в центре: реквизиты зашифрованы (secretbox), снаружи — маска; полностью видит только владелец.

Требования: CTR-PAY-040, BR-054· создана в `0005_staff`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `center_id` | `bigint` | PK<br>FK → [`centers`](#centers) | Центр, которому принадлежит запись. |
| `staff_id` | `bigint` | PK<br>FK → [`staff`](#staff) | Преподаватель. |
| `method` | `text` | NOT NULL | card, wallet, bank или cash. Значения: `card`, `wallet`, `bank`, `cash`. |
| `requisites_enc` | `bytea` |  | Реквизиты, зашифрованные ключом сервера; NULL для наличных. |
| `requisites_mask` | `text` | NOT NULL | Последние 4 знака реквизитов. По умолчанию: `''::text`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда способ изменён. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
staff_payout_methods_check: CHECK (((method = 'cash'::text) OR (requisites_enc IS NOT NULL)))
staff_payout_methods_method_check: CHECK ((method = ANY (ARRAY['card'::text, 'wallet'::text, 'bank'::text, 'cash'::text])))
```

</details>

## Баллы и награды

```mermaid
erDiagram
    coin_rule_grants {
        bigint id PK
        bigint center_id FK
        bigint rule_id FK
        bigint student_id FK
    }
    coin_rules {
        bigint id PK
        bigint center_id FK
    }
    group_point_budgets {
        bigint group_id PK,FK
    }
    point_grants {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint student_id FK
        bigint lesson_id FK
    }
    point_lots {
        bigint id PK
        bigint center_id FK
        bigint student_id FK
    }
    reward_orders {
        bigint id PK
        bigint center_id FK
        bigint reward_id FK
        bigint student_id FK
        bigint ordered_by_account_id FK
    }
    rewards {
        bigint id PK
        bigint center_id FK
        bigint image_file_id FK
    }
    student_achievements {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint student_id FK
    }
    coin_rules ||--o{ coin_rule_grants : "rule_id"
    students ||--o{ coin_rule_grants : "student_id"
    groups ||--o| group_point_budgets : "group_id"
    groups ||--o{ point_grants : "group_id"
    lessons |o--o{ point_grants : "lesson_id"
    students ||--o{ point_grants : "student_id"
    students ||--o{ point_lots : "student_id"
    accounts |o--o{ reward_orders : "ordered_by_account_id"
    rewards ||--o{ reward_orders : "reward_id"
    students ||--o{ reward_orders : "student_id"
    files |o--o{ rewards : "image_file_id"
    groups ||--o{ student_achievements : "group_id"
    students ||--o{ student_achievements : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (7) не показаны; таблицы из других доменов показаны без полей: [`students`](#students), [`groups`](#groups), [`lessons`](#lessons), [`accounts`](#accounts), [`files`](#files). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### coin_rule_grants

Факты начисления баллов по автоправилам. Обеспечивают идемпотентность ночного пересчёта: не чаще раза за период на ученика.

Требования: CTR-CIN-010· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `rule_id` | `bigint` | FK → [`coin_rules`](#coin_rules)<br>NOT NULL | Сработавшее правило. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `period` | `text` | NOT NULL | Период ГГГГ-ММ; не чаще одного начисления за период. |
| `coin` | `integer` | NOT NULL | Начислено баллов. |
| `granted_at` | `timestamp with time zone` | NOT NULL | Когда начислено. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (rule_id, student_id, period)
```

</details>

### coin_rules

Автоправила начисления баллов: порог успеваемости в процентах, размер награды, охват (центр, курс, группа).

Требования: CTR-CIN· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название правила. |
| `scope` | `text` | NOT NULL | Охват: весь центр, курс или группа. Значения: `academy`, `course`, `group`. |
| `threshold` | `integer` | NOT NULL | Порог успеваемости, % (1–100). |
| `coin` | `integer` | NOT NULL | Сколько баллов начислить. |
| `active` | `boolean` | NOT NULL | Правило действует. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`coin_rule_grants`](#coin_rule_grants) (rule_id)

<details><summary>Ограничения и индексы</summary>

```sql
coin_rules_coin_check: CHECK (((coin >= 1) AND (coin <= 10000)))
coin_rules_scope_check: CHECK ((scope = ANY (ARRAY['academy'::text, 'course'::text, 'group'::text])))
coin_rules_threshold_check: CHECK (((threshold >= 1) AND (threshold <= 100)))
CREATE INDEX idx_coin_rules_center ON public.coin_rules USING btree (center_id)
```

</details>

### group_point_budgets

Бюджет бонусных баллов группы на неделю или месяц, в пределах которого преподаватель выдаёт баллы.

Требования: LRN-TCH-040, BR-011· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `group_id` | `bigint` | PK<br>FK → [`groups`](#groups) | Группа (один бюджет на группу). |
| `period` | `text` | NOT NULL | Период бюджета: неделя или месяц. Значения: `week`, `month`. |
| `amount` | `integer` | NOT NULL | Баллов на период. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
group_point_budgets_amount_check: CHECK ((amount >= 0))
group_point_budgets_period_check: CHECK ((period = ANY (ARRAY['week'::text, 'month'::text])))
```

</details>

### point_grants

Бонусные баллы, которые преподаватель выдал ученику в группе (в пределах бюджета группы).

Требования: LRN-TCH-040· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons) | Занятие. |
| `amount` | `integer` | NOT NULL | Сколько баллов выдано. |
| `reason` | `text` | NOT NULL | За что. По умолчанию: `''::text`. |
| `at` | `timestamp with time zone` | NOT NULL | Когда выдано. По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_point_grants_group_at ON public.point_grants USING btree (group_id, at)
CREATE INDEX idx_point_grants_student ON public.point_grants USING btree (student_id)
```

</details>

### point_lots

Баллы ученика лотами со сроком действия. Списание по сроку (FIFO), остаток истёкшего лота сгорает. Источник истины; students.coin — кэш суммы.

Требования: CTR-FIN-030, BR-030· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `amount` | `integer` | NOT NULL | Баллов в лоте при начислении. |
| `remaining` | `integer` | NOT NULL | Неизрасходованный остаток. |
| `granted_at` | `timestamp with time zone` | NOT NULL | Когда начислен лот. По умолчанию: `now()`. |
| `expires_at` | `timestamp with time zone` |  | Когда сгорает остаток; NULL — бессрочно. |
| `source` | `text` | NOT NULL | Откуда баллы. По умолчанию: `''::text`. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `burned` | `integer` | NOT NULL | Сколько сгорело по сроку (отличает сгоревшее от потраченного). По умолчанию: `0`. |

<details><summary>Ограничения и индексы</summary>

```sql
point_lots_amount_check: CHECK ((amount > 0))
point_lots_remaining_check: CHECK ((remaining >= 0))
CREATE INDEX idx_point_lots_student ON public.point_lots USING btree (center_id, student_id, expires_at)
```

</details>

### reward_orders

Заказы наград: баллы списаны лотами при оформлении (spends — из каких лотов и с каким сроком), выдача в центре или отмена с причиной и возвратом баллов лотами с исходным сроком.

Требования: CTR-CIN-020, BR-055· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `reward_id` | `bigint` | FK → [`rewards`](#rewards)<br>NOT NULL | Награда. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик, за чьи баллы оформлен заказ. |
| `points` | `integer` | NOT NULL | Списано баллов (цена награды на момент обмена). |
| `status` | `text` | NOT NULL | pending (ожидает выдачи), issued (выдан), cancelled (отменён). Значения: `pending`, `issued`, `cancelled`. |
| `spends` | `jsonb` | NOT NULL | Списанные лоты: id, количество, срок — для возврата при отмене. По умолчанию: `'[]'::jsonb`. |
| `ordered_by_account_id` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт заказчика (родитель или ученик). |
| `ordered_by_role` | `text` | NOT NULL | parent или student. Значения: `parent`, `student`. |
| `issued_by` | `bigint` |  | Кто выдал (users.id). |
| `issued_at` | `timestamp with time zone` |  | Время выдачи. |
| `cancel_reason` | `text` | NOT NULL | Причина отмены (обязательна, не короче 5 символов). По умолчанию: `''::text`. |
| `cancelled_by` | `bigint` |  | Кто отменил (users.id). |
| `cancelled_at` | `timestamp with time zone` |  | Время отмены. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
reward_orders_check: CHECK (((status <> 'cancelled'::text) OR (length(btrim(cancel_reason)) >= 5)))
reward_orders_ordered_by_role_check: CHECK ((ordered_by_role = ANY (ARRAY['parent'::text, 'student'::text])))
reward_orders_points_check: CHECK ((points > 0))
reward_orders_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'issued'::text, 'cancelled'::text])))
CREATE INDEX idx_reward_orders_center ON public.reward_orders USING btree (center_id, status, created_at DESC)
CREATE INDEX idx_reward_orders_student ON public.reward_orders USING btree (student_id, created_at DESC)
```

</details>

### rewards

Каталог поощрений, которые ученик покупает за баллы.

Требования: CTR-RWD· создана в `0008_points`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название поощрения. |
| `category` | `text` | NOT NULL | Категория. |
| `price` | `integer` | NOT NULL | Цена в баллах. |
| `status` | `text` | NOT NULL | active или archived. Значения: `active`, `archived`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `description` | `text` | NOT NULL | Описание награды (до 600 символов). По умолчанию: `''::text`. |
| `image_file_id` | `bigint` | FK → [`files`](#files) | Картинка награды (файл центра). |
| `remaining` | `integer` |  | Остаток единиц; NULL — без ограничения. |

**Ссылаются сюда:** [`reward_orders`](#reward_orders) (reward_id)

<details><summary>Ограничения и индексы</summary>

```sql
rewards_price_check: CHECK ((price >= 1))
rewards_remaining_check: CHECK (((remaining IS NULL) OR (remaining >= 0)))
rewards_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_rewards_center ON public.rewards USING btree (center_id)
CREATE INDEX idx_rewards_image ON public.rewards USING btree (image_file_id) WHERE (image_file_id IS NOT NULL)
```

</details>

### student_achievements

Достижения учеников по итогам месяца в группе: выдаёт только система (воркер) по журналу, тестам и ДЗ; при равенстве — всем лучшим. Уникальность делает повторный расчёт идемпотентным.

Требования: LRN-PRN-050, BR-052· создана в `0007_learning`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups)<br>NOT NULL | Группа. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `kind` | `text` | NOT NULL | best_grade, best_tests, best_exams, no_absences или best_homework. Значения: `best_grade`, `best_tests`, `best_exams`, `no_absences`, `best_homework`. |
| `period` | `character(7)` | NOT NULL | Месяц ГГГГ-ММ (Asia/Dushanbe). |
| `value` | `numeric(6,2)` | NOT NULL | Результат: средний балл, процент, доля сданных вовремя ДЗ или число отметок. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (group_id, student_id, kind, period)
student_achievements_kind_check: CHECK ((kind = ANY (ARRAY['best_grade'::text, 'best_tests'::text, 'best_exams'::text, 'no_absences'::text, 'best_homework'::text])))
student_achievements_period_check: CHECK ((period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'::text))
CREATE INDEX idx_student_achievements_student ON public.student_achievements USING btree (student_id, period DESC)
```

</details>

## Сообщения

```mermaid
erDiagram
    dialog_reads {
        bigint dialog_id PK,FK
        bigint account_id PK,FK
    }
    dialogs {
        bigint id PK
        bigint account_a FK
        bigint account_b FK
    }
    messages {
        bigint id PK
        bigint dialog_id FK
        bigint sender_account_id FK
    }
    accounts ||--o{ dialog_reads : "account_id"
    dialogs ||--o{ dialog_reads : "dialog_id"
    accounts ||--o{ dialogs : "account_a"
    accounts ||--o{ dialogs : "account_b"
    dialogs ||--o{ messages : "dialog_id"
    accounts ||--o{ messages : "sender_account_id"
```

На схеме таблицы из других доменов показаны без полей: [`accounts`](#accounts). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### dialog_reads

До какого сообщения участник прочитал диалог (счётчик непрочитанных).

Требования: LRN-CHT-010· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `dialog_id` | `bigint` | PK<br>FK → [`dialogs`](#dialogs) | Диалог. |
| `account_id` | `bigint` | PK<br>FK → [`accounts`](#accounts) | Участник. |
| `last_read_message_id` | `bigint` | NOT NULL | Последнее прочитанное сообщение. По умолчанию: `0`. |

### dialogs

Личный диалог двух аккаунтов (account_a < account_b, один на пару); доступ только участникам.

Требования: LRN-CHT-010, BR-049· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `account_a` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Участник с меньшим id. |
| `account_b` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Участник с большим id. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `last_message_at` | `timestamp with time zone` |  | Время последнего сообщения (порядок списка; NULL — сообщений нет). |

**Ссылаются сюда:** [`dialog_reads`](#dialog_reads) (dialog_id), [`messages`](#messages) (dialog_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (account_a, account_b)
dialogs_check: CHECK ((account_a < account_b))
CREATE INDEX idx_dialogs_account_b ON public.dialogs USING btree (account_b)
```

</details>

### messages

Сообщение диалога: только текст; не попадает в логи, аудит и уведомления.

Требования: LRN-CHT-010, BR-049· создана в `0010_engagement`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `dialog_id` | `bigint` | FK → [`dialogs`](#dialogs)<br>NOT NULL | Диалог. |
| `sender_account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Отправитель. |
| `text` | `text` | NOT NULL | Текст, 1–4000 знаков. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
messages_text_check: CHECK (((char_length(text) >= 1) AND (char_length(text) <= 4000)))
CREATE INDEX idx_messages_dialog ON public.messages USING btree (dialog_id, id)
CREATE INDEX idx_messages_sender_time ON public.messages USING btree (sender_account_id, created_at)
```

</details>

## Аудит

```mermaid
erDiagram
    audit_log {
        bigint id PK
    }
    support_sessions {
        bigint id PK
        bigint user_id FK
        bigint center_id FK
    }
    users ||--o{ support_sessions : "user_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (1) не показаны; таблицы из других доменов показаны без полей: [`users`](#users). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### audit_log

Неизменяемый журнал аудита: кто, что и когда изменил, состояние до и после. UPDATE и DELETE запрещены триггером, строки связаны хеш-цепочкой sha256.

Требования: BR-010, NFR-SEC-020, ADR 0007· создана в `0003_audit_billing`· триггеры `trg_audit_log_chain`, `trg_audit_log_no_update`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `at` | `timestamp with time zone` | NOT NULL | Время события. По умолчанию: `now()`. |
| `actor_name` | `text` | NOT NULL | Кто выполнил действие (имя для истории). |
| `actor_role` | `text` | NOT NULL | Роль того, кто выполнил действие. |
| `ip` | `text` |  | IP-адрес. |
| `device` | `text` |  | Устройство или клиент. |
| `action` | `text` | NOT NULL | Действие. |
| `entity_type` | `text` | NOT NULL | Тип изменённого объекта. |
| `entity_id` | `text` |  | id объекта. |
| `entity_name` | `text` |  | Название объекта для истории. |
| `before` | `jsonb` |  | Состояние до изменения (JSONB). |
| `after` | `jsonb` |  | Состояние после изменения (JSONB). |
| `reason` | `text` |  | Причина изменения. |
| `prev_hash` | `text` | NOT NULL | Хеш предыдущей строки цепочки. По умолчанию: `''::text`. |
| `hash` | `text` | NOT NULL | sha256(prev_hash \|\| канонический payload) — защита от подделки. По умолчанию: `''::text`. |
| `center_id` | `bigint` |  | Центр записи (журнал центра, BR-060); входит в хеш-цепочку; NULL — событие платформы без центра. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_audit_log_at ON public.audit_log USING btree (at DESC)
CREATE INDEX idx_audit_log_center ON public.audit_log USING btree (center_id, at DESC) WHERE (center_id IS NOT NULL)
CREATE INDEX idx_audit_log_entity ON public.audit_log USING btree (entity_type, entity_id)
```

</details>

### support_sessions

Сессии режима поддержки: SuperAdmin входит в кабинет центра только при активной сессии (30 минут), только на чтение и без финансов центра. У каждой сессии причина входа.

Требования: PLT-CTR-050, BR-022· создана в `0002_platform`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `user_id` | `bigint` | FK → [`users`](#users)<br>NOT NULL | SuperAdmin (users.id), вошедший в режим поддержки. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `reason` | `text` | NOT NULL | Причина действия, видна в истории и журнале. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `expires_at` | `timestamp with time zone` | NOT NULL | Окончание сессии: после него кабинет центра закрыт для этого входа. |

<details><summary>Ограничения и индексы</summary>

```sql
support_sessions_check: CHECK ((expires_at > created_at))
support_sessions_reason_check: CHECK ((length(btrim(reason)) >= 5))
CREATE INDEX idx_support_sessions_active ON public.support_sessions USING btree (user_id, center_id, expires_at)
```

</details>
