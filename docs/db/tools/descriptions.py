# Назначение таблиц и описания полей. Источник: комментарии миграций backend/internal/migrate/migrations
# и названия колонок. Поля с пометкой «по названию» в миграциях не прокомментированы.

TABLES = {
 'plans': ('Тарифы платформы: цена, лимиты (сотрудники, хранилище, филиалы) и включённые модули.', 'PLT-TRF'),
 'managers': ('Менеджеры платформы, которые сопровождают центры (закрепляются за центром в centers.manager_id).', 'PLT-CTR'),
 'centers': ('Учебные центры, подключённые к платформе: тариф, баланс на платформе, подписка, использование лимитов, статус.', 'PLT-CTR, BR-034'),
 'platform_settings': ('Настройки платформы в формате ключ–значение; допустимые ключи задаются в коде. Первый ключ — возраст самостоятельного входа ребёнка.', 'BR-036'),
 'center_profiles': ('Публичный профиль центра для каталога: направление, описание, год основания, логотип и баннер. Одна строка на центр.', 'CTR-*'),
 'center_integrations': ('Включение интеграций (SMS, Telegram, push, эквайринг) для отдельного центра. Нет строки — интеграция выключена; ключи шлюзов хранятся в конфиге окружения.', 'PLT-CTR-040'),
 'sms_packages': ('Каталог SMS-пакетов, которые платформа продаёт центрам.', 'PLT-SMS'),
 'sms_sales': ('Продажи и бонусные начисления SMS-пакетов центрам с остатком SMS. Цена фиксируется в строке продажи: смена цены пакета действует только на новые продажи.', 'PLT-SMS, BR-020'),
 'branch_submissions': ('Заявки центров на публикацию филиала в каталоге и очередь модерации: адрес, координаты центра и геокодера, описания на трёх языках.', 'PLT-MOD'),
 'users': ('Веб-учётки с входом по логину и паролю: SuperAdmin и сотрудники центров. tenant_id изолирует данные центра, NULL у SuperAdmin.', 'BR-022, BR-025, SYS-ACC'),
 'accounts': ('Единый аккаунт человека по номеру телефона (E.164) для мобильного входа по SMS-коду. Роли задаются членствами, а не аккаунтом.', 'BR-035, BR-036'),
 'memberships': ('Членства: роль аккаунта в конкретном центре. У человека может быть несколько ролей, по строке на роль.', 'BR-035, BR-038, BR-040'),
 'otp_codes': ('Одноразовые коды входа по SMS: хеш кода, срок жизни, счётчик попыток. Одна строка на телефон.', 'SYS-ACC-030'),
 'login_attempts': ('Защита от подбора пароля: после 5 неудач подряд логин блокируется на 15 минут.', 'BR-025, SYS-ACC-020'),
 'access_credentials': ('Логины и пароли (bcrypt) сотрудников и учеников, выданные центром. Логин уникален на платформе.', 'BR-025'),
 'telegram_links': ('Привязка аккаунта к чату Telegram для доставки уведомлений: пользователь делится контактом с ботом, аккаунт находится по телефону.', 'INT-NTF-010'),
 'connect_requests': ('Заявки на подключение нового центра. Самостоятельной регистрации нет: SuperAdmin рассматривает заявку и создаёт центр.', 'PLT-CTR-070, PLT-CTR-020'),
 'students': ('Ученики центра: контакты, группа, баллы, переплата, привязка к аккаунту. Единственная таблица с включённым RLS.', 'CTR-*, LRN-PRN-010'),
 'student_guardians': ('Связь родителя или опекуна (аккаунт) с учеником. У ребёнка может быть несколько родителей, у родителя — несколько детей.', 'LRN-PRN-010/020, BR-036'),
 'staff': ('Сотрудники центра (преподаватели, администраторы и кассиры): роль, филиал, статус, даты найма и увольнения.', 'CTR-*'),
 'courses': ('Курсы магазина методик: платформенные (owner_center_id = NULL) и собственные курсы центров. Программа (модули → уроки → материалы) хранится JSONB-документом.', 'BR-014, BR-015'),
 'course_access': ('Доступы центров к курсам магазина: источник (счёт, баланс, бонус), отзыв, версия курса на момент передачи. Один активный доступ на пару центр–курс.', 'BR-014, BR-015'),
 'course_requests': ('Заявки центров на покупку курса из магазина и решение по ним.', 'Маркетплейс'),
 'catalog_leads': ('Лиды центра из публичного каталога: заявка на пробный урок без аккаунта, воронка статусов до зачисления.', 'LRN-CAT-010, CTR-CRM-010'),
 'nps_responses': ('Оценки качества уроков (1–5 звёзд): ежемесячный опрос и опрос после пробного занятия. Оценка 1–3 помечается тревожной.', 'LRN-PRN-040, CTR-ANL-010'),
 'groups': ('Учебные группы центра: курс, филиал, преподаватель, расписание, вместимость, цена и правила начисления баллов.', 'CTR-GRP-010, BR-028'),
 'lessons': ('Конкретные занятия группы: автоматически из расписания или внеплановые. Одно занятие на группу в день.', 'LRN-TCH'),
 'attendance': ('Отметки посещаемости и оценки ученика на занятии. Одна строка на пару занятие–ученик.', 'LRN-TCH'),

 'tests': ('Тесты с автопроверкой для группы или занятия; вопросы с вариантами и правильным ответом в JSONB.', 'LRN-TCH-030'),
 'test_submissions': ('Лучший результат ученика по тесту (BR-048): одна строка на пару тест–ученик, обновляется только более высоким результатом.', 'LRN-TCH-030'),
 'test_attempts': ('Попытки ученика по тесту (BR-048): вопросы попытки, ответы и результат. Попытка расходуется при начале; незавершённая у пары тест–ученик одна.', 'LRN-TCH-030'),
 'files': ('Метаданные файлов центра. Содержимое лежит в объектном хранилище по storage_key, загрузка и скачивание — по предподписанным ссылкам.', 'ADR 0019'),
 'notifications': ('Уведомления на языке получателя с каналом доставки и статусом. Идемпотентность по event_key; при сбое канала уведомление остаётся failed и повторяется.', 'INT-NTF-010'),
 'ledger': ('Журнал проводок по балансу центра на платформе. Источник истины для centers.balance_somoni, только добавление; ошибка исправляется сторно.', 'BR-010, PLT-BAL-030'),
 'invoices': ('Счета платформы центру: продление, смена тарифа, покупка курса, пробный период. Номера вида INV-N.', 'PLT-BIL'),
 'invoice_events': ('История событий счёта: выставлен → напоминание → оплата → применено (или отмена, отсрочка).', 'PLT-BIL'),
 'payments': ('Платежи учеников в кассу центра: сумма, скидка баллами, способ оплаты, смена, возврат, сверка, привязка к начислению. Деньги центра отделены от баланса на платформе.', 'CTR-FIN, BR-022, BR-029, BR-033, BR-040'),
 'charges': ('Начисления ученику за месяц по связке ученик + группа. Долг = total − paid; просрочка — с 1-го числа следующего месяца.', 'CTR-FIN-050, BR-028/029/032'),
 'lesson_balances': ('Оплаченные, но ещё не проведённые уроки ученика в группе.', 'CTR-FIN'),
 'topup_requests': ('Запросы центра на пополнение баланса на платформе. Пополнение проводит платформа, после чего запрос закрывается.', 'CTR-STL-010'),
 'discount_rules': ('Правила ручных скидок, которые задаёт владелец центра: процент или фиксированная сумма, срок действия.', 'CTR-FIN-100, BR-037'),
 'discount_assignments': ('Назначение правила скидки ученику администратором, причина обязательна. Одно активное назначение правила на ученика.', 'CTR-FIN-100, BR-037'),
 'acquiring_connections': ('Подключения центра к эквайрингу: публичный токен в адресе вебхука и секрет подписи, зашифрованный AES-GCM.', 'INT-ACQ-010, NFR-SEC-040'),
 'acquiring_unmatched': ('Платежи из вебхука эквайринга, для которых не нашёлся ученик; очередь ручного разбора.', 'INT-ACQ-010'),
 'idempotency_keys': ('Ключи идемпотентности денежных операций: повтор запроса с тем же ключом возвращает сохранённый ответ. Сюда же идёт дедупликация событий эквайринга.', 'money.md'),
 'cash_settings': ('Настройки кассы центра: курс баллов, максимальная скидка баллами, срок жизни баллов, порог крупного сторно. Одна строка на центр.', 'CTR-SET-010'),
 'cash_shifts': ('Кассовые смены: кто открыл, время открытия и закрытия.', 'CTR-FIN'),
 'expenses': ('Расходы центра по категориям: разовые и созданные из шаблонов повторяющихся. Отмена — сторно с причиной, исходная запись остаётся.', 'CTR-FIN-080, BR-031'),
 'recurring_expenses': ('Шаблоны повторяющихся расходов; за каждый месяц из шаблона создаётся одна запись в expenses.', 'CTR-FIN-080'),
 'assets': ('Реестр единиц инвентаря центра. Модуль включается тарифом (plans.module_inventory).', 'CTR-AST-010'),
 'asset_issues': ('Выдача инвентаря ученику или сотруднику с отметкой возврата.', 'CTR-AST-010'),
 'salary_schemes': ('Схемы оплаты преподавателя: фикс за занятие, за присутствующего ученика или процент от выручки. Схема по умолчанию или для конкретной группы.', 'CTR-PAY'),
 'salary_accruals': ('Начисления зарплаты преподавателю за проведённое занятие. Одно начисление на занятие.', 'CTR-PAY'),
 'salary_entries': ('Ручные записи зарплаты за период: аванс, штраф, премия с обязательной причиной.', 'CTR-PAY-030'),
 'salary_payouts': ('Отметки выплаты зарплаты за период (ведомость закрыта). Одна на центр, преподавателя и период.', 'CTR-PAY-030'),
 'coin_rules': ('Автоправила начисления баллов: порог успеваемости в процентах, размер награды, охват (центр, курс, группа).', 'CTR-CIN'),
 'coin_rule_grants': ('Факты начисления баллов по автоправилам. Обеспечивают идемпотентность ночного пересчёта: не чаще раза за период на ученика.', 'CTR-CIN-010'),
 'rewards': ('Каталог поощрений, которые ученик покупает за баллы.', 'CTR-RWD'),
 'point_grants': ('Бонусные баллы, которые преподаватель выдал ученику в группе (в пределах бюджета группы).', 'LRN-TCH-040'),
 'point_lots': ('Баллы ученика лотами со сроком действия. Списание по сроку (FIFO), остаток истёкшего лота сгорает. Источник истины; students.coin — кэш суммы.', 'CTR-FIN-030, BR-030'),
 'group_point_budgets': ('Бюджет бонусных баллов группы на неделю или месяц, в пределах которого преподаватель выдаёт баллы.', 'LRN-TCH-040, BR-011'),
 'audit_log': ('Неизменяемый журнал аудита: кто, что и когда изменил, состояние до и после. UPDATE и DELETE запрещены триггером, строки связаны хеш-цепочкой sha256.', 'BR-010, NFR-SEC-020, ADR 0007'),
}

# Поля, которые означают одно и то же во всех таблицах.
COMMON = {
 'id': 'Идентификатор записи.',
 'created_at': 'Когда запись создана (UTC).',
 'updated_at': 'Когда запись последний раз изменялась (UTC).',
 'center_id': 'Центр, которому принадлежит запись.',
 'tenant_id': 'Центр, которому принадлежит запись (то же, что center_id в других таблицах).',
 'student_id': 'Ученик.',
 'group_id': 'Группа.',
 'teacher_id': 'Преподаватель (сотрудник центра).',
 'lesson_id': 'Занятие.',
 'account_id': 'Аккаунт человека.',
 'invoice_id': 'Счёт платформы.',
 'course_id': 'Курс магазина.',
 'note': 'Свободный комментарий.',
 'reason': 'Причина действия, видна в истории и журнале.',
 'actor_name': 'Кто выполнил действие (имя для истории).',
 'actor_role': 'Роль того, кто выполнил действие.',
 'created_by': 'Кто создал запись.',
 'name': 'Название.',
 'phone': 'Телефон.',
 'active': 'Запись действует; false — отключена.',
 'method': 'Способ оплаты.',
 'reference': 'Номер документа или транзакции для сверки.',
 'period': 'Период, к которому относится запись.',
 'amount_diram': 'Сумма в дирамах (1 сомони = 100 дирам).',
 'price_diram': 'Цена в дирамах.',
 'status': 'Статус записи.',
}

COLS = {
 # plans
 'plans.id': 'Код тарифа (строка, например free).', 'plans.name': 'Название тарифа, уникально.',
 'plans.price_diram': 'Цена тарифа за период в дирамах.', 'plans.limit_staff': 'Лимит сотрудников.',
 'plans.limit_storage_gb': 'Лимит файлового хранилища, ГБ.', 'plans.limit_branches': 'Лимит филиалов.',
 'plans.module_payroll': 'Включён модуль зарплат.', 'plans.module_inventory': 'Включён модуль инвентаря.',
 'plans.module_crm': 'Включён модуль CRM (лиды).',
 'plans.active': 'Тариф доступен для выбора.',
 # managers
 'managers.name': 'Имя менеджера платформы, уникально.', 'managers.active': 'Менеджер работает.',
 # centers
 'centers.name': 'Название центра, уникально на платформе.', 'centers.city': 'Город.', 'centers.owner': 'Имя владельца центра.',
 'centers.phone': 'Контактный телефон центра.', 'centers.plan_id': 'Текущий тариф.',
 'centers.balance_diram': 'Баланс центра на платформе в дирамах; кэш, источник истины — ledger.',
 'centers.overdraft_limit_diram': 'Лимит овердрафта; в первой версии всегда 0 (BR-005/BR-006).', 'centers.grade_scale': 'Шкала оценок центра: 5 или 100, по умолчанию 5; меняет владелец (BR-057).', 'centers.contract_template': 'Текст договора с родителем с полями {ребёнок}, {родитель}, {группа}, {цена}, {дата}; пусто — договор не формируется (BR-061).',
 'centers.staff_used': 'Сколько сотрудников использовано из лимита тарифа.', 'centers.storage_used_gb': 'Занятый объём хранилища, ГБ (по факту загруженных файлов).',
 'centers.branches_used': 'Сколько филиалов использовано из лимита.', 'centers.last_login_at': 'Последний вход в кабинет центра; NULL — ещё не входил.',
 'centers.lessons_7d': 'Число занятий за последние 7 дней, метрика активности (по названию).',
 'centers.status': 'Решение платформы о центре: active или blocked. Блокировка сильнее любого состояния подписки.',
 'centers.expires_at': 'Когда истекает оплаченный период; NULL — бессрочно (бесплатный тариф).',
 'centers.manager_id': 'Закреплённый менеджер платформы.', 'centers.contacted': 'Менеджер связался с центром (по названию).',
 'centers.reminded': 'Центру отправлено напоминание (по названию).', 'centers.offer_plan_id': 'Адресное предложение сменить тариф; NULL — предложения нет.',
 'centers.subscription_state': 'Состояние подписки (active, grace, read_only, suspended); пересчитывает воркер от expires_at.',
 'centers.scheduled_plan_id': 'Тариф для запланированного понижения после окончания оплаченного периода; NULL — не запланировано.',
 # platform_settings
 'platform_settings.key': 'Ключ настройки (допустимые ключи заданы в коде).', 'platform_settings.value': 'Значение настройки строкой.',
 # center_profiles
 'center_profiles.center_id': 'Центр (одна строка на центр).', 'center_profiles.direction': 'Направление обучения.',
 'center_profiles.description': 'Описание центра для каталога.', 'center_profiles.founded_year': 'Год основания.',
 'center_profiles.logo': 'Логотип (ссылка или ключ файла, по названию).', 'center_profiles.banner': 'Баннер (ссылка или ключ файла, по названию).',
 # center_integrations
 'center_integrations.kind': 'Вид интеграции.', 'center_integrations.enabled': 'Интеграция включена для центра.',
 # sms
 'sms_packages.id': 'Код пакета.', 'sms_packages.sms': 'Число SMS в пакете.', 'sms_packages.description': 'Описание пакета.',
 'sms_packages.active': 'Пакет продаётся.', 'sms_sales.id': 'Номер продажи (из последовательности sms_sale_seq).',
 'sms_sales.package_id': 'Проданный пакет.', 'sms_sales.sms': 'Сколько SMS начислено.', 'sms_sales.remaining': 'Остаток неизрасходованных SMS.',
 'sms_sales.price_diram': 'Цена на момент продажи.', 'sms_sales.bought_at': 'Когда куплен пакет.', 'sms_sales.status': 'paid — оплачен, bonus — подарен.',
 # branch_submissions
 'branch_submissions.city': 'Город.', 'branch_submissions.district': 'Район.',
 'branch_submissions.address': 'Адрес.', 'branch_submissions.phone': 'Телефон филиала.', 'branch_submissions.gps_lat': 'Широта, указанная центром.',
 'branch_submissions.gps_lng': 'Долгота, указанная центром.', 'branch_submissions.geo_lat': 'Широта по геокодеру.', 'branch_submissions.geo_lng': 'Долгота по геокодеру.',
 'branch_submissions.desc_ru': 'Описание на русском.', 'branch_submissions.desc_tj': 'Описание на таджикском.', 'branch_submissions.desc_en': 'Описание на английском.',
 'branch_submissions.reason': 'Причина возврата или отклонения.', 'branch_submissions.gps_ok': 'Точка центра совпала с геокодером.',
 'branch_submissions.submitted_at': 'Когда подана заявка.', 'branch_submissions.submitted_by': 'Кто подал.', 'branch_submissions.decided_at': 'Когда модератор принял решение.',
 # users
 'users.login': 'Логин в нижнем регистре, уникален.', 'users.password_hash': 'Хеш пароля (bcrypt).', 'users.role': 'Роль веб-учётки.',
 'users.name': 'Имя пользователя.', 'users.tenant_id': 'Центр пользователя; NULL у SuperAdmin.', 'users.must_change_password': 'При следующем входе нужно сменить пароль.',
 'users.active': 'Учётка включена.', 'users.password_changed_at': 'Когда пароль меняли последний раз.',
 'users.temp_password_expires_at': 'Срок временного пароля (24 часа с выдачи); NULL — срок не задан.',
 # accounts / memberships / otp
 'accounts.phone': 'Номер телефона в формате E.164, уникален.', 'accounts.display_name': 'Отображаемое имя.', 'accounts.locale': 'Язык интерфейса и уведомлений.',
 'accounts.status': 'Аккаунт активен или заблокирован.', 'memberships.tenant_id': 'Центр, в котором действует роль.', 'memberships.role': 'Роль в центре.',
 'memberships.status': 'active или revoked (роль отозвана).', 'memberships.branch_id': 'Филиал; обязателен для admin и cashier, проверяется в сервисе (BR-038).',
 'otp_codes.phone': 'Телефон, на который отправлен код.', 'otp_codes.code_hash': 'Хеш кода (сам код не хранится).', 'otp_codes.expires_at': 'До какого момента код действует.',
 'otp_codes.attempts': 'Число попыток ввода.', 'otp_codes.requested_at': 'Когда код запрошен.',
 'login_attempts.login': 'Логин.', 'login_attempts.fail_count': 'Неудачных попыток подряд.', 'login_attempts.locked_until': 'До какого момента вход заблокирован.',
 # access_credentials
 'access_credentials.owner_kind': 'Чья учётка: сотрудника или ученика.', 'access_credentials.owner_id': 'id в staff или students, в зависимости от owner_kind (без FK).',
 'access_credentials.login': 'Логин, уникален на платформе.', 'access_credentials.password_hash': 'Хеш пароля (bcrypt).',
 'access_credentials.must_change': 'При входе нужно сменить пароль.', 'access_credentials.issued_at': 'Когда выданы данные для входа.',
 # telegram / connect
 'telegram_links.account_id': 'Аккаунт (один аккаунт — один чат).', 'telegram_links.chat_id': 'id чата Telegram, уникален.', 'telegram_links.linked_at': 'Когда привязан.',
 'connect_requests.center_name': 'Название будущего центра.', 'connect_requests.city': 'Город.', 'connect_requests.direction': 'Направление обучения.',
 'connect_requests.owner_name': 'Имя владельца.', 'connect_requests.phone': 'Телефон: одна заявка на рассмотрении на номер.', 'connect_requests.email': 'Email.',
 'connect_requests.comment': 'Комментарий заявителя.', 'connect_requests.center_id': 'Центр, созданный по заявке (без FK).',
 'connect_requests.decline_reason': 'Причина отклонения.', 'connect_requests.processed_at': 'Когда заявка рассмотрена.',
 # students
 'students.name': 'ФИО ученика.', 'students.phone': 'Телефон ученика.', 'students.status': 'Ученик активен или заблокирован.',
 'students.group_id': 'Основная группа ученика.', 'students.joined_at': 'Когда зачислен.', 'students.coin': 'Баллы ученика; кэш суммы remaining активных point_lots.',
 'students.account_id': 'Аккаунт для входа; NULL — профиль ребёнка без своего входа.', 'students.overpay_diram': 'Переплата ученика; на другие месяцы не распределяется.',
 'students.birth_date': 'Дата рождения; нужна для возрастного порога самостоятельного входа (BR-036).',
 # guardians
 'student_guardians.account_id': 'Аккаунт родителя или опекуна.', 'student_guardians.relation': 'Кем приходится ученику (мама, папа, опекун…).',
 'student_guardians.status': 'active или revoked (связь снята).',
 # staff
 'staff.name': 'ФИО сотрудника.', 'staff.role': 'Роль в центре.', 'staff.status': 'Работает или уволен.', 'staff.hired_at': 'Дата найма.', 'staff.dismissed_at': 'Дата увольнения.',
 # courses
 'courses.title': 'Название курса (уникально среди курсов платформы и отдельно у каждого центра).', 'courses.direction': 'Направление.',
 'courses.description': 'Описание курса.', 'courses.note': 'Служебная заметка.', 'courses.status': 'draft — черновик, published — в магазине, private — скрыт.',
 'courses.price_diram': 'Цена курса для центров.', 'courses.owner_center_id': 'Центр-владелец; NULL — курс платформы.', 'courses.lessons': 'Число уроков в программе.',
 'courses.tests': 'Число тестов в программе.', 'courses.buyers_other': 'Демо-счётчик покупателей вне системы.', 'courses.content': 'Программа курса: дерево модулей, уроков и материалов (JSONB).',
 'courses.content_seq': 'Счётчик id узлов программы.',
 'course_access.source': 'Откуда доступ: оплата счёта, списание с баланса или бонус.', 'course_access.invoice_id': 'Счёт, по которому выдан доступ (без FK).',
 'course_access.granted_at': 'Когда выдан доступ.', 'course_access.status': 'active или revoked.', 'course_access.revoked_at': 'Когда отозван.',
 'course_access.revoke_reason': 'Причина отзыва.', 'course_access.version_lessons': 'Число уроков курса на момент передачи (BR-015).', 'course_access.version_tests': 'Число тестов курса на момент передачи.',
 'course_requests.status': 'new → invoiced → fulfilled или rejected.', 'course_requests.invoice_id': 'Выставленный счёт (без FK).', 'course_requests.reason': 'Причина отклонения.',
 'course_requests.decided_at': 'Когда принято решение.',
 # catalog / nps
 'catalog_leads.group_id': 'Желаемая группа (необязательно).', 'catalog_leads.name': 'ФИО ученика.', 'catalog_leads.phone': 'Телефон родителя (E.164).',
 'catalog_leads.source': 'Источник заявки, по умолчанию catalog.', 'catalog_leads.status': 'Этап воронки.',
 'catalog_leads.parent_name': 'Имя родителя; при зачислении становится именем его аккаунта.',
 'nps_responses.rater_account_id': 'Кто оценил (ученик или родитель).', 'nps_responses.kind': 'monthly — ежемесячный опрос, trial — после пробного занятия.',
 'nps_responses.period': 'Для monthly — первое число месяца.', 'nps_responses.stars': 'Оценка 1–5.', 'nps_responses.comment': 'Комментарий к оценке.',
 'nps_responses.alert': 'Оценка 1–3 — сигнал директору.',
 # groups
 'groups.name': 'Название группы.', 'groups.course': 'Курс или предмет (текстом).',
 'groups.status': 'active или archived.', 'groups.days': 'Дни недели через запятую, 0–6, например "0,2,4".', 'groups.start_time': 'Время начала занятия (строкой).',
 'groups.duration_min': 'Длительность занятия, минуты.', 'groups.hw_points': 'Баллы за домашнее задание.', 'groups.visit_points': 'Баллы за посещение.',
 'groups.exam_day': 'День экзамена (по названию).', 'groups.exam_points': 'Баллы за экзамен.', 'groups.capacity': 'Вместимость группы.',
 'groups.starts_at': 'Дата старта курса.', 'groups.ends_at': 'Дата окончания курса.', 'groups.price_diram': 'Цена группы в месяц, база для начислений; 0 — цена не задана.',
 # lessons / attendance
 'lessons.date': 'Дата занятия.', 'lessons.start_time': 'Время начала.', 'lessons.duration_min': 'Длительность, минуты.',
 'lessons.status': 'planned — запланировано, conducted — проведено.', 'lessons.ad_hoc': 'Внеплановое занятие, создано вручную.', 'lessons.conducted_at': 'Когда отмечено проведённым.',
 'attendance.status': 'Присутствовал, опоздал, отсутствовал или уважительная причина.', 'attendance.late_min': 'Опоздание, минуты.',
 'attendance.grade': 'Оценка за занятие от 0 до шкалы центра; NULL — без оценки.', 'attendance.grade_scale': 'Шкала, по которой поставлена оценка: 5 или 100; NULL — оценки нет (BR-057).', 'attendance.tags': 'Метки преподавателя (строкой, по названию).', 'attendance.comment': 'Свой текст комментария преподавателя к отметке, до 500 знаков; родитель получает уведомление (BR-063).',


 'tests.title': 'Название теста.', 'tests.questions': 'Вопросы: [{text, options[], correct}].',
 'tests.opens_at': 'Дата открытия по Душанбе (BR-048); до неё тест ученикам не виден; NULL — сразу.',
 'tests.max_attempts': 'Число попыток: 1, 2, 3, 5 или 0 — без ограничений (BR-048).', 'tests.pass_pct': 'Проходной балл, %, для отметки «Сдал / Не сдал»; NULL — без него.',
 'tests.draw_count': 'Случайных вопросов на попытку (BR-066); NULL — все вопросы.', 'tests.source_course_id': 'Курс, из теста которого выдан тест (BR-066).',
 'tests.source_material_id': 'Материал-тест в программе курса, из которого выдан тест.',
 'test_attempts.test_id': 'Тест.', 'test_attempts.question_idx': 'Индексы вопросов теста в порядке показа в попытке.', 'test_attempts.answers': 'Ответы по вопросам попытки; NULL — попытка не сдана.',
 'test_attempts.score_pct': 'Результат попытки, %.', 'test_attempts.started_at': 'Начало попытки.', 'test_attempts.submitted_at': 'Сдача попытки; NULL — не завершена.',
 'test_submissions.test_id': 'Тест.', 'test_submissions.answers': 'Ответы ученика (JSONB).', 'test_submissions.score_pct': 'Результат, %.', 'test_submissions.graded_at': 'Когда проверено.',
 # files / notifications
 'files.kind': 'Назначение файла (по названию); homework — файл сдачи ДЗ учеником.', 'files.student_id': 'Ученик, загрузивший файл для сдачи ДЗ (BR-058); NULL — файл сотрудника центра.', 'files.content_type': 'MIME-тип.', 'files.size_bytes': 'Размер, байт.', 'files.name': 'Имя файла для подписи (без пути и управляющих символов, до 200 знаков); пустое — имя не передано.',
 'files.storage_key': 'Ключ объекта в хранилище, уникален.', 'files.status': 'pending — ожидает загрузки, uploaded — загружен.',
 'notifications.center_id': 'Центр-источник; NULL — уведомление платформы.', 'notifications.event_key': 'Ключ события для идемпотентности, уникален.',
 'notifications.channel': 'Канал доставки.', 'notifications.template_key': 'Шаблон сообщения.', 'notifications.lang': 'Язык сообщения.',
 'notifications.body': 'Готовый текст сообщения.', 'notifications.status': 'pending, sent или failed.', 'notifications.attempts': 'Попыток доставки.', 'notifications.sent_at': 'Когда доставлено.',
 # ledger / invoices
 'ledger.at': 'Время проводки.', 'ledger.type': 'topup — пополнение, charge — списание, storno — сторно.',
 'ledger.amount_diram': 'Сумма со знаком: пополнение +, списание −.', 'ledger.balance_after_diram': 'Баланс центра после проводки.',
 'ledger.invoice_id': 'Связанный счёт.', 'ledger.comment': 'Комментарий к проводке.',
 'invoices.id': 'Номер счёта INV-N (последовательность invoice_number_seq).', 'invoices.kind': 'За что счёт: продление, смена тарифа, курс, пробный период.',
 'invoices.purpose': 'Назначение платежа текстом.', 'invoices.amount_diram': 'Сумма счёта.', 'invoices.status': 'pending, paid, cancelled или trial.',
 'invoices.issued_at': 'Когда выставлен.', 'invoices.due_at': 'Срок оплаты.', 'invoices.paid_at': 'Когда оплачен.',
 'invoices.paid_via': 'Как оплачен: manual, balance или online.', 'invoices.method': 'Способ оплаты (по названию).',
 'invoices.channel': 'Канал: bank, cash, card, balance, online или promo.', 'invoices.reason': 'Причина отмены или ручного действия.',
 'invoices.reminded_at': 'Когда отправлено напоминание.', 'invoices.plan_from_id': 'Смена тарифа: прежний тариф.', 'invoices.plan_from_name': 'Название прежнего тарифа.',
 'invoices.plan_to_id': 'Смена тарифа: новый тариф.', 'invoices.plan_to_name': 'Название нового тарифа.',
 'invoices.plan_from_expires_at': 'Когда истекал прежний тариф.', 'invoices.deferred': 'Смена отложена до конца оплаченного периода.',
 'invoices.course_id': 'Курс для счёта вида course (без FK).', 'invoices.payment': 'Платёжные данные: только маска карты и id транзакции, без номеров и токенов.',
 'invoice_events.at': 'Время события.', 'invoice_events.type': 'Вид события.', 'invoice_events.text': 'Текст события для истории.',
 # payments
 'payments.purpose': 'Назначение платежа.', 'payments.amount_diram': 'Сумма до скидки.', 'payments.discount_coin': 'Сколько баллов списано в счёт скидки.',
 'payments.discount_diram': 'Скидка баллами в дирамах.', 'payments.final_diram': 'Итог к оплате.', 'payments.method': 'Наличные, POS, карта, перевод (p2p), эквайринг или баллы.',
 'payments.lessons': 'Сколько уроков оплачено.', 'payments.shift_id': 'Кассовая смена.', 'payments.status': 'paid или refunded.',
 'payments.refund_reason': 'Причина возврата.', 'payments.receipt_no': 'Номер чека (последовательность receipt_no_seq).', 'payments.cashier_name': 'Кассир.',
 'payments.refunded_at': 'Когда сделан возврат.', 'payments.recorded_by': 'Кто внёс платёж (uid без FK), для проверки самосверки.',
 'payments.reconciled_at': 'Когда платёж сверен.', 'payments.reconciled_by': 'Кто сверил (uid без FK).', 'payments.self_reconciled': 'Сверил тот же, кто внёс.',
 'payments.tx_no': 'Номер транзакции перевода; уникален в центре, если заполнен (BR-033).', 'payments.card_last4': 'Последние 4 цифры карты или кошелька.',
 'payments.paid_at': 'Дата перевода.', 'payments.charge_id': 'Начисление, которое гасит платёж.', 'payments.overpay_diram': 'Часть платежа, ушедшая в переплату (нужна для сторно).',
 # charges / balances / topups
 'charges.period': 'Месяц начисления (первое число).', 'charges.base_diram': 'Цена группы на момент создания.',
 'charges.total_diram': 'Сумма после ручных корректировок и скидок.', 'charges.paid_diram': 'Сколько погашено платежами.',
 'charges.source': 'monthly — ежемесячная задача, manual — вручную.', 'charges.discount_diram': 'Скидка (снимок); к оплате = база − скидки.',
 'lesson_balances.paid': 'Число оплаченных непроведённых уроков.',
 'topup_requests.amount_diram': 'Запрошенная сумма пополнения.', 'topup_requests.status': 'pending или resolved.',
 'topup_requests.resolved_by': 'Кто на платформе закрыл запрос.', 'topup_requests.resolved_at': 'Когда закрыт.',
 # discounts
 'discount_rules.name': 'Название правила.', 'discount_rules.kind': 'percent — процент, fixed — фиксированная сумма.',
 'discount_rules.percent': 'Процент скидки (1–100) для kind = percent.', 'discount_rules.amount_diram': 'Сумма скидки для kind = fixed.',
 'discount_rules.valid_until': 'Срок действия; NULL — бессрочно.', 'discount_rules.status': 'active или archived.',
 'discount_assignments.rule_id': 'Правило скидки.', 'discount_assignments.reason': 'Причина назначения, обязательна.',
 'discount_assignments.status': 'active или revoked.', 'discount_assignments.revoked_at': 'Когда снята.',
 # acquiring
 'acquiring_connections.conn_token': 'Публичный токен подключения в адресе вебхука.', 'acquiring_connections.secret_enc': 'Секрет подписи вебхука, зашифрованный AES-GCM.',
 'acquiring_connections.provider': 'Провайдер эквайринга.', 'acquiring_connections.active': 'Подключение действует.',
 'acquiring_unmatched.conn_token': 'Токен подключения, с которого пришло событие.', 'acquiring_unmatched.event_id': 'id события провайдера.',
 'acquiring_unmatched.amount_diram': 'Сумма платежа.', 'acquiring_unmatched.student_ref': 'Ссылка на ученика из платежа, по которой не нашлось совпадения.',
 'acquiring_unmatched.payload': 'Исходное тело события.', 'acquiring_unmatched.resolved': 'Разобрано вручную.',
 'idempotency_keys.endpoint': 'Эндпоинт операции.', 'idempotency_keys.key': 'Ключ из заголовка Idempotency-Key или id события.',
 'idempotency_keys.status_code': 'HTTP-код сохранённого ответа.', 'idempotency_keys.response': 'Сохранённый ответ.',
 # cash
 'cash_settings.center_id': 'Центр (одна строка на центр).', 'cash_settings.coin_rate': 'Сколько баллов равны 1 сомони.',
 'cash_settings.max_discount_pct': 'Максимальная доля оплаты баллами, %.', 'cash_settings.coin_ttl_days': 'Срок жизни новых лотов баллов, дни.',
 'cash_settings.large_reversal_somoni': 'Порог крупного сторно в сомони: от этой суммы поднимается сигнал security.alert; 0 — выключено.',
 'cash_shifts.cashier_name': 'Кассир.', 'cash_shifts.branch_id': 'Филиал кассира (BR-038); NULL — смена владельца на весь центр.', 'cash_shifts.opened_by': 'Аккаунт, открывший смену: одна открытая смена на кассира.', 'expenses.branch_id': 'Филиал расхода (BR-038); NULL — расход центра, виден только владельцу.', 'students.branch_id': 'Филиал ученика (BR-038): задаётся при создании администратором; NULL — виден только владельцу.', 'cash_shifts.opened_at': 'Открытие смены.', 'cash_shifts.closed_at': 'Закрытие смены.', 'cash_shifts.status': 'open или closed.',
 'expenses.category': 'Категория расхода.', 'expenses.amount_diram': 'Сумма расхода.', 'expenses.spent_on': 'Дата расхода.',
 'expenses.period': 'Для созданных из шаблона — первое число месяца.', 'expenses.recurring_id': 'Шаблон, из которого создан расход.',
 'expenses.status': 'active или reversed (сторнирован).', 'expenses.reversal_reason': 'Причина сторно.', 'expenses.reversed_at': 'Когда сторнирован.',
 'expenses.recorded_by': 'Кто внёс (uid без FK).',
 'recurring_expenses.category': 'Категория.', 'recurring_expenses.amount_diram': 'Сумма за месяц.', 'recurring_expenses.active': 'Шаблон действует.',
 'recurring_expenses.disabled_at': 'Когда отключён.',
 # assets
 'assets.name': 'Название предмета.', 'assets.category': 'Категория.', 'assets.status': 'available — на месте, issued — выдан.',
 'asset_issues.asset_id': 'Выданный предмет.', 'asset_issues.holder_kind': 'Кому выдан: ученику или сотруднику.',
 'asset_issues.holder_id': 'id в students или staff, в зависимости от holder_kind (без FK).', 'asset_issues.status': 'issued или returned.',
 'asset_issues.issued_at': 'Когда выдан.', 'asset_issues.returned_at': 'Когда возвращён.',
 # salary
 'salary_schemes.group_id': 'Группа; NULL — схема по умолчанию для преподавателя.', 'salary_schemes.type': 'fixed — за занятие, perhead — за присутствующего, revshare — процент.',
 'salary_schemes.rate_diram': 'fixed: ставка за занятие; perhead: за присутствующего ученика.', 'salary_schemes.percent': 'revshare: процент.',
 'salary_schemes.lesson_price_diram': 'revshare: цена урока на ученика.',
 'salary_accruals.amount_diram': 'Начислено за занятие.', 'salary_accruals.scheme_type': 'Тип схемы, по которой считали.', 'salary_accruals.detail': 'Расшифровка расчёта.',
 'salary_accruals.at': 'Когда начислено.',
 'salary_entries.kind': 'advance — аванс, fine — штраф, bonus — премия.', 'salary_entries.amount_diram': 'Сумма, всегда положительная.',
 'salary_entries.reason': 'Причина, обязательна.', 'salary_entries.period': 'Период ведомости (первое число месяца).',
 'salary_payouts.period': 'Период ведомости.', 'salary_payouts.amount_diram': 'Выплаченная сумма.', 'salary_payouts.paid_by': 'Кто отметил выплату.', 'salary_payouts.paid_at': 'Когда выплачено.',
 # coins
 'coin_rules.name': 'Название правила.', 'coin_rules.scope': 'Охват: весь центр, курс или группа.', 'coin_rules.threshold': 'Порог успеваемости, % (1–100).',
 'coin_rules.coin': 'Сколько баллов начислить.', 'coin_rules.active': 'Правило действует.',
 'coin_rule_grants.rule_id': 'Сработавшее правило.', 'coin_rule_grants.period': 'Период ГГГГ-ММ; не чаще одного начисления за период.',
 'coin_rule_grants.coin': 'Начислено баллов.', 'coin_rule_grants.granted_at': 'Когда начислено.',
 'rewards.name': 'Название поощрения.', 'rewards.category': 'Категория.', 'rewards.price': 'Цена в баллах.', 'rewards.status': 'active или archived.',
 'point_grants.amount': 'Сколько баллов выдано.', 'point_grants.reason': 'За что.', 'point_grants.at': 'Когда выдано.',
 'point_lots.amount': 'Баллов в лоте при начислении.', 'point_lots.remaining': 'Неизрасходованный остаток.', 'point_lots.granted_at': 'Когда начислен лот.',
 'point_lots.expires_at': 'Когда сгорает остаток; NULL — бессрочно.', 'point_lots.source': 'Откуда баллы.', 'point_lots.burned': 'Сколько сгорело по сроку (отличает сгоревшее от потраченного).',
 'group_point_budgets.group_id': 'Группа (один бюджет на группу).', 'group_point_budgets.period': 'Период бюджета: неделя или месяц.', 'group_point_budgets.amount': 'Баллов на период.',
 # audit
 'audit_log.at': 'Время события.', 'audit_log.ip': 'IP-адрес.', 'audit_log.device': 'Устройство или клиент.', 'audit_log.action': 'Действие.',
 'audit_log.entity_type': 'Тип изменённого объекта.', 'audit_log.entity_id': 'id объекта.', 'audit_log.entity_name': 'Название объекта для истории.',
 'audit_log.before': 'Состояние до изменения (JSONB).', 'audit_log.after': 'Состояние после изменения (JSONB).', 'audit_log.reason': 'Причина изменения.', 'audit_log.center_id': 'Центр записи (журнал центра, BR-060); входит в хеш-цепочку; NULL — событие платформы без центра.',
 'audit_log.prev_hash': 'Хеш предыдущей строки цепочки.', 'audit_log.hash': 'sha256(prev_hash || канонический payload) — защита от подделки.',
}

# Миграции 0047–0058.
TABLES['revoked_tokens'] = ('Отозванные refresh-токены (выход из системы): хранится только идентификатор jti, не сам токен. Записи после истечения срока удаляет воркер.', 'SYS-ACC-030')
TABLES['branches'] = ('Филиалы центра как самостоятельные записи: основной филиал, статус «действует» или «приостановлен» при выходе за лимит тарифа. Статус не зависит от публикации в каталоге.', 'CTR-ORG-010, BR-044')
COLS.update({
 'revoked_tokens.jti': 'Уникальный идентификатор отозванного токена (claim jti).',
 'revoked_tokens.revoked_at': 'Когда токен отозван (UTC).',
 'revoked_tokens.expires_at': 'Когда истекает срок токена; после него запись можно удалить.',
 'branches.is_main': 'Основной филиал центра; у центра не больше одного.',
 'branches.status': 'Состояние филиала: active — действует, suspended — приостановлен сверх лимита тарифа.',
 'branches.suspended_reason': 'Причина приостановки: plan_downgrade — переход на «Старт» при неоплате, plan_change — смена тарифа.',
 'branches.suspended_at': 'Когда филиал приостановлен; NULL — действует.',
 'branch_submissions.branch_id': 'Филиал, к которому относится заявка на публикацию.',
 'groups.branch_id': 'Филиал, в котором занимается группа.',

 'staff.suspended_reason': 'Причина приостановки сотрудника сверх лимита тарифа: plan_downgrade или plan_change.',
 'staff.suspended_at': 'Когда сотрудник приостановлен; NULL — не приостановлен.',
 'staff.account_id': 'Аккаунт сотрудника по телефону для входа в Web-приложение; NULL — не привязан.',
 'centers.downgraded_at': 'Когда центр автоматически переведён на тариф «Старт» при неоплате; NULL — не переводился.',
 'invoices.accept_suspension': 'При смене тарифа подтверждена приостановка сотрудников и филиалов сверх лимита.',
 'lessons.started_at': 'Когда преподаватель нажал «Начать урок»; фактическая длительность = conducted_at − started_at.', 'lessons.topic': 'Тема занятия: свободный текст до 200 символов или название урока программы курса; пустая — не указана; ученику и родителю видна после «Начать урок» (LRN-TCH-010, BR-059).', 'lessons.course_item_id': 'Урок программы курса группы (id в courses.content), из которого взята тема; NULL — свободный текст (BR-059).',
})

# Миграция 0059: деньги в сомони NUMERIC(14,2) (BR-027). Описание колонки *_somoni берётся из прежней *_diram,
# прежняя *_diram помечается как оставленная на переходный период.
_LEGACY = 'Прежняя колонка в дирамах (bigint); код её не читает и не пишет, удаляется отдельной миграцией. Актуальное значение — в {0}.'
for _k in [k for k in list(COLS) if k.endswith('_diram')]:
    _t, _c = _k.split('.', 1)
    _new = _c[:-len('_diram')] + '_somoni'
    COLS.setdefault(f'{_t}.{_new}', COLS[_k].replace(' в дирамах', '').rstrip('.') + '; сомони с точностью до дирама.')
    COLS[_k] = _LEGACY.format(_new)
for _c in [c for c in list(COMMON) if c.endswith('_diram')]:
    COMMON.setdefault(_c[:-len('_diram')] + '_somoni', 'Сумма в сомони с точностью до дирама.')
    COMMON[_c] = _LEGACY.format(_c[:-len('_diram')] + '_somoni')
COLS['cash_settings.large_reversal_somoni'] = 'Порог крупного сторно в сомони с точностью до дирама: от этой суммы поднимается сигнал security.alert; 0 — выключено.'
TABLES['support_sessions'] = ('Сессии режима поддержки: SuperAdmin входит в кабинет центра только при активной сессии (30 минут), только на чтение и без финансов центра. У каждой сессии причина входа.', 'PLT-CTR-050, BR-022')
COLS.update({'support_sessions.user_id': 'SuperAdmin (users.id), вошедший в режим поддержки.', 'support_sessions.expires_at': 'Окончание сессии: после него кабинет центра закрыт для этого входа.'})
TABLES['course_permissions'] = ('Разрешения преподавателям на курсы каталога центра: преподаватель видит в «Каталоге центра» и прикрепляет к своим группам только разрешённые курсы.', 'BR-043')
COLS.update({'courses.cover_file_id': 'Файл обложки в хранилище центра-владельца (files.id, ADR 0019); NULL — стандартная обложка по направлению. Через API не задаётся, его ставят демо-данные.', 'courses.owner_staff_id': 'Личный курс преподавателя (staff.id); NULL — курс платформы или каталога центра.', 'groups.course_id': 'Прикреплённый курс группы (BR-042); NULL — курс не прикреплён.', 'course_permissions.staff_id': 'Преподаватель центра, которому открыт курс.', 'course_permissions.granted_by': 'Кто выдал разрешение (users.id); NULL — сидер или неизвестно.'})
TABLES['homeworks'] = ('Домашние задания группы: режим онлайн-сдачи (срок обязателен, оценка) или отметки преподавателя («Сдал/Не сдал»); режим не меняется. Копия ДЗ из курса группы помечена источником.', 'LRN-TCH-050, BR-047')
TABLES['homework_submission_files'] = ('Файлы онлайн-сдачи ДЗ: до 3 файлов центра, загруженных самим учеником; пересдача заменяет набор.', 'LRN-TCH-050, BR-058')
COLS.update({'homework_submission_files.submission_id': 'Сдача.', 'homework_submission_files.file_id': 'Файл центра, загруженный учеником.', 'homework_submission_files.position': 'Порядок файла в сдаче (1–3).'})
TABLES['homework_submissions'] = ('Сдачи и проверка домашних заданий: строка появляется при первой сдаче или отметке, её отсутствие — «Не сдано». Пересдача до проверки заменяет ответ.', 'LRN-TCH-050, BR-047')
COLS.update({'homeworks.mode': 'online — сдача в Web-приложении до срока с оценкой; teacher_mark — сдача вживую, отметка «Сдал/Не сдал».', 'homeworks.deadline': 'Срок сдачи; обязателен для онлайн-сдачи, после него сдача помечается «после срока».', 'homeworks.accept_late': 'Принимать сдачу после срока с пометкой; false — сдача после срока отклоняется (BR-058).', 'homeworks.source_course_id': 'Курс, из которого скопировано задание (BR-042); NULL — задание преподавателя.', 'homeworks.source_material_id': 'Материал программы курса, из которого скопировано задание.', 'homework_submissions.status': 'submitted, late (после срока), reviewed (оценено), marked (отметка преподавателя).', 'homework_submissions.grade': 'Оценка онлайн-сдачи от 0 до шкалы центра (BR-057).', 'homework_submissions.grade_scale': 'Шкала, по которой поставлена оценка: 5 или 100; NULL — оценки нет (BR-057).', 'homework_submissions.passed': '«Сдал» или «Не сдал» для задания с отметкой преподавателя.'})
COLS.update({'homework_submissions.homework_id': 'Задание.', 'homework_submissions.text': 'Текст ответа ученика (онлайн-сдача).', 'homework_submissions.submitted_at': 'Время последней сдачи.', 'homework_submissions.comment': 'Комментарий преподавателя.', 'homework_submissions.reviewed_by_staff_id': 'Преподаватель, проверивший работу.', 'homework_submissions.reviewed_at': 'Время проверки или отметки.', 'homeworks.title': 'Название задания (2–200 символов).', 'homeworks.body': 'Описание задания.', 'homeworks.created_by_staff_id': 'Преподаватель, создавший задание (или прикрепивший курс при копировании).'})
COLS.update({'tests.is_exam': 'Пометка «Экзамен»: учитывается в достижениях отдельно (BR-052).', 'tests.deadline': 'Срок сдачи теста; после него сдача отклоняется. NULL — без срока.'})
TABLES['student_achievements'] = ('Достижения учеников по итогам месяца в группе: выдаёт только система (воркер) по журналу, тестам и ДЗ; при равенстве — всем лучшим. Уникальность делает повторный расчёт идемпотентным.', 'LRN-PRN-050, BR-052')
COLS.update({'student_achievements.kind': 'best_grade, best_tests, best_exams, no_absences или best_homework.', 'student_achievements.period': 'Месяц ГГГГ-ММ (Asia/Dushanbe).', 'student_achievements.value': 'Результат: средний балл, процент, доля сданных вовремя ДЗ или число отметок.'})
TABLES['ratings'] = ('Оценки проведённого занятия, курса группы и центра: один раз на объект от каждого родителя (за ребёнка) и ученика; 1–3 звезды — тревога директору.', 'LRN-PRN-040, BR-051')
COLS.update({'ratings.author_account_id': 'Аккаунт автора (родитель или ученик со своим входом).', 'ratings.author_role': 'parent или student.', 'ratings.student_id': 'Ученик, за которого или которым поставлена оценка.', 'ratings.object_kind': 'lesson, course или center.', 'ratings.object_id': 'Занятие, курс или центр.', 'ratings.stars': 'Оценка от 1 до 5.', 'ratings.comment': 'Необязательный комментарий (до 1000 символов).'})
TABLES['reward_orders'] = ('Заказы наград: баллы списаны лотами при оформлении (spends — из каких лотов и с каким сроком), выдача в центре или отмена с причиной и возвратом баллов лотами с исходным сроком.', 'CTR-CIN-020, BR-055')
COLS.update({'rewards.description': 'Описание награды (до 600 символов).', 'rewards.image_file_id': 'Картинка награды (файл центра).', 'rewards.remaining': 'Остаток единиц; NULL — без ограничения.', 'reward_orders.reward_id': 'Награда.', 'reward_orders.student_id': 'Ученик, за чьи баллы оформлен заказ.', 'reward_orders.points': 'Списано баллов (цена награды на момент обмена).', 'reward_orders.status': 'pending (ожидает выдачи), issued (выдан), cancelled (отменён).', 'reward_orders.spends': 'Списанные лоты: id, количество, срок — для возврата при отмене.', 'reward_orders.ordered_by_account_id': 'Аккаунт заказчика (родитель или ученик).', 'reward_orders.ordered_by_role': 'parent или student.', 'reward_orders.issued_by': 'Кто выдал (users.id).', 'reward_orders.issued_at': 'Время выдачи.', 'reward_orders.cancel_reason': 'Причина отмены (обязательна, не короче 5 символов).', 'reward_orders.cancelled_by': 'Кто отменил (users.id).', 'reward_orders.cancelled_at': 'Время отмены.'})
TABLES['transfer_requests'] = ('Заявки родителей о переводе: не платёж; подтверждение создаёт p2p-платёж «Принят» (payment_id), отклонение — с причиной. Номер транзакции уникален среди действующих заявок центра.', 'CTR-FIN-065, BR-053, BR-033')
COLS.update({'transfer_requests.student_id': 'Ребёнок.', 'transfer_requests.group_id': 'Группа начисления.', 'transfer_requests.period': 'Месяц начисления (первое число).', 'transfer_requests.amount_somoni': 'Сумма перевода, сомони.', 'transfer_requests.tx_no': 'Номер транзакции перевода (уникален в центре, BR-033).', 'transfer_requests.card_last4': 'Последние 4 цифры карты или кошелька (только маска).', 'transfer_requests.transferred_on': 'Дата перевода.', 'transfer_requests.screenshot_file_id': 'Скриншот перевода (файл центра), необязательно.', 'transfer_requests.status': 'pending, confirmed, rejected или withdrawn.', 'transfer_requests.reason': 'Причина отклонения (видит родитель).', 'transfer_requests.decided_by': 'Кто подтвердил или отклонил (users.id).', 'transfer_requests.decided_at': 'Время решения.', 'transfer_requests.payment_id': 'Платёж, созданный при подтверждении.', 'transfer_requests.parent_account_id': 'Аккаунт родителя, подавшего заявку.'})
TABLES['acquiring_intents'] = ('Намерения онлайн-оплаты начисления родителем: номер заказа у провайдера, сумма (остаток долга), статус; оплата по вебхуку создаёт платёж эквайринга с распределением на начисление.', 'CTR-FIN-060, INT-ACQ-010')
COLS.update({'acquiring_connections.payment_url': 'Страница оплаты провайдера (https); пусто — без страницы.', 'acquiring_connections.webhook_format': 'Пути полей JSON вебхука провайдера (eventId, orderRef, amount, status, paidValue, …).', 'acquiring_intents.connection_id': 'Подключение эквайринга центра.', 'acquiring_intents.charge_id': 'Начисление месяца, которое оплачивается.', 'acquiring_intents.student_id': 'Ребёнок.', 'acquiring_intents.payer_account_id': 'Аккаунт родителя-плательщика.', 'acquiring_intents.amount_somoni': 'Сумма к оплате — остаток долга на момент создания.', 'acquiring_intents.order_ref': 'Номер заказа у провайдера (уникален).', 'acquiring_intents.status': 'created, paid, failed или expired.', 'acquiring_intents.payment_id': 'Платёж эквайринга после оплаты.', 'acquiring_intents.paid_at': 'Время оплаты.'})
COLS.update({'acquiring_intents.expires_at': 'Срок жизни неоплаченного намерения (60 минут); после — «Истекло», поздняя оплата всё равно засчитывается.'})
TABLES['staff_payout_methods'] = ('Способ получения зарплаты преподавателем в центре: реквизиты зашифрованы (secretbox), снаружи — маска; полностью видит только владелец.', 'CTR-PAY-040, BR-054')
COLS.update({'staff_payout_methods.staff_id': 'Преподаватель.', 'staff_payout_methods.method': 'card, wallet, bank или cash.', 'staff_payout_methods.requisites_enc': 'Реквизиты, зашифрованные ключом сервера; NULL для наличных.', 'staff_payout_methods.requisites_mask': 'Последние 4 знака реквизитов.', 'staff_payout_methods.updated_at': 'Когда способ изменён.', 'salary_payouts.method': 'Способ выплаты: card, wallet, bank или cash.', 'salary_payouts.tx_no': 'Номер транзакции безналичной выплаты.', 'salary_payouts.receipt_note': 'Расписка о получении наличных.', 'salary_payouts.proof_file_id': 'Файл подтверждения выплаты (необязательно).'})
TABLES['lesson_stories'] = ('История урока: текст преподавателя о занятии, одна на занятие; пишется только в окне отметок, видна ученикам группы и их родителям.', 'LRN-TCH-060, BR-046, BR-050')
TABLES['lesson_story_reactions'] = ('Реакции на историю урока: одна на аккаунт, набор фиксирован.', 'LRN-TCH-060, Q-048')
COLS.update({'lesson_stories.lesson_id': 'Занятие (одна история на занятие).', 'lesson_stories.group_id': 'Группа занятия: кому видна история.', 'lesson_stories.teacher_id': 'Кто опубликовал или последним правил.', 'lesson_stories.text': 'Текст, 1–2000 знаков; фото и вложений нет (BR-050).', 'lesson_stories.updated_at': 'Последняя правка в окне отметок.', 'lesson_story_reactions.story_id': 'История.', 'lesson_story_reactions.account_id': 'Ученик со своим входом или родитель.', 'lesson_story_reactions.reaction': 'like, love, clap, smile или wow.'})
TABLES['account_files'] = ('Личные файлы аккаунта: аватар и фото ребёнка; вне квоты центра, загрузка по предподписанной ссылке.', 'SYS-ACC-050, BR-050')
TABLES['phone_change_requests'] = ('Запрос смены телефона: хэш кода, отправленного на новый номер; отдельно от кодов входа.', 'SYS-ACC-050, BR-025')
COLS.update({'account_files.account_id': 'Кто загрузил.', 'account_files.kind': 'avatar или child_photo.', 'account_files.student_id': 'Ребёнок (для child_photo).', 'account_files.content_type': 'image/jpeg, image/png или image/webp.', 'account_files.size_bytes': 'Размер, до 5 МБ.', 'account_files.storage_key': 'Ключ объекта в хранилище (префикс personal/).', 'account_files.status': 'pending до подтверждения загрузки, затем uploaded.', 'accounts.avatar_file_id': 'Аватар (account_files).', 'students.photo_file_id': 'Фото ребёнка от родителя; центру не отдаётся (BR-050).', 'students.profile_name': 'Имя ребёнка в профиле семьи; ФИО ведёт центр.', 'phone_change_requests.account_id': 'Аккаунт, меняющий номер.', 'phone_change_requests.new_phone': 'Новый номер (E.164).', 'phone_change_requests.code_hash': 'Хэш кода (bcrypt).', 'phone_change_requests.expires_at': 'Срок кода или окончание блокировки.', 'phone_change_requests.attempts': 'Неверных попыток.', 'phone_change_requests.requested_at': 'Когда отправлен код (частота запросов).'})
TABLES['dialogs'] = ('Личный диалог двух аккаунтов (account_a < account_b, один на пару); доступ только участникам.', 'LRN-CHT-010, BR-049')
TABLES['messages'] = ('Сообщение диалога: только текст; не попадает в логи, аудит и уведомления.', 'LRN-CHT-010, BR-049')
TABLES['dialog_reads'] = ('До какого сообщения участник прочитал диалог (счётчик непрочитанных).', 'LRN-CHT-010')
COLS.update({'dialogs.account_a': 'Участник с меньшим id.', 'dialogs.account_b': 'Участник с большим id.', 'dialogs.last_message_at': 'Время последнего сообщения (порядок списка; NULL — сообщений нет).', 'messages.dialog_id': 'Диалог.', 'messages.sender_account_id': 'Отправитель.', 'messages.text': 'Текст, 1–4000 знаков.', 'dialog_reads.dialog_id': 'Диалог.', 'dialog_reads.account_id': 'Участник.', 'dialog_reads.last_read_message_id': 'Последнее прочитанное сообщение.'})
TABLES['staff_invites'] = ('Приглашение в штат существующего аккаунта: резервирует место по лимиту, 7 дней на ответ; сотрудник и членство создаются при принятии.', 'BR-041, SYS-ACC-040, BR-023')
COLS.update({'staff_invites.account_id': 'Приглашённый аккаунт.', 'staff_invites.role': 'teacher, admin или cashier.', 'staff_invites.branch_id': 'Филиал (обязателен для admin и cashier, BR-038).', 'staff_invites.status': 'invited, accepted, declined, revoked или expired.', 'staff_invites.invited_by': 'Кто пригласил.', 'staff_invites.invited_at': 'Когда отправлено.', 'staff_invites.expires_at': 'Срок ответа (7 дней).', 'staff_invites.responded_at': 'Когда закрыто.', 'staff_invites.staff_id': 'Сотрудник, созданный при принятии.'})
TABLES['rooms'] = ('Аудитория филиала: вместимость, архив; занятость проверяется по группам.', 'CTR-SCH-010, BR-024')
TABLES['schedule_exceptions'] = ('Исключение расписания: каникулы или праздник (центр или филиал), перенос занятия группы, замена преподавателя на период.', 'CTR-SCH-010, CTR-SCH-020')
COLS.update({'rooms.branch_id': 'Филиал аудитории.', 'rooms.name': 'Название, уникально в филиале без учёта регистра.', 'rooms.capacity': 'Вместимость (1..500).', 'rooms.status': 'active или archived.', 'groups.room_id': 'Аудитория группы (филиал группы).', 'schedule_exceptions.kind': 'holiday, move или substitute.', 'schedule_exceptions.branch_id': 'Филиал каникул (null — весь центр).', 'schedule_exceptions.group_id': 'Группа переноса или замены.', 'schedule_exceptions.date': 'Начало периода или исходный день переноса.', 'schedule_exceptions.date_to': 'Конец периода (у переноса равен date).', 'schedule_exceptions.new_date': 'Новый день переноса.', 'schedule_exceptions.new_start_time': 'Новое время начала (ЧЧ:ММ).', 'schedule_exceptions.substitute_teacher_id': 'Преподаватель замены.', 'schedule_exceptions.reason': 'Причина (до 200 символов).', 'schedule_exceptions.created_by': 'Кто создал.'})
COLS.update({'catalog_leads.trial_date': 'Дата пробного урока.', 'catalog_leads.lost_reason': 'Причина отказа.', 'catalog_leads.account_id': 'Аккаунт родителя (заявка из Web-приложения).', 'catalog_leads.student_id': 'Ученик, созданный при зачислении.', 'catalog_leads.requests': 'Обращений, объединённых в заявку (BR-056).'})

# 2.28: содержимое и видимость материалов курса (LRN-TCH-030, BR-065)
TABLES['material_visibility'] = ('Видимость материала курса в группе: «Черновик» или «Опубликован», дата открытия; нет строки — опубликован без даты.', 'LRN-TCH-030, BR-065')
COLS.update({'material_visibility.course_id': 'Курс, к программе которого относится материал.', 'material_visibility.material_id': 'Id материала в программе курса (уникален внутри курса).', 'material_visibility.status': 'published — ученики группы видят; draft — скрыт.', 'material_visibility.open_at': 'Дата открытия для учеников (Asia/Dushanbe); NULL — сразу.', 'material_visibility.updated_by': 'Преподаватель, изменивший видимость.'})
TABLES['material_views'] = ('Первое открытие материала курса учеником; запись не меняется.', 'LRN-TCH-030, BR-065')
COLS.update({'material_views.opened_at': 'Когда ученик впервые открыл материал.'})
TABLES['material_reminders'] = ('Напоминания «открой материал»: по материалу группы не чаще раза в сутки.', 'LRN-TCH-030, BR-065')
COLS.update({'material_reminders.day': 'День отправки (Asia/Dushanbe).', 'material_reminders.sent': 'Сколько ученикам отправлено.', 'material_reminders.staff_id': 'Преподаватель, отправивший напоминание.'})
COLS.update({'files.staff_id': 'Преподаватель, загрузивший файл материала курса (BR-065); NULL — не он.'})
COLS.update({'material_views.material_id': 'Id материала в программе курса.', 'material_reminders.material_id': 'Id материала в программе курса.'})
