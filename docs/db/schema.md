# Схема базы данных

Фактическая схема PostgreSQL бэкенда (`backend/`) после миграции `0060`: 64 таблиц, 626 полей, 103 внешних ключей. Снимок снят с локальной базы, в которой применены все миграции, поэтому учитывает и `CREATE TABLE`, и последующие `ALTER`.

- Источник правды — миграции `backend/internal/migrate/migrations/`. Этот документ их не заменяет; после новой миграции его пересобирают командой `python3 docs/db/tools/build.py` (временная база, рабочая не затрагивается).
- Целевая модель данных описана в `docs/tz/20-data-model.md`; расхождения с ней собраны в разделе [«Расхождения с моделью данных ТЗ»](#расхождения-с-моделью-данных-тз).
- Назначения таблиц и описания полей составлены по комментариям миграций. Описания с пометкой *(по названию)* выведены из имени поля, в миграциях они не прокомментированы.
- Допустимые значения полей взяты из CHECK-ограничений базы.
- Интерактивная версия с поиском: [`schema.html`](schema.html).

## Расхождения с моделью данных ТЗ

| Правило в `20-data-model.md` | Фактическая схема |
|:--|:--|
| RLS на каждой таблице центра, тест на таблицу без политики | RLS есть у `students` (политики `students_tenant_isolation`). У остальных 44 таблиц с колонкой центра изоляция держится на условиях `WHERE` в репозиториях. |
| Составные ключи (`tenant_id`, `id`) | База не мешает связать строку с объектом другого центра: изоляция обеспечивается кодом. |
| Идентификаторы UUID v7 | `id bigint` (identity) у 49 таблиц, `text` у 4 (`invoices`, `plans`, `sms_packages`, `sms_sales`); у 11 таблиц ключ без колонки `id`. |
| Колонка центра `tenant_id` | `center_id` в 40 таблицах; `tenant_id` в `catalog_leads`, `memberships`, `nps_responses`, `student_guardians`, `users`. |
| Деньги `NUMERIC(14,2)` в сомони, суффикс `_somoni` | 30 колонок `*_somoni` — все `numeric(14,2)`, как требует `BR-027`. |
| Баллы — целые числа | `integer` в `group_point_budgets.amount`, `point_grants.amount`, `point_lots.amount`, `point_lots.remaining`, `students.coin`. |
| Финансовые журналы только на добавление | Триггеры `ledger` (`trg_ledger_no_update`) и `audit_log` (`trg_audit_log_chain`, `trg_audit_log_no_update`) запрещают изменение; у `audit_log` хеш-цепочка sha256. |

## Домены и связи между ними

Блоки — домены (группировка по назначению, в базе её нет), стрелки — внешние ключи из одного домена в другой с их количеством. Ключи на `centers` (центр-владелец записи) учтены в стрелках к домену «Платформа и тарифы».

```mermaid
flowchart LR
    D0["Платформа и тарифы<br/>10 табл."]
    D1["Идентификация и доступ<br/>9 табл."]
    D2["Люди центра<br/>3 табл."]
    D3["Каталог и маркетплейс<br/>5 табл."]
    D4["Учёба и журнал<br/>8 табл."]
    D5["Деньги: счета и платежи<br/>12 табл."]
    D6["Касса и расходы<br/>6 табл."]
    D7["Зарплата<br/>4 табл."]
    D8["Баллы и награды<br/>6 табл."]
    D9["Аудит<br/>1 табл."]
    D1 -->|2| D0
    D2 -->|3| D0
    D2 -->|3| D1
    D2 -->|1| D4
    D3 -->|5| D0
    D3 -->|1| D1
    D3 -->|1| D2
    D3 -->|1| D4
    D4 -->|8| D0
    D4 -->|1| D1
    D4 -->|5| D2
    D5 -->|9| D0
    D5 -->|4| D2
    D5 -->|3| D4
    D5 -->|1| D6
    D6 -->|6| D0
    D7 -->|4| D0
    D7 -->|4| D2
    D7 -->|2| D4
    D8 -->|5| D0
    D8 -->|3| D2
    D8 -->|3| D4
```

## Содержание

- [Платформа и тарифы](#платформа-и-тарифы): [`branch_submissions`](#branch_submissions), [`branches`](#branches), [`center_integrations`](#center_integrations), [`center_profiles`](#center_profiles), [`centers`](#centers), [`managers`](#managers), [`plans`](#plans), [`platform_settings`](#platform_settings), [`sms_packages`](#sms_packages), [`sms_sales`](#sms_sales)
- [Идентификация и доступ](#идентификация-и-доступ): [`access_credentials`](#access_credentials), [`accounts`](#accounts), [`connect_requests`](#connect_requests), [`login_attempts`](#login_attempts), [`memberships`](#memberships), [`otp_codes`](#otp_codes), [`revoked_tokens`](#revoked_tokens), [`telegram_links`](#telegram_links), [`users`](#users)
- [Люди центра](#люди-центра): [`staff`](#staff), [`student_guardians`](#student_guardians), [`students`](#students)
- [Каталог и маркетплейс](#каталог-и-маркетплейс): [`catalog_leads`](#catalog_leads), [`course_access`](#course_access), [`course_requests`](#course_requests), [`courses`](#courses), [`nps_responses`](#nps_responses)
- [Учёба и журнал](#учёба-и-журнал): [`attendance`](#attendance), [`files`](#files), [`groups`](#groups), [`lessons`](#lessons), [`notifications`](#notifications), [`teacher_shifts`](#teacher_shifts), [`test_submissions`](#test_submissions), [`tests`](#tests)
- [Деньги: счета и платежи](#деньги-счета-и-платежи): [`acquiring_connections`](#acquiring_connections), [`acquiring_unmatched`](#acquiring_unmatched), [`charges`](#charges), [`discount_assignments`](#discount_assignments), [`discount_rules`](#discount_rules), [`idempotency_keys`](#idempotency_keys), [`invoice_events`](#invoice_events), [`invoices`](#invoices), [`ledger`](#ledger), [`lesson_balances`](#lesson_balances), [`payments`](#payments), [`topup_requests`](#topup_requests)
- [Касса и расходы](#касса-и-расходы): [`asset_issues`](#asset_issues), [`assets`](#assets), [`cash_settings`](#cash_settings), [`cash_shifts`](#cash_shifts), [`expenses`](#expenses), [`recurring_expenses`](#recurring_expenses)
- [Зарплата](#зарплата): [`salary_accruals`](#salary_accruals), [`salary_entries`](#salary_entries), [`salary_payouts`](#salary_payouts), [`salary_schemes`](#salary_schemes)
- [Баллы и награды](#баллы-и-награды): [`coin_rule_grants`](#coin_rule_grants), [`coin_rules`](#coin_rules), [`group_point_budgets`](#group_point_budgets), [`point_grants`](#point_grants), [`point_lots`](#point_lots), [`rewards`](#rewards)
- [Аудит](#аудит): [`audit_log`](#audit_log)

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

Требования: PLT-MOD· создана в `0005_moderation`· изменена в `0049_branch_id_columns`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `branch` | `text` | NOT NULL | Название филиала. |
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
CREATE INDEX idx_branch_submissions_status ON public.branch_submissions USING btree (status)
CREATE INDEX idx_branch_submissions_center ON public.branch_submissions USING btree (center_id)
```

</details>

### branches

Филиалы центра как самостоятельные записи: основной филиал, статус «действует» или «приостановлен» при выходе за лимит тарифа. Статус не зависит от публикации в каталоге.

Требования: CTR-ORG-010, BR-044· создана в `0048_branches`.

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

**Ссылаются сюда:** [`branch_submissions`](#branch_submissions) (branch_id), [`groups`](#groups) (branch_id), [`teacher_shifts`](#teacher_shifts) (branch_id)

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

Требования: PLT-CTR-040· создана в `0034_center_integrations`.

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

Требования: CTR-*· создана в `0006_cabinet`.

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

Требования: PLT-CTR, BR-034· создана в `0001_init`· изменена в `0029_center_offer`, `0032_subscription_state`, `0037_center_scheduled_plan`, `0054_center_downgraded_at`, `0060_drop_money_diram_columns`.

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

**Ссылаются сюда:** [`acquiring_connections`](#acquiring_connections) (center_id), [`acquiring_unmatched`](#acquiring_unmatched) (center_id), [`asset_issues`](#asset_issues) (center_id), [`assets`](#assets) (center_id), [`branch_submissions`](#branch_submissions) (center_id), [`branches`](#branches) (center_id), [`cash_settings`](#cash_settings) (center_id), [`cash_shifts`](#cash_shifts) (center_id), [`catalog_leads`](#catalog_leads) (tenant_id), [`center_integrations`](#center_integrations) (center_id), [`center_profiles`](#center_profiles) (center_id), [`charges`](#charges) (center_id), [`coin_rule_grants`](#coin_rule_grants) (center_id), [`coin_rules`](#coin_rules) (center_id), [`course_access`](#course_access) (center_id), [`course_requests`](#course_requests) (center_id), [`courses`](#courses) (owner_center_id), [`discount_assignments`](#discount_assignments) (center_id), [`discount_rules`](#discount_rules) (center_id), [`expenses`](#expenses) (center_id), [`files`](#files) (center_id), [`groups`](#groups) (center_id), [`invoices`](#invoices) (center_id), [`ledger`](#ledger) (center_id), [`lessons`](#lessons) (center_id), [`memberships`](#memberships) (tenant_id), [`notifications`](#notifications) (center_id), [`nps_responses`](#nps_responses) (tenant_id), [`payments`](#payments) (center_id), [`point_grants`](#point_grants) (center_id), [`point_lots`](#point_lots) (center_id), [`recurring_expenses`](#recurring_expenses) (center_id), [`rewards`](#rewards) (center_id), [`salary_accruals`](#salary_accruals) (center_id), [`salary_entries`](#salary_entries) (center_id), [`salary_payouts`](#salary_payouts) (center_id), [`salary_schemes`](#salary_schemes) (center_id), [`sms_sales`](#sms_sales) (center_id), [`staff`](#staff) (center_id), [`student_guardians`](#student_guardians) (tenant_id), [`students`](#students) (center_id), [`teacher_shifts`](#teacher_shifts) (center_id), [`tests`](#tests) (center_id), [`topup_requests`](#topup_requests) (center_id), [`users`](#users) (tenant_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (name)
centers_branches_used_check: CHECK ((branches_used >= 0))
centers_overdraft_limit_somoni_check: CHECK ((overdraft_limit_somoni >= (0)::numeric))
centers_staff_used_check: CHECK ((staff_used >= 0))
centers_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
centers_storage_used_gb_check: CHECK ((storage_used_gb >= 0))
CREATE INDEX idx_centers_city ON public.centers USING btree (city)
CREATE INDEX idx_centers_status ON public.centers USING btree (status)
CREATE INDEX idx_centers_plan_id ON public.centers USING btree (plan_id)
```

</details>

### managers

Менеджеры платформы, которые сопровождают центры (закрепляются за центром в centers.manager_id).

Требования: PLT-CTR· создана в `0001_init`.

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

Требования: PLT-TRF· создана в `0001_init`· изменена в `0060_drop_money_diram_columns`.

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
| `module_geo` | `boolean` | NOT NULL | Включён гео-чек-ин смен. По умолчанию: `true`. |
| `active` | `boolean` | NOT NULL | Тариф доступен для выбора. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `price_somoni` | `numeric(14,2)` | NOT NULL | Цена тарифа за период; сомони с точностью до дирама. По умолчанию: `0`. |

**Ссылаются сюда:** [`centers`](#centers) (offer_plan_id), [`centers`](#centers) (plan_id), [`centers`](#centers) (scheduled_plan_id)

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

Требования: Q-037, BR-036· создана в `0030_platform_settings`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `key` | `text` | PK | Ключ настройки (допустимые ключи заданы в коде). |
| `value` | `text` | NOT NULL | Значение настройки строкой. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

### sms_packages

Каталог SMS-пакетов, которые платформа продаёт центрам.

Требования: PLT-SMS· создана в `0004_sms`· изменена в `0060_drop_money_diram_columns`.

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

Требования: PLT-SMS, BR-020· создана в `0004_sms`· изменена в `0060_drop_money_diram_columns`.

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
CREATE INDEX idx_sms_sales_package ON public.sms_sales USING btree (package_id)
CREATE INDEX idx_sms_sales_status ON public.sms_sales USING btree (status)
CREATE INDEX idx_sms_sales_center ON public.sms_sales USING btree (center_id)
```

</details>

## Идентификация и доступ

```mermaid
erDiagram
    access_credentials {
        bigint id PK
    }
    accounts {
        bigint id PK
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
    }
    otp_codes {
        text phone PK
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
    accounts ||--o{ memberships : "account_id"
    accounts ||--o| telegram_links : "account_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (2) не показаны. В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### access_credentials

Логины и пароли (bcrypt) сотрудников и учеников, выданные центром. Логин уникален на платформе.

Требования: BR-025· создана в `0006_cabinet`.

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

### accounts

Единый аккаунт человека по номеру телефона (E.164) для мобильного входа по SMS-коду. Роли задаются членствами, а не аккаунтом.

Требования: BR-035, BR-036· создана в `0010_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `phone` | `text` | NOT NULL | Номер телефона в формате E.164, уникален. |
| `display_name` | `text` | NOT NULL | Отображаемое имя. По умолчанию: `''::text`. |
| `locale` | `text` | NOT NULL | Язык интерфейса и уведомлений. Значения: `ru`, `tg`. По умолчанию: `'ru'::text`. |
| `status` | `text` | NOT NULL | Аккаунт активен или заблокирован. Значения: `active`, `blocked`. По умолчанию: `'active'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`memberships`](#memberships) (account_id), [`notifications`](#notifications) (account_id), [`nps_responses`](#nps_responses) (rater_account_id), [`staff`](#staff) (account_id), [`student_guardians`](#student_guardians) (account_id), [`students`](#students) (account_id), [`telegram_links`](#telegram_links) (account_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (phone)
accounts_locale_check: CHECK ((locale = ANY (ARRAY['ru'::text, 'tg'::text])))
accounts_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
```

</details>

### connect_requests

Заявки на подключение нового центра. Самостоятельной регистрации нет: SuperAdmin рассматривает заявку и создаёт центр.

Требования: PLT-CTR-070, PLT-CTR-020· создана в `0043_connect_requests`· изменена в `0044_connect_requests_review`.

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

Требования: BR-025, SYS-ACC-020· создана в `0001_init`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `login` | `text` | PK | Логин. |
| `fail_count` | `integer` | NOT NULL | Неудачных попыток подряд. По умолчанию: `0`. |
| `locked_until` | `timestamp with time zone` |  | До какого момента вход заблокирован. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

### memberships

Членства: роль аккаунта в конкретном центре. У человека может быть несколько ролей, по строке на роль.

Требования: BR-035, BR-038, BR-040· создана в `0010_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts)<br>NOT NULL | Аккаунт человека. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, в котором действует роль. |
| `role` | `text` | NOT NULL | Роль в центре. Значения: `owner`, `admin`, `cashier`, `teacher`, `student`, `parent`. |
| `status` | `text` | NOT NULL | active или revoked (роль отозвана). Значения: `active`, `revoked`. По умолчанию: `'active'::text`. |
| `branch_id` | `bigint` |  | Филиал; обязателен для admin и cashier, проверяется в сервисе (BR-038). |
| `created_by` | `text` | NOT NULL | Кто создал запись. По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
memberships_role_check: CHECK ((role = ANY (ARRAY['owner'::text, 'admin'::text, 'cashier'::text, 'teacher'::text, 'student'::text, 'parent'::text])))
memberships_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'revoked'::text])))
CREATE UNIQUE INDEX uq_membership ON public.memberships USING btree (account_id, tenant_id, role)
CREATE INDEX idx_memberships_tenant ON public.memberships USING btree (tenant_id, role)
CREATE INDEX idx_memberships_account ON public.memberships USING btree (account_id)
```

</details>

### otp_codes

Одноразовые коды входа по SMS: хеш кода, срок жизни, счётчик попыток. Одна строка на телефон.

Требования: SYS-ACC-030· создана в `0010_identity`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `phone` | `text` | PK | Телефон, на который отправлен код. |
| `code_hash` | `text` | NOT NULL | Хеш кода (сам код не хранится). |
| `expires_at` | `timestamp with time zone` | NOT NULL | До какого момента код действует. |
| `attempts` | `integer` | NOT NULL | Число попыток ввода. По умолчанию: `0`. |
| `requested_at` | `timestamp with time zone` | NOT NULL | Когда код запрошен. По умолчанию: `now()`. |

### revoked_tokens

Отозванные refresh-токены (выход из системы): хранится только идентификатор jti, не сам токен. Записи после истечения срока удаляет воркер.

Требования: SYS-ACC-030· создана в `0047_revoked_tokens`.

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

Требования: INT-NTF-010· создана в `0035_telegram_links`.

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

Требования: BR-022, BR-025, SYS-ACC· создана в `0001_init`· изменена в `0041_user_temp_password_expiry`.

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
    }
    accounts |o--o{ staff : "account_id"
    accounts ||--o{ student_guardians : "account_id"
    students ||--o{ student_guardians : "student_id"
    accounts |o--o{ students : "account_id"
    groups |o--o{ students : "group_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (3) не показаны; таблицы из других доменов показаны без полей: [`accounts`](#accounts), [`groups`](#groups). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### staff

Сотрудники центра (преподаватели и администраторы): роль, статус, даты найма и увольнения.

Требования: CTR-*· создана в `0006_cabinet`· изменена в `0012_drop_center_manager`, `0053_staff_suspension`, `0056_staff_account`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | ФИО сотрудника. |
| `role` | `text` | NOT NULL | Роль в центре. Значения: `teacher`, `admin`. |
| `phone` | `text` | NOT NULL | Телефон. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Работает или уволен. Значения: `active`, `dismissed`, `suspended`. |
| `hired_at` | `timestamp with time zone` | NOT NULL | Дата найма. По умолчанию: `now()`. |
| `dismissed_at` | `timestamp with time zone` |  | Дата увольнения. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `suspended_reason` | `text` |  | Причина приостановки сотрудника сверх лимита тарифа: plan_downgrade или plan_change. Значения: `plan_downgrade`, `plan_change`. |
| `suspended_at` | `timestamp with time zone` |  | Когда сотрудник приостановлен; NULL — не приостановлен. |
| `account_id` | `bigint` | FK → [`accounts`](#accounts) | Аккаунт сотрудника по телефону для входа в Web-приложение; NULL — не привязан. |

**Ссылаются сюда:** [`groups`](#groups) (teacher_id), [`lessons`](#lessons) (teacher_id), [`salary_accruals`](#salary_accruals) (teacher_id), [`salary_entries`](#salary_entries) (teacher_id), [`salary_payouts`](#salary_payouts) (teacher_id), [`salary_schemes`](#salary_schemes) (teacher_id), [`teacher_shifts`](#teacher_shifts) (teacher_id)

<details><summary>Ограничения и индексы</summary>

```sql
staff_role_check: CHECK ((role = ANY (ARRAY['teacher'::text, 'admin'::text])))
staff_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'dismissed'::text, 'suspended'::text])))
staff_suspended_reason_check: CHECK ((suspended_reason = ANY (ARRAY['plan_downgrade'::text, 'plan_change'::text])))
CREATE INDEX idx_staff_status ON public.staff USING btree (status)
CREATE INDEX idx_staff_center ON public.staff USING btree (center_id)
CREATE INDEX idx_staff_account_id ON public.staff USING btree (account_id)
```

</details>

### student_guardians

Связь родителя или опекуна (аккаунт) с учеником. У ребёнка может быть несколько родителей, у родителя — несколько детей.

Требования: LRN-PRN-010/020, BR-036· создана в `0013_guardians`.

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
CREATE UNIQUE INDEX uq_guardian ON public.student_guardians USING btree (student_id, account_id)
CREATE INDEX idx_guardians_tenant ON public.student_guardians USING btree (tenant_id)
```

</details>

### students

Ученики центра: контакты, группа, баллы, переплата, привязка к аккаунту. Единственная таблица с включённым RLS.

Требования: CTR-*, LRN-PRN-010· создана в `0006_cabinet`· изменена в `0010_identity`, `0021_payment_allocation`, `0031_rls_students`, `0040_student_birth_date`, `0060_drop_money_diram_columns`· RLS включён.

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

**Ссылаются сюда:** [`attendance`](#attendance) (student_id), [`charges`](#charges) (student_id), [`coin_rule_grants`](#coin_rule_grants) (student_id), [`discount_assignments`](#discount_assignments) (student_id), [`lesson_balances`](#lesson_balances) (student_id), [`nps_responses`](#nps_responses) (student_id), [`payments`](#payments) (student_id), [`point_grants`](#point_grants) (student_id), [`point_lots`](#point_lots) (student_id), [`student_guardians`](#student_guardians) (student_id), [`test_submissions`](#test_submissions) (student_id)

<details><summary>Ограничения и индексы</summary>

```sql
students_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'blocked'::text])))
CREATE INDEX idx_students_group ON public.students USING btree (group_id)
CREATE INDEX idx_students_center ON public.students USING btree (center_id)
CREATE INDEX idx_students_account ON public.students USING btree (account_id)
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
    }
    course_access {
        bigint id PK
        bigint center_id FK
        bigint course_id FK
    }
    course_requests {
        bigint id PK
        bigint center_id FK
        bigint course_id FK
    }
    courses {
        bigint id PK
        bigint owner_center_id FK
    }
    nps_responses {
        bigint id PK
        bigint tenant_id FK
        bigint student_id FK
        bigint rater_account_id FK
    }
    groups |o--o{ catalog_leads : "group_id"
    courses ||--o{ course_access : "course_id"
    courses ||--o{ course_requests : "course_id"
    accounts |o--o{ nps_responses : "rater_account_id"
    students ||--o{ nps_responses : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (5) не показаны; таблицы из других доменов показаны без полей: [`groups`](#groups), [`accounts`](#accounts), [`students`](#students). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### catalog_leads

Лиды центра из публичного каталога: заявка на пробный урок без аккаунта, воронка статусов до зачисления.

Требования: LRN-CAT-010, CTR-CRM-010· создана в `0011_catalog`· изменена в `0042_lead_parent_name`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `tenant_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись (то же, что center_id в других таблицах). |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Желаемая группа (необязательно). |
| `name` | `text` | NOT NULL | ФИО ученика. |
| `phone` | `text` | NOT NULL | Телефон родителя (E.164). |
| `source` | `text` | NOT NULL | Источник заявки, по умолчанию catalog. По умолчанию: `'catalog'::text`. |
| `note` | `text` | NOT NULL | Свободный комментарий. По умолчанию: `''::text`. |
| `status` | `text` | NOT NULL | Этап воронки. Значения: `new`, `contacted`, `trial`, `enrolled`, `lost`. По умолчанию: `'new'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |
| `parent_name` | `text` | NOT NULL | Имя родителя; при зачислении становится именем его аккаунта. По умолчанию: `''::text`. |

<details><summary>Ограничения и индексы</summary>

```sql
catalog_leads_status_check: CHECK ((status = ANY (ARRAY['new'::text, 'contacted'::text, 'trial'::text, 'enrolled'::text, 'lost'::text])))
CREATE INDEX idx_catalog_leads_tenant ON public.catalog_leads USING btree (tenant_id, status)
```

</details>

### course_access

Доступы центров к курсам магазина: источник (счёт, баланс, бонус), отзыв, версия курса на момент передачи. Один активный доступ на пару центр–курс.

Требования: BR-014, BR-015· создана в `0003_marketplace`.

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

### course_requests

Заявки центров на покупку курса из магазина и решение по ним.

Требования: Маркетплейс· создана в `0003_marketplace`.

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
CREATE INDEX idx_course_requests_status ON public.course_requests USING btree (status)
CREATE INDEX idx_course_requests_course ON public.course_requests USING btree (course_id)
CREATE INDEX idx_course_requests_center ON public.course_requests USING btree (center_id)
```

</details>

### courses

Курсы магазина методик: платформенные (owner_center_id = NULL) и собственные курсы центров. Программа (модули → уроки → материалы) хранится JSONB-документом.

Требования: BR-014, BR-015· создана в `0003_marketplace`· изменена в `0060_drop_money_diram_columns`.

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

**Ссылаются сюда:** [`course_access`](#course_access) (course_id), [`course_requests`](#course_requests) (course_id)

<details><summary>Ограничения и индексы</summary>

```sql
courses_price_somoni_check: CHECK ((price_somoni >= (0)::numeric))
courses_status_check: CHECK ((status = ANY (ARRAY['draft'::text, 'published'::text, 'private'::text])))
CREATE INDEX idx_courses_status ON public.courses USING btree (status)
CREATE UNIQUE INDEX uq_courses_center_title ON public.courses USING btree (owner_center_id, lower(title)) WHERE (owner_center_id IS NOT NULL)
CREATE INDEX idx_courses_direction ON public.courses USING btree (direction)
CREATE INDEX idx_courses_owner ON public.courses USING btree (owner_center_id)
CREATE UNIQUE INDEX uq_courses_platform_title ON public.courses USING btree (lower(title)) WHERE (owner_center_id IS NULL)
```

</details>

### nps_responses

Оценки качества уроков (1–5 звёзд): ежемесячный опрос и опрос после пробного занятия. Оценка 1–3 помечается тревожной.

Требования: LRN-PRN-040, CTR-ANL-010· создана в `0014_nps`.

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
CREATE UNIQUE INDEX uq_nps_monthly ON public.nps_responses USING btree (tenant_id, student_id, period) WHERE (kind = 'monthly'::text)
CREATE INDEX idx_nps_tenant ON public.nps_responses USING btree (tenant_id, created_at)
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
    }
    groups {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint branch_id FK
    }
    lessons {
        bigint id PK
        bigint center_id FK
        bigint group_id FK
        bigint teacher_id FK
    }
    notifications {
        bigint id PK
        bigint account_id FK
        bigint center_id FK
    }
    teacher_shifts {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint branch_id FK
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
    }
    lessons ||--o{ attendance : "lesson_id"
    students ||--o{ attendance : "student_id"
    branches |o--o{ groups : "branch_id"
    staff |o--o{ groups : "teacher_id"
    groups ||--o{ lessons : "group_id"
    staff |o--o{ lessons : "teacher_id"
    accounts ||--o{ notifications : "account_id"
    branches |o--o{ teacher_shifts : "branch_id"
    staff ||--o{ teacher_shifts : "teacher_id"
    students ||--o{ test_submissions : "student_id"
    tests ||--o{ test_submissions : "test_id"
    groups |o--o{ tests : "group_id"
    lessons |o--o{ tests : "lesson_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (6) не показаны; таблицы из других доменов показаны без полей: [`students`](#students), [`branches`](#branches), [`staff`](#staff), [`accounts`](#accounts). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### attendance

Отметки посещаемости и оценки ученика на занятии. Одна строка на пару занятие–ученик.

Требования: LRN-TCH· создана в `0008_journal`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons)<br>NOT NULL | Занятие. |
| `student_id` | `bigint` | FK → [`students`](#students)<br>NOT NULL | Ученик. |
| `status` | `text` | NOT NULL | Присутствовал, опоздал, отсутствовал или уважительная причина. Значения: `present`, `late`, `absent`, `excused`. |
| `late_min` | `integer` | NOT NULL | Опоздание, минуты. По умолчанию: `0`. |
| `grade` | `integer` |  | Оценка за занятие; NULL — без оценки. |
| `tags` | `text` | NOT NULL | Метки преподавателя (строкой, по названию). По умолчанию: `''::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |
| `updated_at` | `timestamp with time zone` | NOT NULL | Когда запись последний раз изменялась (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (lesson_id, student_id)
attendance_status_check: CHECK ((status = ANY (ARRAY['present'::text, 'late'::text, 'absent'::text, 'excused'::text])))
CREATE INDEX idx_attendance_student ON public.attendance USING btree (student_id)
CREATE INDEX idx_attendance_lesson ON public.attendance USING btree (lesson_id)
```

</details>

### files

Метаданные файлов центра. Содержимое лежит в объектном хранилище по storage_key, загрузка и скачивание — по предподписанным ссылкам.

Требования: ADR 0019· создана в `0025_files`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `kind` | `text` | NOT NULL | Назначение файла *(по названию)*. По умолчанию: `''::text`. |
| `content_type` | `text` | NOT NULL | MIME-тип. |
| `size_bytes` | `bigint` | NOT NULL | Размер, байт. |
| `storage_key` | `text` | NOT NULL | Ключ объекта в хранилище, уникален. |
| `status` | `text` | NOT NULL | pending — ожидает загрузки, uploaded — загружен. Значения: `pending`, `uploaded`. По умолчанию: `'pending'::text`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (storage_key)
files_size_bytes_check: CHECK ((size_bytes >= 0))
files_status_check: CHECK ((status = ANY (ARRAY['pending'::text, 'uploaded'::text])))
CREATE INDEX idx_files_center ON public.files USING btree (center_id)
```

</details>

### groups

Учебные группы центра: курс, филиал, преподаватель, расписание, вместимость, цена и правила начисления баллов.

Требования: CTR-GRP-010, BR-028· создана в `0006_cabinet`· изменена в `0019_group_price`, `0049_branch_id_columns`, `0060_drop_money_diram_columns`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `name` | `text` | NOT NULL | Название группы. |
| `course` | `text` | NOT NULL | Курс или предмет (текстом). |
| `branch` | `text` | NOT NULL | Филиал (текстом). |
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

**Ссылаются сюда:** [`catalog_leads`](#catalog_leads) (group_id), [`charges`](#charges) (group_id), [`group_point_budgets`](#group_point_budgets) (group_id), [`lesson_balances`](#lesson_balances) (group_id), [`lessons`](#lessons) (group_id), [`payments`](#payments) (group_id), [`point_grants`](#point_grants) (group_id), [`salary_schemes`](#salary_schemes) (group_id), [`students`](#students) (group_id), [`tests`](#tests) (group_id)

<details><summary>Ограничения и индексы</summary>

```sql
groups_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_groups_branch_id ON public.groups USING btree (branch_id)
CREATE INDEX idx_groups_teacher ON public.groups USING btree (teacher_id)
CREATE INDEX idx_groups_center ON public.groups USING btree (center_id)
```

</details>

### lessons

Конкретные занятия группы: автоматически из расписания или внеплановые. Одно занятие на группу в день.

Требования: LRN-TCH· создана в `0008_journal`· изменена в `0058_lesson_started_at`.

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

**Ссылаются сюда:** [`attendance`](#attendance) (lesson_id), [`point_grants`](#point_grants) (lesson_id), [`salary_accruals`](#salary_accruals) (lesson_id), [`tests`](#tests) (lesson_id)

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (group_id, date)
lessons_status_check: CHECK ((status = ANY (ARRAY['planned'::text, 'conducted'::text])))
CREATE INDEX idx_lessons_group_date ON public.lessons USING btree (group_id, date)
CREATE INDEX idx_lessons_center ON public.lessons USING btree (center_id)
```

</details>

### notifications

Уведомления на языке получателя с каналом доставки и статусом. Идемпотентность по event_key; при сбое канала уведомление остаётся failed и повторяется.

Требования: INT-NTF-010· создана в `0026_notifications`.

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

### teacher_shifts

Смены преподавателя с гео-чек-ином: начало, конец, координаты, филиал.

Требования: LRN-TCH-010· создана в `0008_journal`· изменена в `0049_branch_id_columns`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `branch` | `text` | NOT NULL | Филиал. По умолчанию: `''::text`. |
| `started_at` | `timestamp with time zone` | NOT NULL | Начало смены. По умолчанию: `now()`. |
| `gps_lat` | `double precision` | NOT NULL | Широта при чек-ине. По умолчанию: `0`. |
| `gps_lng` | `double precision` | NOT NULL | Долгота при чек-ине. По умолчанию: `0`. |
| `ended_at` | `timestamp with time zone` |  | Конец смены; NULL — смена открыта. |
| `branch_id` | `bigint` | FK → [`branches`](#branches) | Филиал, в котором открыта смена. |

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_teacher_shifts_center ON public.teacher_shifts USING btree (center_id)
CREATE INDEX idx_teacher_shifts_branch_id ON public.teacher_shifts USING btree (branch_id)
```

</details>

### test_submissions

Ответы ученика на тест и результат автопроверки в процентах. Одна попытка на пару тест–ученик.

Требования: LRN-TCH-030· создана в `0008_journal`.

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

Требования: LRN-TCH-030· создана в `0008_journal`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `group_id` | `bigint` | FK → [`groups`](#groups) | Группа. |
| `lesson_id` | `bigint` | FK → [`lessons`](#lessons) | Занятие. |
| `title` | `text` | NOT NULL | Название теста. |
| `questions` | `jsonb` | NOT NULL | Вопросы: [{text, options[], correct}]. По умолчанию: `'[]'::jsonb`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

**Ссылаются сюда:** [`test_submissions`](#test_submissions) (test_id)

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_tests_center ON public.tests USING btree (center_id)
```

</details>

## Деньги: счета и платежи

```mermaid
erDiagram
    acquiring_connections {
        bigint id PK
        bigint center_id FK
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
    groups ||--o{ charges : "group_id"
    students ||--o{ charges : "student_id"
    discount_rules ||--o{ discount_assignments : "rule_id"
    students ||--o{ discount_assignments : "student_id"
    invoices ||--o{ invoice_events : "invoice_id"
    invoices |o--o{ ledger : "invoice_id"
    groups ||--o{ lesson_balances : "group_id"
    students ||--o{ lesson_balances : "student_id"
    charges |o--o{ payments : "charge_id"
    groups |o--o{ payments : "group_id"
    cash_shifts |o--o{ payments : "shift_id"
    students ||--o{ payments : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (9) не показаны; таблицы из других доменов показаны без полей: [`groups`](#groups), [`students`](#students), [`cash_shifts`](#cash_shifts). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### acquiring_connections

Подключения центра к эквайрингу: публичный токен в адресе вебхука и секрет подписи, зашифрованный AES-GCM.

Требования: INT-ACQ-010, NFR-SEC-040· создана в `0018_acquiring`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `conn_token` | `text` | NOT NULL | Публичный токен подключения в адресе вебхука. |
| `secret_enc` | `bytea` | NOT NULL | Секрет подписи вебхука, зашифрованный AES-GCM. |
| `provider` | `text` | NOT NULL | Провайдер эквайринга. По умолчанию: `'stub'::text`. |
| `active` | `boolean` | NOT NULL | Подключение действует. По умолчанию: `true`. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (conn_token)
CREATE INDEX idx_acquiring_connections_center ON public.acquiring_connections USING btree (center_id)
```

</details>

### acquiring_unmatched

Платежи из вебхука эквайринга, для которых не нашёлся ученик; очередь ручного разбора.

Требования: INT-ACQ-010· создана в `0018_acquiring`· изменена в `0060_drop_money_diram_columns`.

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

Требования: CTR-FIN-050, BR-028/029/032· создана в `0020_charges`· изменена в `0033_discounts`, `0060_drop_money_diram_columns`.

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

**Ссылаются сюда:** [`payments`](#payments) (charge_id)

<details><summary>Ограничения и индексы</summary>

```sql
charges_source_check: CHECK ((source = ANY (ARRAY['monthly'::text, 'manual'::text])))
CREATE UNIQUE INDEX uq_charge_period ON public.charges USING btree (center_id, student_id, group_id, period)
CREATE INDEX idx_charges_center_period ON public.charges USING btree (center_id, period)
```

</details>

### discount_assignments

Назначение правила скидки ученику администратором, причина обязательна. Одно активное назначение правила на ученика.

Требования: CTR-FIN-100, BR-037· создана в `0033_discounts`.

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
CREATE UNIQUE INDEX uq_discount_active ON public.discount_assignments USING btree (center_id, student_id, rule_id) WHERE (status = 'active'::text)
CREATE INDEX idx_discount_assign_student ON public.discount_assignments USING btree (center_id, student_id, status)
```

</details>

### discount_rules

Правила ручных скидок, которые задаёт владелец центра: процент или фиксированная сумма, срок действия.

Требования: CTR-FIN-100, BR-037· создана в `0033_discounts`· изменена в `0060_drop_money_diram_columns`.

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

Требования: money.md· создана в `0002_billing`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `endpoint` | `text` | PK | Эндпоинт операции. |
| `key` | `text` | PK | Ключ из заголовка Idempotency-Key или id события. |
| `status_code` | `integer` | NOT NULL | HTTP-код сохранённого ответа. |
| `response` | `jsonb` | NOT NULL | Сохранённый ответ. |
| `created_at` | `timestamp with time zone` | NOT NULL | Когда запись создана (UTC). По умолчанию: `now()`. |

### invoice_events

История событий счёта: выставлен → напоминание → оплата → применено (или отмена, отсрочка).

Требования: PLT-BIL· создана в `0002_billing`.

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

Требования: PLT-BIL· создана в `0002_billing`· изменена в `0055_invoices_accept_suspension`, `0060_drop_money_diram_columns`.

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
| `plan_from_id` | `text` |  | Смена тарифа: прежний тариф. |
| `plan_from_name` | `text` |  | Название прежнего тарифа. |
| `plan_to_id` | `text` |  | Смена тарифа: новый тариф. |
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
CREATE INDEX idx_invoices_status ON public.invoices USING btree (status)
CREATE INDEX idx_invoices_kind ON public.invoices USING btree (kind)
```

</details>

### ledger

Журнал проводок по балансу центра на платформе. Источник истины для centers.balance_somoni, только добавление; ошибка исправляется сторно.

Требования: BR-010, PLT-BAL-030· создана в `0002_billing`· изменена в `0036_ledger_storno`, `0059_money_somoni_columns`, `0060_drop_money_diram_columns`· триггеры `trg_ledger_no_update`.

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

Требования: CTR-FIN, BR-022, BR-029, BR-033, BR-040· создана в `0009_finance`· изменена в `0015_reconciliation`, `0017_p2p`, `0018_acquiring`, `0021_payment_allocation`, `0022_point_lots`, `0060_drop_money_diram_columns`.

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

<details><summary>Ограничения и индексы</summary>

```sql
payments_amount_somoni_check: CHECK ((amount_somoni >= (0)::numeric))
payments_final_somoni_check: CHECK ((final_somoni >= (0)::numeric))
payments_lessons_check: CHECK ((lessons >= 0))
payments_method_check: CHECK ((method = ANY (ARRAY['cash'::text, 'pos'::text, 'card'::text, 'p2p'::text, 'acq'::text, 'points'::text])))
payments_status_check: CHECK ((status = ANY (ARRAY['paid'::text, 'refunded'::text])))
CREATE INDEX idx_payments_student ON public.payments USING btree (student_id)
CREATE UNIQUE INDEX uq_payment_tx ON public.payments USING btree (center_id, tx_no) WHERE (tx_no <> ''::text)
CREATE INDEX idx_payments_shift ON public.payments USING btree (shift_id)
CREATE INDEX idx_payments_center ON public.payments USING btree (center_id)
```

</details>

### topup_requests

Запросы центра на пополнение баланса на платформе. Пополнение проводит платформа, после чего запрос закрывается.

Требования: Q-018, CTR-STL-010· создана в `0038_topup_requests`· изменена в `0060_drop_money_diram_columns`.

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
    }
    expenses {
        bigint id PK
        bigint center_id FK
        bigint recurring_id FK
    }
    recurring_expenses {
        bigint id PK
        bigint center_id FK
    }
    assets ||--o{ asset_issues : "asset_id"
    recurring_expenses |o--o{ expenses : "recurring_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (6) не показаны. В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### asset_issues

Выдача инвентаря ученику или сотруднику с отметкой возврата.

Требования: CTR-AST-010· создана в `0027_inventory`.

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

Требования: CTR-AST-010· создана в `0027_inventory`.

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

Требования: CTR-SET-010· создана в `0009_finance`· изменена в `0022_point_lots`, `0024_alert_settings`, `0059_money_somoni_columns`.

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

**Ссылаются сюда:** [`payments`](#payments) (shift_id)

<details><summary>Ограничения и индексы</summary>

```sql
cash_shifts_status_check: CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])))
CREATE INDEX idx_cash_shifts_center ON public.cash_shifts USING btree (center_id)
```

</details>

### expenses

Расходы центра по категориям: разовые и созданные из шаблонов повторяющихся. Отмена — сторно с причиной, исходная запись остаётся.

Требования: CTR-FIN-080, BR-031· создана в `0016_expenses`· изменена в `0060_drop_money_diram_columns`.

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

<details><summary>Ограничения и индексы</summary>

```sql
expenses_amount_somoni_check: CHECK ((amount_somoni > (0)::numeric))
expenses_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'reversed'::text])))
CREATE INDEX idx_expenses_center ON public.expenses USING btree (center_id, spent_on)
CREATE UNIQUE INDEX uq_expense_recurring_period ON public.expenses USING btree (center_id, recurring_id, period) WHERE (recurring_id IS NOT NULL)
```

</details>

### recurring_expenses

Шаблоны повторяющихся расходов; за каждый месяц из шаблона создаётся одна запись в expenses.

Требования: CTR-FIN-080· создана в `0016_expenses`· изменена в `0060_drop_money_diram_columns`.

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
    }
    salary_schemes {
        bigint id PK
        bigint center_id FK
        bigint teacher_id FK
        bigint group_id FK
    }
    lessons ||--o| salary_accruals : "lesson_id"
    staff ||--o{ salary_accruals : "teacher_id"
    staff ||--o{ salary_entries : "teacher_id"
    staff ||--o{ salary_payouts : "teacher_id"
    groups |o--o{ salary_schemes : "group_id"
    staff ||--o{ salary_schemes : "teacher_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (4) не показаны; таблицы из других доменов показаны без полей: [`lessons`](#lessons), [`staff`](#staff), [`groups`](#groups). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### salary_accruals

Начисления зарплаты преподавателю за проведённое занятие. Одно начисление на занятие.

Требования: CTR-PAY· создана в `0009_finance`· изменена в `0060_drop_money_diram_columns`.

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

Требования: CTR-PAY-030, Q-030· создана в `0046_salary_entries`· изменена в `0060_drop_money_diram_columns`.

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

Требования: CTR-PAY-030, Q-030· создана в `0046_salary_entries`· изменена в `0060_drop_money_diram_columns`.

| Поле | Тип | Ключ | Описание |
|:--|:--|:--|:--|
| `id` | `bigint` | PK | Идентификатор записи. |
| `center_id` | `bigint` | FK → [`centers`](#centers)<br>NOT NULL | Центр, которому принадлежит запись. |
| `teacher_id` | `bigint` | FK → [`staff`](#staff)<br>NOT NULL | Преподаватель (сотрудник центра). |
| `period` | `date` | NOT NULL | Период ведомости. |
| `paid_by` | `text` | NOT NULL | Кто отметил выплату. По умолчанию: `''::text`. |
| `paid_at` | `timestamp with time zone` | NOT NULL | Когда выплачено. По умолчанию: `now()`. |
| `amount_somoni` | `numeric(14,2)` | NOT NULL | Выплаченная сумма; сомони с точностью до дирама. |

<details><summary>Ограничения и индексы</summary>

```sql
UNIQUE (center_id, teacher_id, period)
```

</details>

### salary_schemes

Схемы оплаты преподавателя: фикс за занятие, за присутствующего ученика или процент от выручки. Схема по умолчанию или для конкретной группы.

Требования: CTR-PAY· создана в `0009_finance`· изменена в `0060_drop_money_diram_columns`.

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
    rewards {
        bigint id PK
        bigint center_id FK
    }
    coin_rules ||--o{ coin_rule_grants : "rule_id"
    students ||--o{ coin_rule_grants : "student_id"
    groups ||--o| group_point_budgets : "group_id"
    groups ||--o{ point_grants : "group_id"
    lessons |o--o{ point_grants : "lesson_id"
    students ||--o{ point_grants : "student_id"
    students ||--o{ point_lots : "student_id"
```

На схеме связи `center_id`/`tenant_id` → `centers` (5) не показаны; таблицы из других доменов показаны без полей: [`students`](#students), [`groups`](#groups), [`lessons`](#lessons). В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### coin_rule_grants

Факты начисления баллов по автоправилам. Обеспечивают идемпотентность ночного пересчёта: не чаще раза за период на ученика.

Требования: CTR-CIN-010, Q-019· создана в `0039_coin_rule_grants`.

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

Требования: CTR-CIN· создана в `0007_coins`.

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

Требования: LRN-TCH-040, BR-011· создана в `0008_journal`.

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

Требования: LRN-TCH-040· создана в `0008_journal`.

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
```

</details>

### point_lots

Баллы ученика лотами со сроком действия. Списание по сроку (FIFO), остаток истёкшего лота сгорает. Источник истины; students.coin — кэш суммы.

Требования: CTR-FIN-030, BR-030· создана в `0022_point_lots`· изменена в `0023_lot_burned`.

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

### rewards

Каталог поощрений, которые ученик покупает за баллы.

Требования: CTR-RWD· создана в `0007_coins`.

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

<details><summary>Ограничения и индексы</summary>

```sql
rewards_price_check: CHECK ((price >= 1))
rewards_status_check: CHECK ((status = ANY (ARRAY['active'::text, 'archived'::text])))
CREATE INDEX idx_rewards_center ON public.rewards USING btree (center_id)
```

</details>

## Аудит

```mermaid
erDiagram
    audit_log {
        bigint id PK
    }
```

В блоках только ключевые поля (PK, FK); все поля — в таблицах ниже.

### audit_log

Неизменяемый журнал аудита: кто, что и когда изменил, состояние до и после. UPDATE и DELETE запрещены триггером, строки связаны хеш-цепочкой sha256.

Требования: BR-010, NFR-SEC-020, ADR 0007· создана в `0001_init`· изменена в `0028_audit_chain`· триггеры `trg_audit_log_chain`, `trg_audit_log_no_update`.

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

<details><summary>Ограничения и индексы</summary>

```sql
CREATE INDEX idx_audit_log_at ON public.audit_log USING btree (at DESC)
CREATE INDEX idx_audit_log_entity ON public.audit_log USING btree (entity_type, entity_id)
```

</details>
