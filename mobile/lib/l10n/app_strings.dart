import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../core/grading/quiz_grader.dart';
import '../core/grading/quiz_models.dart';
import '../data/models/material_models.dart';

/// Языки интерфейса платформы «Линия» (SYS-I18-010).
enum AppLocale {
  ru('ru', 'Русский'),
  tg('tg', 'Тоҷикӣ'),
  en('en', 'English');

  const AppLocale(this.code, this.label);
  final String code;
  final String label;
}

/// Словарь UI-строк RU / TJ / EN для всех экранов мобильного приложения.
class AppStrings {
  AppStrings(this.locale);

  final AppLocale locale;

  bool get isTg => locale == AppLocale.tg;
  bool get isEn => locale == AppLocale.en;

  String tr(String ru, String tg, [String? en]) {
    if (locale == AppLocale.tg) return tg;
    if (locale == AppLocale.en) return en ?? ru;
    return ru;
  }

  String tr3(String ru, String tg, String en) {
    switch (locale) {
      case AppLocale.ru:
        return ru;
      case AppLocale.tg:
        return tg;
      case AppLocale.en:
        return en;
    }
  }

  String formatDate(DateTime dt) => DateFormat('dd.MM.yyyy').format(dt);
  String formatDateTime(DateTime dt) => DateFormat('dd.MM.yyyy HH:mm').format(dt);

  // Общие
  String get appName => tr3('Линия', 'Хати таълим', 'Liniya');
  String get appSubtitle => tr3(
      'Платформа для учебных центров',
      'Платформа барои марказҳои таълимӣ',
      'Platform for learning centers');
  String get somoniShort => tr3('с.', 'с.', 'TJS');
  String get cancel => tr3('Отмена', 'Бекор кардан', 'Cancel');
  String get save => tr3('Сохранить', 'Сабт кардан', 'Save');
  String get close => tr3('Закрыть', 'Пӯшидан', 'Close');
  String get retry => tr3('Повторить', 'Такрор кардан', 'Retry');
  String get loading => tr3('Загрузка...', 'Боркунӣ...', 'Loading...');
  String get all => tr3('Все', 'Ҳама', 'All');
  String get unreadOnly => tr3('Непрочитанные', 'Хонданашуда', 'Unread');
  String get searchHint => tr3('Поиск...', 'Ҷустуҷӯ...', 'Search...');
  String get unsavedChangesTitle =>
      tr3('Несохранённые изменения', 'Тағйироти сабтнашуда', 'Unsaved changes');
  String get unsavedChangesBody => tr3(
      'Вы изменили данные, но не сохранили их. Выйти без сохранения?',
      'Шумо маълумотро тағйир додед, вале сабт накардед. Бе сабт бароед?',
      'You made changes without saving. Exit anyway?');
  String get discardAndExit =>
      tr3('Выйти без сохранения', 'Бе сабт баромадан', 'Discard & exit');
  String get stay => tr3('Остаться', 'Монед', 'Stay');

  // Авторизация (SYS-ACC-030, SYS-ACC-010)
  String get loginTitle =>
      tr3('Вход в «Линию»', 'Воридшавӣ ба «Линия»', 'Sign in to Liniya');
  String get otpTab => tr3('По SMS-коду', 'Бо рамзи SMS', 'SMS Code');
  String get passwordTab =>
      tr3('Логин и пароль', 'Логин ва рамз', 'Login & Password');
  String get phoneLabel =>
      tr3('Номер телефона', 'Рақами телефон', 'Phone number');
  String get phoneHint => '+992 90 123 45 67';
  String get sendCode =>
      tr3('Получить SMS-код', 'Гирифтани рамзи SMS', 'Get SMS code');
  String get resendCode =>
      tr3('Отправить код снова', 'Рамзро дубора фиристодан', 'Resend code');
  String get otpCodeLabel => tr3('Код из SMS', 'Рамз аз SMS', 'SMS code');
  String get verifyCode =>
      tr3('Войти по коду', 'Ворид шудан бо рамз', 'Verify & sign in');
  String get changePhone =>
      tr3('Изменить номер', 'Иваз кардани рақам', 'Change phone');
  String get loginLabel => tr3('Логин', 'Логин', 'Login');
  String get passwordLabel => tr3('Пароль', 'Рамз', 'Password');
  String get signIn => tr3('Войти', 'Ворид шудан', 'Sign in');
  String get changePassword =>
      tr3('Сменить пароль', 'Иваз кардани рамз', 'Change password');
  String get currentPassword =>
      tr3('Текущий пароль', 'Рамзи ҷорӣ', 'Current password');
  String get newPassword => tr3('Новый пароль', 'Рамзи нав', 'New password');
  String get confirmPassword =>
      tr3('Повторите пароль', 'Рамзро такрор кунед', 'Confirm password');
  String get browseCatalogGuest => tr3('Найти учебный центр на карте',
      'Ҷустуҷӯи марказ дар харита', 'Find center on map');
  String get demoBannerTitle => tr3('Демо-режим (без сервера)',
      'Реҷаи намоишӣ (бе сервер)', 'Demo mode (offline)');
  String get demoTeacherHint => tr3(
      'Преподаватель: +992 90 555 01 01 · код 1234',
      'Омӯзгор: +992 90 555 01 01 · рамз 1234',
      'Demo: +992 90 555 01 01 · code 1234');
  String get fillDemo => tr3('Подставить', 'Ворид кардан', 'Fill demo');

  // Выбор членства (BR-035, BR-040)
  String get selectMembershipTitle => tr3(
      'Выберите центр и роль',
      'Марказ ва нақшро интихоб кунед',
      'Select center & role');
  String get selectMembershipSubtitle => tr3(
      'Ваш аккаунт привязан к нескольким ролям. Переключиться можно в любой момент.',
      'Ҳисоби шумо ба якчанд нақш пайваст аст. Ҳар вақт иваз кардан мумкин аст.',
      'Your account has multiple roles. You can switch anytime.');
  String get noMemberships => tr3(
      'К этому номеру пока не привязан ни один учебный центр.',
      'Ба ин рақам ҳоло ягон маркази таълимӣ пайваст нест.',
      'No learning centers linked to this phone yet.');

  // Вкладки преподавателя
  String get tabToday => tr3('Сегодня', 'Имрӯз', 'Today');
  String get tabGroups => tr3('Группы', 'Гурӯҳҳо', 'Groups');
  String get tabTests => tr3('Тесты', 'Санҷишҳо', 'Tests');
  String get tabSalary => tr3('Зарплата', 'Маош', 'Salary');
  String get tabProfile => tr3('Профиль', 'Профил', 'Profile');

  // Сегодня
  String get todayLessons => tr3('Занятия', 'Дарсҳо', 'Lessons');
  String get noLessonsToday => tr3('На выбранный период занятий нет',
      'Барои ин давра дарс нест', 'No lessons in selected range');
  String get openJournal =>
      tr3('Открыть журнал', 'Кушодани журнал', 'Open journal');
  String get adHocLesson =>
      tr3('Внеплановый урок', 'Дарси ғайринақшавӣ', 'Ad-hoc lesson');

  // Статусы урока и посещаемости (LRN-TCH-020)
  String get statusPlanned =>
      tr3('Запланирован', 'Банақшагирифта', 'Planned');
  String get statusConducted =>
      tr3('Проведён', 'Гузаронида шуд', 'Conducted');
  String get attPresent => tr3('Был', 'Ҳозир', 'Present');
  String get attLate => tr3('Опоздал', 'Дер монд', 'Late');
  String get attAbsent => tr3('Не был', 'Ғоиб', 'Absent');
  String get attExcused => tr3('Уважит.', 'Узрнок', 'Excused');
  String get saveAttendance =>
      tr3('Сохранить отметки', 'Сабти қайдҳо', 'Save marks');
  String get conductLesson =>
      tr3('Провести занятие', 'Гузаронидани дарс', 'Complete lesson');
  String get conductConfirmTitle => tr3(
      'Завершить и провести урок?',
      'Дарсро анҷом ва сабт кунем?',
      'Complete and finalize lesson?');
  String get conductConfirmText => tr3(
      'После перевода в статус «Проведён» система начислит вознаграждение за занятие и отправит сводку родителям и центру.',
      'Пас аз мақоми «Гузаронида шуд» система маоши дарсро ҳисоб мекунад ва хабарро ба волидон ва марказ мефиристад.',
      'After finalizing, teacher pay is accrued and attendance summary is sent to parents and center.');
  String get grantPoints => tr3('Баллы', 'Холҳо', 'Points');
  String get grantPointsTitle =>
      tr3('Начислить бонусные баллы', 'Додани холҳои бонусӣ', 'Award bonus points');
  String get pointsAmount =>
      tr3('Количество баллов', 'Миқдори холҳо', 'Points amount');
  String get pointsReason => tr3('Причина (мин. 5 символов)',
      'Сабаб (кам. 5 аломат)', 'Reason (min 5 chars)');
  // Ошибки API, офлайн-очередь (повтор записей преподавателя при появлении сети)
  String get featureNotAvailable => tr3(
      'Функция в разработке на сервере. Пока доступна только в демо-режиме.',
      'Ин функсия дар сервер дар ҳоли таҳия аст. Ҳоло танҳо дар реҷаи демо дастрас аст.',
      'This feature is still under development on the server. Demo mode only for now.');
  String get requestIdLabel =>
      tr3('Код обращения', 'Рамзи муроҷиат', 'Request ID');
  String get queuedOffline => tr3(
      'Нет связи: сохранено в очереди, отправим автоматически',
      'Пайваст нест: дар навбат монд, худкор мефиристем',
      'Offline: saved to the queue, will be sent automatically');
  String get queuedPointsOffline => tr3(
      'Нет связи: начисление в очереди, отправим автоматически',
      'Пайваст нест: холдиҳӣ дар навбат аст, худкор мефиристем',
      'Offline: points award queued, will be sent automatically');
  String pendingOpsLabel(int n) => tr3('В очереди: $n', 'Дар навбат: $n', 'Queued: $n');
  String get pendingOpsTooltip => tr3(
      'Ожидают отправки. Нажмите, чтобы отправить сейчас',
      'Интизори фиристодан. Барои фиристодани ҳозира пахш кунед',
      'Waiting to be sent. Tap to send now');
  String get gradeLabel => tr3('Оценка', 'Баҳо', 'Grade');
  String get commentTagLabel =>
      tr3('Тег / комментарий', 'Тег / шарҳ', 'Tag / comment');

  // Группы и материалы (LRN-TCH-030, LRN-TCH-040)
  String get groupsTitle => tr3('Мои группы', 'Гурӯҳҳои ман', 'My groups');
  String get groupStudents =>
      tr3('Ученики группы', 'Донишҷӯёни гурӯҳ', 'Group students');
  String get privacyHint => tr3(
      'Телефоны родителей и долги скрыты по правилам роли (BR-022 / LRN-TCH-040)',
      'Телефонҳои волидон ва қарзҳо тибқи қоида пинҳон карда шудаанд',
      'Parent phones and debts are hidden by role policy (BR-022)');
  String get budgetLabel => tr3('Бюджет баллов', 'Буҷети холҳо', 'Points budget');
  String get materialsTitle =>
      tr3('Материалы урока', 'Маводи дарс', 'Lesson materials');
  String get attachMaterial =>
      tr3('Добавить материал', 'Иловаи мавод', 'Add material');

  // Тесты (LRN-TCH-030)
  String get testsTitle =>
      tr3('Тесты и автопроверка', 'Санҷишҳо ва худсанҷӣ', 'Tests & Quizzes');
  String get createTest => tr3('Создать тест', 'Сохтани санҷиш', 'Create test');
  String get testTitleField =>
      tr3('Название теста', 'Номи санҷиш', 'Test title');
  String get questionsLabel => tr3('Вопросы', 'Саволҳо', 'Questions');
  String get addQuestion =>
      tr3('Добавить вопрос', 'Иловаи савол', 'Add question');

  // Зарплата (CTR-PAY-010)
  String get salaryTitle =>
      tr3('Моя ведомость', 'Варақаи маош', 'My payroll');
  String get salarySchemes =>
      tr3('Схемы расчёта', 'Нақшаҳои ҳисоб', 'Pay schemes');
  String get salaryAccruals =>
      tr3('Начисления за уроки', 'Ҳисобкунии дарсҳо', 'Lesson accruals');
  String get totalEarned =>
      tr3('Начислено за период', 'Ҳисобшуда дар давра', 'Total earned');

  // Профиль и безопасность (NFR-CLI-020, SYS-ACC-030)
  String get profileTitle => tr3('Профиль', 'Профил', 'Profile');
  String get switchRole =>
      tr3('Сменить центр / роль', 'Иваз кардани марказ / нақш', 'Switch center / role');
  String get switchTeacherCenter => tr3('Сменить центр (преподавание)',
      'Иваз кардани марказ (таълим)', 'Switch teaching center');
  String get back => tr3('Назад', 'Бозгашт', 'Back');
  String get languageLabel =>
      tr3('Язык интерфейса', 'Забони интерфейс', 'Language');
  String get themeLabel =>
      tr3('Тема оформления', 'Мавзӯи намуди зоҳирӣ', 'Theme');
  String get themeSystem => tr3('Системная', 'Системавӣ', 'System');
  String get themeLight => tr3('Светлая', 'Равшан', 'Light');
  String get themeDark => tr3('Тёмная', 'Торик', 'Dark');
  String get activeSessionsTitle =>
      tr3('Активные сеансы', 'Сеансҳои фаъол', 'Active sessions');
  String get revokeOtherSessions => tr3('Завершить другие сеансы',
      'Пӯшидани дигар сеансҳо', 'Sign out other sessions');
  String get dataModeLabel =>
      tr3('Источник данных', 'Манбаи маълумот', 'Data source');
  String get logout =>
      tr3('Выйти из аккаунта', 'Баромадан аз ҳисоб', 'Log out');

  // Уведомления, Ученик, Родитель, Каталог, NPS, Админ
  String get notificationsTitle =>
      tr3('Уведомления', 'Огоҳиномаҳо', 'Notifications');
  String get markAllRead =>
      tr3('Прочитать все', 'Ҳамаро хондан', 'Mark all read');
  String get lessonTopicLabel =>
      tr3('Тема занятия', 'Мавзӯи дарс', 'Lesson topic');
  String get lessonHomeworkLabel =>
      tr3('Домашнее задание', 'Вазифаи хонагӣ', 'Homework');
  String get startTestPreview =>
      tr3('Пройти тест', 'Гузаштани санҷиш', 'Take test');
  String get tabHome => tr3('Главная', 'Асосӣ', 'Home');
  String get tabMaterials => tr3('Материалы', 'Маводҳо', 'Materials');
  String get tabRewards => tr3('Награды', 'Мукофотҳо', 'Rewards');
  String get tabChildren => tr3('Дети', 'Фарзандон', 'Children');
  String get tabPayments => tr3('Оплаты', 'Пардохтҳо', 'Payments');
  String get tabCatalog => tr3('Каталог', 'Феҳрист', 'Catalog');
  String get payNow => tr3('Оплатить', 'Пардохт кардан', 'Pay now');
  String get receiptsTab => tr3('Квитанции', 'Расидҳо', 'Receipts');
  String get invoicesTab => tr3('Счета', 'Ҳисобҳо', 'Invoices');
  String get catalogTitle =>
      tr3('Каталог центров на карте', 'Марказҳо дар харита', 'Centers map');
  String get bookTrial =>
      tr3('Запись на пробный урок', 'Номнавис ба дарси санҷишӣ', 'Book trial');
  String get rateLessonTitle =>
      tr3('Оцените занятие', 'Ба дарс баҳо диҳед', 'Rate the lesson');
  String get addShadowChild => tr3('Добавить ребёнка (без телефона)',
      'Иловаи фарзанд (бе телефон)', 'Add child (no phone)');
  String get warnAbsence =>
      tr3('Предупредить о пропуске', 'Огоҳӣ дар бораи ғоибӣ', 'Report absence');
  String get tabDashboard => tr3('Дашборд', 'Панел', 'Dashboard');
  String get tabAlerts => tr3('Сигналы', 'Огоҳиҳо', 'Alerts');
  String get tabChats => tr3('Чаты', 'Чатҳо', 'Chats');
  String get classStoryTitle =>
      tr3('История урока', 'Қиссаи дарс', 'Class Story');
  String get homeworkCheckTitle =>
      tr3('Проверка ДЗ', 'Санҷиши вазифа', 'HW Review');
  String get qrPassTitle => tr3('QR-пропуск', 'Рамзи QR', 'QR Pass');
  String get chatWithCenter =>
      tr3('Чат с центром', 'Чат бо марказ', 'Center chat');


  // --- Преподаватель: центры, группы всех центров, зарплата (история/прогноз/договорённости), курсы ---
  String get workplacesTitle =>
      tr3('Где я работаю', 'Ман дар куҷо кор мекунам', 'Where I work');
  String get workplacesEmpty => tr3(
      'Вы пока не привязаны ни к одному центру как преподаватель.',
      'Шумо ҳоло ба ягон марказ ҳамчун омӯзгор пайваст нестед.',
      'You are not linked to any center as a teacher yet.');
  String workplacesCount(int n) => tr3(
      'Центров: $n', 'Шумораи марказҳо: $n', 'Centers: $n');
  String get workplaceCurrent =>
      tr3('Текущий центр', 'Маркази ҷорӣ', 'Current center');
  /// «3 учебных центра» для карточки роли: роль показывается один раз, центры считаются.
  String roleCentersCount(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    final ru = (mod10 == 1 && mod100 != 11)
        ? 'учебный центр'
        : ((mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14))
            ? 'учебных центра'
            : 'учебных центров');
    return tr3(
      '$n $ru',
      '$n маркази таълимӣ',
      n == 1 ? '1 learning center' : '$n learning centers',
    );
  }

  String get chooseCenterTitle => tr3('Выберите учебный центр',
      'Маркази таълимиро интихоб кунед', 'Choose a learning center');
  String get switchToCenterAction => tr3('Переключиться на этот центр',
      'Ба ин марказ гузаштан', 'Switch to this center');
  String centerSwitchedTo(String name) => tr3('Активный центр: $name',
      'Маркази фаъол: $name', 'Active center: $name');
  String get workplaceBranches => tr3('Филиалы', 'Филиалҳо', 'Branches');
  String get workplaceNoBranches => tr3('Филиалы не добавлены',
      'Филиалҳо илова нашудаанд', 'No branches added');
  String get switchCenterTitle =>
      tr3('Другой центр', 'Маркази дигар', 'Another center');
  String switchCenterBody(String center) => tr3(
      'Группа относится к центру «$center». Чтобы открыть её, нужно переключиться в этот центр.',
      'Гурӯҳ ба маркази «$center» тааллуқ дорад. Барои кушодан ба ин марказ гузаред.',
      'This group belongs to “$center”. Switch to that center to open it.');
  String get switchCenterAction =>
      tr3('Переключиться', 'Гузаштан', 'Switch');
  String get allGroupsTitle =>
      tr3('Мои группы · все центры', 'Гурӯҳҳои ман · ҳамаи марказҳо',
          'My groups · all centers');
  String get allGroupsEntry =>
      tr3('Группы всех центров', 'Гурӯҳҳои ҳамаи марказҳо', 'Groups of all centers');
  String get groupsSearchHint => tr3('Поиск по группе или курсу',
      'Ҷустуҷӯ аз рӯи гурӯҳ ё курс', 'Search by group or course');
  String get allCentersChip => tr3('Все центры', 'Ҳамаи марказҳо', 'All centers');
  String get allBranchesChip =>
      tr3('Все филиалы', 'Ҳамаи филиалҳо', 'All branches');
  String groupsTotal(int n) =>
      tr3('Групп: $n', 'Гурӯҳҳо: $n', 'Groups: $n');
  String get groupsNotFound =>
      tr3('Группы не найдены', 'Гурӯҳ ёфт нашуд', 'No groups found');
  String get groupsNotFoundHint => tr3(
      'Измените фильтры или запрос.',
      'Филтр ё ҷустуҷӯро тағйир диҳед.',
      'Change filters or search.');
  String groupsCenterFailed(String center) => tr3(
      'Не удалось загрузить группы: $center',
      'Гурӯҳҳои $center бор нашуданд',
      'Could not load groups: $center');
  String get studentsShort => tr3('уч.', 'хонанда', 'stud.');
  String get substitutionBadge => tr3('Замена', 'Ивазкунӣ', 'Substitution');

  String get salaryMonthTitle =>
      tr3('Этот месяц', 'Ин моҳ', 'This month');
  String get salaryMonthSubtitle => tr3(
      'Начислено и оценка до конца месяца',
      'Ҳисобшуда ва ҳисоби тахминӣ то охири моҳ',
      'Accrued and estimate until month end');
  String get salaryHistoryTitle =>
      tr3('История выплат', 'Таърихи пардохтҳо', 'Payout history');
  String get salaryHistorySubtitle => tr3(
      'Начислено и выплачено по месяцам, расшифровка по урокам',
      'Ҳисобшуда ва пардохтшуда аз рӯи моҳ, тафсил аз рӯи дарсҳо',
      'Accrued and paid by month, lesson breakdown');
  String get salaryAgreementsTitle =>
      tr3('Схема выплат', 'Нақшаи пардохт', 'Pay scheme');
  String get salaryAgreementsSubtitle => tr3(
      'Ставки по центрам и курсам',
      'Меъёрҳо аз рӯи марказ ва курс',
      'Rates by center and course');
  String get salaryAgreementsHint => tr3(
      'Условия закреплены за курсом центра. Группа наследует их; для филиала или группы могут действовать свои условия.',
      'Шартҳо ба курси марказ вобастаанд. Гурӯҳ онҳоро мегирад; барои филиал ё гурӯҳ шартҳои алоҳида метавонанд бошанд.',
      'Terms are tied to the center course. Groups inherit them; a branch or a group may have its own terms.');
  String get salaryNoAgreements => tr3('Схема выплат не назначена',
      'Нақшаи пардохт таъин нашудааст', 'No pay scheme yet');
  String get salaryNoAgreementsHint => tr3(
      'Учебный центр ещё не назначил схему выплат.',
      'Маркази таълимӣ ҳоло нақшаи пардохтро таъин накардааст.',
      'The learning center has not assigned a pay scheme yet.');
  String rateFixed(String amount) => tr3('Фикс за занятие · $amount',
      'Собит барои дарс · $amount', 'Fixed per lesson · $amount');
  String ratePerHead(String amount) => tr3('$amount за ученика',
      '$amount барои як хонанда', '$amount per student');
  String rateRevShare(int percent, String price) => tr3(
      '$percent% от стоимости урока $price',
      '$percent% аз нархи дарс $price',
      '$percent% of lesson price $price');

  List<String> get _monthsShort => switch (locale) {
        AppLocale.ru => const ['янв', 'фев', 'мар', 'апр', 'май', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'],
        AppLocale.tg => const ['янв', 'фев', 'мар', 'апр', 'май', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'],
        AppLocale.en => const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
      };
  List<String> get _monthsLong => switch (locale) {
        AppLocale.ru => const ['Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'],
        AppLocale.tg => const ['Январ', 'Феврал', 'Март', 'Апрел', 'Май', 'Июн', 'Июл', 'Август', 'Сентябр', 'Октябр', 'Ноябр', 'Декабр'],
        AppLocale.en => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
      };
  String monthShort(int month) => _monthsShort[(month - 1).clamp(0, 11)];
  String monthLong(int month) => _monthsLong[(month - 1).clamp(0, 11)];
  String lessonsCount(int n) =>
      tr3('$n занятий', '$n дарс', '$n lessons');
  String historyCentersFailed(int n) => tr3(
      'Не удалось загрузить центров: $n. Итоги неполные.',
      'Марказҳои бор нашуда: $n. Ҷамъбаст нопурра аст.',
      'Centers failed to load: $n. Totals are incomplete.');
  String get historyEmptyMonth =>
      tr3('Начислений нет', 'Ҳисобкунӣ нест', 'No accruals');
  String get historyEmptyMonthHint => tr3(
      'За этот месяц проведённых занятий с начислением нет.',
      'Дар ин моҳ дарси ҳисобшуда нест.',
      'No paid lessons were conducted this month.');
  String get historyBreakdownHint => tr3(
      'Суммы по центрам считаются отдельно; внутри — по курсам и филиалам.',
      'Маблағҳо аз рӯи марказ ҷудо ҳисоб мешаванд; дар дохил — аз рӯи курс ва филиал.',
      'Totals are per center; inside — by course and branch.');
  String get courseNotSpecified =>
      tr3('Курс не указан', 'Курс нишон дода нашудааст', 'Course not specified');
  String get branchNotSpecified => tr3('Филиал не указан',
      'Филиал нишон дода нашудааст', 'Branch not specified');
  String get monthAccrued =>
      tr3('Начислено', 'Ҳисобшуда', 'Accrued');
  String monthConductedLessons(int n) => tr3(
      'Проведено занятий: $n', 'Дарсҳои гузаронидашуда: $n', 'Conducted lessons: $n');
  String get monthPlannedEstimate => tr3('План (оценка)',
      'Нақша (тахминӣ)', 'Planned (estimate)');
  String monthPlannedLessons(int n) => tr3(
      'Запланировано занятий: $n', 'Дарсҳои ба нақша гирифташуда: $n', 'Planned lessons: $n');
  String get monthTotalEstimate => tr3('Итого за месяц (оценка)',
      'Ҷамъ дар моҳ (тахминӣ)', 'Month total (estimate)');
  String get estimateDisclaimer => tr3('Оценка, не гарантия',
      'Тахмин аст, кафолат нест', 'Estimate, not a guarantee');
  String monthUnpriced(int n) => tr3(
      'Занятий без ставки: $n — в оценку не вошли.',
      'Дарсҳо бе меъёр: $n — ба тахмин ворид нашуданд.',
      'Lessons without a rate: $n — not included in the estimate.');
  String get monthPerCenter =>
      tr3('По центрам', 'Аз рӯи марказҳо', 'By center');
  String get estimateAssumption => tr3(
      'Оценка исходит из явки 85% от состава группы и ставок из «Моих договорённостей». Фактическая сумма зависит от явки и подтверждения занятий.',
      'Тахмин аз ҳузури 85%-и аъзои гурӯҳ ва меъёрҳои «Шартҳои ман» бармеояд. Маблағи воқеӣ аз ҳузур ва тасдиқи дарсҳо вобаста аст.',
      'The estimate assumes 85% attendance of the group roster and the rates from “My agreements”. The actual amount depends on attendance and lesson confirmation.');

  String get levelBeginner => tr3('Начальный', 'Оғозӣ', 'Beginner');
  String get levelIntermediate => tr3('Средний', 'Миёна', 'Intermediate');
  String get levelAdvanced => tr3('Продвинутый', 'Пешрафта', 'Advanced');
  String get myCoursesTitle => tr3('Мои курсы', 'Курсҳои ман', 'My courses');
  String get myCoursesSubtitle => tr3(
      'Курсы, материалы, тесты и проверка',
      'Курсҳо, маводҳо, санҷишҳо ва тафтиш',
      'Courses, materials, tests and review');
  String get createCourse => tr3('Создать курс', 'Сохтани курс', 'Create course');
  String get coursesMine => tr3('Мои', 'Ман', 'Mine');
  String get coursesInCenter => tr3('В центре', 'Дар марказ', 'In center');
  String get coursesEmpty => tr3('Курсов нет', 'Курс нест', 'No courses');
  String get coursesEmptyHint => tr3('Создайте первый курс кнопкой ниже.',
      'Курси аввалинро бо тугмаи поён созед.', 'Create your first course with the button below.');
  String get coursesEmptyCenterHint => tr3(
      'В каталоге этого центра пока нет курсов.',
      'Дар феҳристи ин марказ ҳоло курс нест.',
      'This center has no courses yet.');
  String courseAuthor(String name) =>
      tr3('Автор: $name', 'Муаллиф: $name', 'Author: $name');
  String transferredToCenter(String center) => tr3(
      'передан в центр $center', 'ба маркази $center супорида шуд', 'transferred to $center');
  String get transferredFromTeacher => tr3('передан преподавателем',
      'аз ҷониби омӯзгор супорида шуд', 'transferred by teacher');
  String materialsCount(int n) =>
      tr3('Материалов: $n', 'Маводҳо: $n', 'Materials: $n');
  String testsCount(int n) => tr3('Тестов: $n', 'Санҷишҳо: $n', 'Tests: $n');
  String questionsCount(int n) =>
      tr3('Вопросов: $n', 'Саволҳо: $n', 'Questions: $n');
  String get courseTitleLabel =>
      tr3('Название курса', 'Номи курс', 'Course title');
  String get courseSubjectLabel => tr3('Предмет', 'Фан', 'Subject');
  String get courseDescriptionLabel =>
      tr3('Описание', 'Тавсиф', 'Description');
  String get courseMaterials => tr3('Материалы', 'Маводҳо', 'Materials');
  String get courseNoMaterials =>
      tr3('Материалов пока нет.', 'Маводҳо ҳоло нестанд.', 'No materials yet.');
  String get courseTests => tr3('Тесты', 'Санҷишҳо', 'Tests');
  String get courseNoTests =>
      tr3('Тестов пока нет.', 'Санҷишҳо ҳоло нестанд.', 'No tests yet.');
  String get addMaterial =>
      tr3('Добавить материал', 'Илова кардани мавод', 'Add material');
  String get materialAdded =>
      tr3('Материал добавлен', 'Мавод илова шуд', 'Material added');
  String get materialTitleLabel =>
      tr3('Название материала', 'Номи мавод', 'Material title');
  String get materialKindLabel => tr3('Тип', 'Навъ', 'Type');
  String get materialLinkLabel =>
      tr3('Ссылка или размер файла', 'Истинод ё ҳаҷми файл', 'Link or file size');
  String get materialFilePlaceholderHint => tr3(
      'Загрузка файлов пока заглушка: укажите ссылку или пометку.',
      'Боргирии файл ҳоло сохта аст: истинод ё қайд нависед.',
      'File upload is a placeholder for now: enter a link or a note.');
  String materialKind(String kind) => switch (kind) {
        'pdf' => 'PDF',
        'video' => tr3('Видео', 'Видео', 'Video'),
        'slides' => tr3('Слайды', 'Слайдҳо', 'Slides'),
        'plan' => tr3('План', 'Нақша', 'Plan'),
        'text' => tr3('Текст', 'Матн', 'Text'),
        _ => kind,
      };
  String get transferToCenter =>
      tr3('Передать в центр', 'Ба марказ супоридан', 'Transfer to center');
  String get transferChooseCenter =>
      tr3('Выберите центр', 'Марказро интихоб кунед', 'Choose a center');
  String get transferExplain => tr3(
      'В каталоге центра появится копия курса с указанием автора. У вас останется оригинал с отметкой о передаче.',
      'Дар феҳристи марказ нусхаи курс бо номи муаллиф пайдо мешавад. Нусхаи аслӣ бо қайди супориш назди шумо мемонад.',
      'A copy of the course with the author will appear in the center catalog. You keep the original marked as transferred.');
  String get transferNoCenters => tr3(
      'Курс уже передан во все ваши центры.',
      'Курс ба ҳамаи марказҳои шумо супорида шудааст.',
      'The course is already transferred to all your centers.');
  String get transferDone =>
      tr3('Курс передан в центр', 'Курс ба марказ супорида шуд', 'Course transferred');

  String get gradingModeLabel =>
      tr3('Режим проверки', 'Реҷаи тафтиш', 'Grading mode');
  String get gradingAuto => tr3('Авто', 'Худкор', 'Auto');
  String get gradingManual => tr3('Вручную', 'Дастӣ', 'Manual');
  String get gradingMixed => tr3('Смешанный', 'Омехта', 'Mixed');
  String gradingModeHint(GradingMode mode) {
    return switch (mode) {
      GradingMode.auto => tr3(
          'Все вопросы проверяются автоматически по правилам. Развёрнутый ответ недоступен.',
          'Ҳамаи саволҳо худкор тафтиш мешаванд. Ҷавоби муфассал дастрас нест.',
          'All questions are graded automatically by rules. Essay is unavailable.'),
      GradingMode.manual => tr3(
          'Все ответы проверяете вы. Результат появится после оценки.',
          'Ҳамаи ҷавобҳоро шумо месанҷед. Натиҷа баъди баҳодиҳӣ пайдо мешавад.',
          'You grade every answer. The result appears after grading.'),
      GradingMode.mixed => tr3(
          'Закрытые вопросы проверяются автоматически; отмеченные вручную и развёрнутые ждут вашей оценки.',
          'Саволҳои пӯшида худкор тафтиш мешаванд; саволҳои дастӣ ва муфассал баҳои шуморо интизоранд.',
          'Closed questions are auto-graded; manual and essay ones wait for your grade.'),
    };
  }
  String get testTitleLabel =>
      tr3('Название теста', 'Номи санҷиш', 'Test title');
  String get addQuizQuestion =>
      tr3('Добавить вопрос', 'Илова кардани савол', 'Add question');
  String get deleteLabel => tr3('Удалить', 'Нест кардан', 'Delete');
  String get saveTest => tr3('Сохранить тест', 'Захира кардани санҷиш', 'Save test');
  String get questionTextLabel =>
      tr3('Текст вопроса', 'Матни савол', 'Question text');
  String get pointsLabel => tr3('Баллы', 'Балл', 'Points');
  String get manualReviewSwitch => tr3('Проверю сам', 'Худам месанҷам', 'I will grade it');
  String optionLabel(int n) => tr3('Вариант $n', 'Вариант $n', 'Option $n');
  String get addOption => tr3('Добавить вариант', 'Илова кардани вариант', 'Add option');
  String get singleHint => tr3('Отметьте один правильный вариант.',
      'Як варианти дурустро қайд кунед.', 'Mark one correct option.');
  String get multipleHint => tr3(
      'Отметьте все правильные варианты. Частичный балл: верные минус неверные.',
      'Ҳамаи вариантҳои дурустро қайд кунед. Баҳои қисмӣ: дурустҳо минус нодурустҳо.',
      'Mark all correct options. Partial score: correct minus wrong picks.');
  String get answerTrue => tr3('Верно', 'Дуруст', 'True');
  String get answerFalse => tr3('Неверно', 'Нодуруст', 'False');
  String get pairLeftLabel => tr3('Элемент', 'Унсур', 'Item');
  String get pairRightLabel => tr3('Соответствие', 'Мувофиқат', 'Match');
  String get addPair => tr3('Добавить пару', 'Илова кардани ҷуфт', 'Add pair');
  String get acceptedAnswersLabel => tr3('Допустимые ответы или слова',
      'Ҷавобҳои мумкин ё калимаҳо', 'Accepted answers or keywords');
  String get acceptedAnswersHint => tr3('Каждый вариант с новой строки. Регистр и пробелы не важны.',
      'Ҳар вариант дар сатри нав. Ҳарф ва фосила аҳамият надорад.', 'One per line. Case and spacing are ignored.');
  String get keywordModeSwitch =>
      tr3('Режим ключевых слов', 'Реҷаи калимаҳои калидӣ', 'Keyword mode');
  String get keywordModeHint => tr3(
      'Верно, если ответ содержит все слова. Выключено — нужно точное совпадение.',
      'Дуруст аст, агар ҷавоб ҳамаи калимаҳоро дошта бошад. Хомӯш — мувофиқати дақиқ лозим.',
      'Correct if the answer contains all words. Off — exact match required.');
  String get essayHint => tr3(
      'Развёрнутый ответ проверяете вы вручную.',
      'Ҷавоби муфассалро шумо дастӣ месанҷед.',
      'You grade the essay answer manually.');
  String quizIssueText(QuizIssue issue) {
    final n = issue.questionIndex == null ? '' : '${issue.questionIndex! + 1}: ';
    return n +
        switch (issue.kind) {
          QuizIssueKind.noQuestions => tr3('Добавьте хотя бы один вопрос',
              'Ҳадди аққал як савол илова кунед', 'Add at least one question'),
          QuizIssueKind.noText =>
            tr3('нет текста вопроса', 'матни савол нест', 'question text is empty'),
          QuizIssueKind.badPoints => tr3('баллов не меньше 1',
              'балл на камтар аз 1', 'points must be at least 1'),
          QuizIssueKind.fewOptions => tr3('минимум 2 варианта',
              'ҳадди аққал 2 вариант', 'at least 2 options'),
          QuizIssueKind.noSingleCorrect => tr3('отметьте один правильный вариант',
              'як варианти дурустро қайд кунед', 'mark one correct option'),
          QuizIssueKind.noCorrect => tr3('отметьте правильные варианты',
              'вариантҳои дурустро қайд кунед', 'mark the correct options'),
          QuizIssueKind.noTrueFalse => tr3('укажите «верно» или «неверно»',
              '«дуруст» ё «нодуруст»-ро интихоб кунед', 'choose true or false'),
          QuizIssueKind.fewPairs => tr3('минимум 2 заполненные пары',
              'ҳадди аққал 2 ҷуфти пурра', 'at least 2 filled pairs'),
          QuizIssueKind.noAccepted => tr3('укажите допустимые ответы',
              'ҷавобҳои мумкинро нависед', 'enter accepted answers'),
          QuizIssueKind.essayInAuto => tr3(
              'развёрнутый ответ нельзя проверить автоматически',
              'ҷавоби муфассалро худкор тафтиш кардан мумкин нест',
              'essay cannot be auto-graded'),
        };
  }
  String get qtSingle => tr3('Один ответ', 'Як ҷавоб', 'Single choice');
  String get qtMultiple => tr3('Несколько ответов', 'Якчанд ҷавоб', 'Multiple choice');
  String get qtTrueFalse => tr3('Верно / неверно', 'Дуруст / нодуруст', 'True / false');
  String get qtMatching => tr3('Соответствие', 'Мувофиқат', 'Matching');
  String get qtShort => tr3('Короткий ответ', 'Ҷавоби кӯтоҳ', 'Short answer');
  String get qtEssay => tr3('Развёрнутый ответ (вручную)', 'Ҷавоби муфассал (дастӣ)', 'Essay (manual)');

  String get reviewQueueTitle =>
      tr3('Проверка ответов', 'Тафтиши ҷавобҳо', 'Answer review');
  String get reviewQueueEmpty =>
      tr3('Очередь пуста', 'Навбат холӣ аст', 'Queue is empty');
  String get reviewQueueEmptyHint => tr3(
      'Ответов, ожидающих проверки, нет.',
      'Ҷавобҳои интизори тафтиш нестанд.',
      'No answers are waiting for review.');
  String pendingCount(int n) =>
      tr3('ожидает проверки: $n', 'интизори тафтиш: $n', 'awaiting review: $n');
  String autoPartScore(int earned, int max) => tr3(
      'Автоматическая часть: $earned из $max баллов (без вопросов в очереди)',
      'Қисми худкор: $earned аз $max балл (бе саволҳои дар навбат)',
      'Auto part: $earned of $max points (excluding queued questions)');
  String gradeOutOf(int max) => tr3('Оценка (0–$max баллов)',
      'Баҳо (0–$max балл)', 'Grade (0–$max points)');

  String roleName(String role) {
    switch (role) {
      case 'teacher':
        return tr3('Преподаватель', 'Омӯзгор', 'Teacher');
      case 'parent':
        return tr3('Родитель', 'Волидайн', 'Parent');
      case 'student':
        return tr3('Ученик', 'Донишҷӯ', 'Student');
      case 'center_admin':
        return tr3('Администратор центра', 'Маъмури марказ', 'Center Admin');
      case 'owner':
        return tr3('Владелец центра', 'Соҳиби марказ', 'Center Owner');
      case 'cashier':
        return tr3('Кассир', 'Хазинадор', 'Cashier');
      case 'methodist':
        return tr3('Методист', 'Методист', 'Methodist');
      default:
        return role;
    }
  }

  // --- Начисления за уроки: фильтры и список ---
  String get accrualsTitle => tr3(
      'Начисления за уроки', 'Ҳисобкунӣ барои дарсҳо', 'Lesson accruals');
  String get accrualsSubtitle => tr3('Список с фильтрами и итогами',
      'Рӯйхат бо филтрҳо ва ҷамъбастҳо', 'Filtered list with totals');
  String get filtersTitle => tr3('Фильтры', 'Филтрҳо', 'Filters');
  String get resetFilters =>
      tr3('Сбросить фильтры', 'Тоза кардани филтрҳо', 'Reset filters');
  String get applyFilters => tr3('Применить', 'Татбиқ кардан', 'Apply');
  String get filterPeriod => tr3('Период', 'Давра', 'Period');
  String get periodDefault =>
      tr3('6 месяцев', '6 моҳ', '6 months');
  String get periodThisMonth => tr3('Этот месяц', 'Ин моҳ', 'This month');
  String get periodLastMonth =>
      tr3('Прошлый месяц', 'Моҳи гузашта', 'Last month');
  String get period3Months =>
      tr3('3 месяца', '3 моҳ', 'Last 3 months');
  String get periodCustom =>
      tr3('Выбрать даты…', 'Интихоби сана…', 'Pick dates…');
  String get filterCenter => tr3('Центр', 'Марказ', 'Center');
  String get filterCourse => tr3('Курс', 'Курс', 'Course');
  String get filterBranch => tr3('Филиал', 'Филиал', 'Branch');
  String get filterStatus => tr3('Статус', 'Ҳолат', 'Status');
  String get filterScheme => tr3('Схема оплаты', 'Тарҳи пардохт', 'Pay scheme');
  String get accStatusAccrued => tr3('Начислено', 'Ҳисобшуда', 'Accrued');
  String get accStatusPosted => tr3('Проведено', 'Гузаронидашуда', 'Posted');
  String get accStatusPending => tr3('Ожидает', 'Интизор', 'Pending');
  String accStatusLabel(String status) => switch (status) {
        'posted' => accStatusPosted,
        'pending' => accStatusPending,
        _ => accStatusAccrued,
      };
  String accSchemeLabel(String scheme) => switch (scheme) {
        'perhead' => tr3('За ученика', 'Барои хонанда', 'Per student'),
        'revshare' => tr3('Доля от оплат', 'Ҳиссаи пардохт', 'Revenue share'),
        'fixed' => tr3('Фикс за урок', 'Собит барои дарс', 'Fixed per lesson'),
        _ => scheme,
      };
  String get accrualsTotalLabel =>
      tr3('Итого по фильтру', 'Ҷамъ аз рӯи филтр', 'Total for filter');
  String get accrualsEmpty => tr3('Начислений не найдено',
      'Ҳисобкунӣ ёфт нашуд', 'No accruals found');
  String get accrualsEmptyHint => tr3(
      'Измените или сбросьте фильтры.',
      'Филтрҳоро иваз кунед ё тоза намоед.',
      'Change or reset the filters.');
  String pageRange(int from, int to, int total) =>
      tr3('$from–$to из $total', '$from–$to аз $total', '$from–$to of $total');
  String get pagePrev =>
      tr3('Предыдущая страница', 'Саҳифаи қаблӣ', 'Previous page');
  String get pageNext => tr3('Следующая страница', 'Саҳифаи баъдӣ', 'Next page');
  String pageNumber(int n) => tr3('Страница $n', 'Саҳифаи $n', 'Page $n');
  String pageOf(int n, int total) =>
      tr3('Страница $n из $total', 'Саҳифаи $n аз $total', 'Page $n of $total');
  String get pageLoadFailed => tr3('Не удалось загрузить страницу',
      'Саҳифа бор нашуд', 'Could not load the page');

  // --- Материалы: вкладка, темы, материалы, задания, тесты ---
  String get viewByGroup => tr3('По группам', 'Аз рӯи гурӯҳҳо', 'By groups');
  String get viewByLesson => tr3('По урокам', 'Аз рӯи дарсҳо', 'By lessons');
  String get viewAll => tr3('Все', 'Ҳама', 'All');
  String get contentSearchHint => tr3('Поиск по названию или теме',
      'Ҷустуҷӯ аз рӯи ном ё мавзӯъ', 'Search by title or topic');
  String get kindMaterial => tr3('Материал', 'Мавод', 'Material');
  String get kindAssignment => tr3('Задание', 'Вазифа', 'Assignment');
  String get mediaAll => tr3('Все форматы', 'Ҳама шакл', 'All formats');
  String get mediaText =>
      tr3('Текстовые', 'Матнӣ', 'Text');
  String get mediaVideo => tr3('Видео', 'Видео', 'Video');
  String get kindQuiz => tr3('Тест', 'Санҷиш', 'Quiz');
  String kindLabel(ContentKind k) => switch (k) {
        ContentKind.material => kindMaterial,
        ContentKind.assignment => kindAssignment,
        ContentKind.quiz => kindQuiz,
      };
  String formatLabel(String f) => switch (f) {
        'pdf' => 'PDF',
        'video' => tr3('Видео', 'Видео', 'Video'),
        'slides' => tr3('Презентация', 'Презентатсия', 'Slides'),
        'audio' => tr3('Аудио', 'Аудио', 'Audio'),
        'note' => tr3('Конспект', 'Конспект', 'Note'),
        _ => tr3('Ссылка', 'Истинод', 'Link'),
      };
  String assignmentKindLabel(String k) => k == 'practice'
      ? tr3('Практика (на уроке)', 'Амалӣ (дар дарс)', 'Practice (in class)')
      : tr3('Домашнее', 'Вазифаи хонагӣ', 'Homework');
  String publishStatusLabel(String st) => switch (st) {
        'published' => tr3('Опубликовано', 'Нашр шуд', 'Published'),
        'archived' => tr3('В архиве', 'Дар бойгонӣ', 'Archived'),
        _ => tr3('Черновик', 'Лоиҳа', 'Draft'),
      };
  String opensOn(String date) => tr3(
      'Откроется $date', 'Кушода мешавад $date', 'Opens $date');
  String dueOn(String date) =>
      tr3('Срок: $date', 'Мӯҳлат: $date', 'Due: $date');
  String get freeTopic => tr3('Свободная тема', 'Мавзӯи озод', 'Free topic');
  String lessonOn(String date) =>
      tr3('Занятие $date', 'Дарс $date', 'Lesson $date');
  String get contentEmpty => tr3(
      'Здесь пока пусто', 'Дар ин ҷо ҳоло холӣ аст', 'Nothing here yet');
  String get contentEmptyHint => tr3(
      'Добавьте тему, материал, задание или тест — кнопка «+».',
      'Мавзӯъ, мавод, вазифа ё санҷиш илова кунед — тугмаи «+».',
      'Add a topic, material, assignment or quiz with the "+" button.');
  String get addTopic => tr3('Новая тема', 'Мавзӯи нав', 'New topic');
  String get addMaterialItem => tr3('Материал', 'Мавод', 'Material');
  String get addAssignment => tr3('Задание', 'Вазифа', 'Assignment');
  String get addQuiz => tr3('Тест', 'Санҷиш', 'Quiz');
  String get actionDuplicate => tr3('Дублировать', 'Нусхабардорӣ', 'Duplicate');
  String get actionCopyTopic => tr3('Скопировать тему в группу',
      'Нусхаи мавзӯъ ба гурӯҳ', 'Copy topic to group');
  String get actionPreview =>
      tr3('Как увидит ученик', 'Ҳамон тавр ки хонанда мебинад', 'Student preview');
  String get actionPublish => tr3('Опубликовать', 'Нашр кардан', 'Publish');
  String get actionToDraft =>
      tr3('Вернуть в черновик', 'Ба лоиҳа баргардонидан', 'Back to draft');
  String get actionArchive => tr3('В архив', 'Ба бойгонӣ', 'Archive');
  String get actionScheduleOpen =>
      tr3('Показать позже…', 'Баъдтар нишон додан…', 'Show later…');
  String get actionEdit => tr3('Изменить', 'Таҳрир', 'Edit');
  String get actionProgress => tr3('Прогресс и сдачи', 'Пешрафт ва супоришҳо', 'Progress & submissions');
  String get copySuffix => tr3('(копия)', '(нусха)', '(copy)');
  String get itemDuplicated =>
      tr3('Копия создана как черновик', 'Нусха ҳамчун лоиҳа сохта шуд', 'Copy created as a draft');
  String topicCopied(String group) => tr3('Тема скопирована в «$group» (черновики)',
      'Мавзӯъ ба «$group» нусха шуд (лоиҳаҳо)', 'Topic copied to "$group" (drafts)');
  String get chooseGroup => tr3('Выберите группу', 'Гурӯҳро интихоб кунед', 'Choose a group');
  String get noOtherGroups => tr3('Других групп нет', 'Гурӯҳи дигар нест', 'No other groups');
  String get topicTitleLabel => tr3('Название темы', 'Номи мавзӯъ', 'Topic title');
  String get topicGroupLabel => tr3('Группа', 'Гурӯҳ', 'Group');
  String get topicLessonLabel =>
      tr3('Занятие расписания', 'Дарси ҷадвал', 'Schedule lesson');
  String get noLessonLink => tr3('Без привязки к занятию (свободная тема)',
      'Бе пайваст ба дарс (мавзӯи озод)', 'No lesson (free topic)');
  String get sequentialLabel => tr3('Открывать элементы по порядку',
      'Унсурҳоро аз рӯи тартиб кушодан', 'Unlock items in order');
  String get sequentialHint => tr3('Следующий элемент открывается после сдачи предыдущего',
      'Унсури навбатӣ баъд аз супоридани қаблӣ кушода мешавад',
      'The next item opens after the previous one is submitted');
  String get topicLabel => tr3('Тема', 'Мавзӯъ', 'Topic');
  String get titleLabel => tr3('Название', 'Ном', 'Title');
  String get fieldRequired => tr3('Обязательное поле', 'Майдони ҳатмӣ', 'Required field');
  String get materialFormatLabel => tr3('Формат', 'Формат', 'Format');
  String get materialUrlLabel => tr3('Ссылка или имя файла',
      'Истинод ё номи файл', 'Link or file name');
  String get assignmentKindTitle => tr3('Вид задания', 'Навъи вазифа', 'Assignment type');
  String get assignmentTextLabel =>
      tr3('Текст задания', 'Матни вазифа', 'Assignment text');
  String get dueDateLabel => tr3('Срок сдачи', 'Мӯҳлати супориш', 'Due date');
  String get openDateLabel =>
      tr3('Показать ученикам с', 'Ба хонандагон нишон додан аз', 'Show to students from');
  String get maxPointsLabel => tr3('Максимум баллов', 'Ҳадди аксар баллҳо', 'Max points');
  String get attachmentsLabel => tr3('Вложения (имена файлов через запятую)',
      'Замимаҳо (номи файлҳо бо вергул)', 'Attachments (file names, comma separated)');
  String get saveDraft => tr3('Сохранить черновик', 'Лоиҳаро сабт кардан', 'Save draft');
  String get publishNow => tr3('Опубликовать', 'Нашр кардан', 'Publish');
  String get notSet => tr3('не задано', 'таъин нашудааст', 'not set');
  String get clearValue => tr3('Очистить', 'Тоза кардан', 'Clear');
  String get newAssignmentTitle => tr3('Новое задание', 'Вазифаи нав', 'New assignment');
  String get editAssignmentTitle =>
      tr3('Редактирование задания', 'Таҳрири вазифа', 'Edit assignment');
  String get newMaterialTitle => tr3('Новый материал', 'Моддаи нав', 'New material');
  String get pickQuizTitle => tr3('Выберите тест', 'Санҷишро интихоб кунед', 'Choose a quiz');
  String get createNewQuiz => tr3('Создать новый тест', 'Санҷиши нав сохтан', 'Create a new quiz');
  String get noQuizzesYet => tr3('Тестов пока нет — создайте первый',
      'Санҷишҳо ҳоло нестанд — аввалинро созед', 'No quizzes yet — create the first one');
  String progressOpened(int n) => tr3('Открыли $n', 'Кушоданд $n', 'Opened $n');
  String progressSubmitted(int n) => tr3('Сдали $n', 'Супориданд $n', 'Submitted $n');
  String progressGraded(int n) => tr3('Проверено $n', 'Санҷида шуд $n', 'Graded $n');
  String progressMissing(int n) => tr3('Не сдали $n', 'Насупориданд $n', 'Missing $n');
  String get submissionsTitle => tr3('Сдачи', 'Супоришҳо', 'Submissions');
  String get noSubmissions => tr3('Пока никто не сдал', 'Ҳоло касе насупоридааст', 'No submissions yet');
  String get gradeTitle => tr3('Оценка', 'Баҳо', 'Grade');
  String pointsField(int max) =>
      tr3('Баллы (0–$max)', 'Баллҳо (0–$max)', 'Points (0–$max)');
  String get commentLabel => tr3('Комментарий', 'Шарҳ', 'Comment');
  String pointsOf(int p, int max) => '$p / $max';
  String get waitingReview => tr3('Ждёт проверки', 'Интизори санҷиш', 'Awaiting review');
  String get gradeSaved => tr3('Оценка сохранена', 'Баҳо сабт шуд', 'Grade saved');
  String get previewTitle => tr3('Как увидит ученик', 'Ҳамон тавр ки хонанда мебинад', 'Student preview');
  String get previewReadOnly => tr3('Режим просмотра: ничего нельзя изменить. Нажмите на элемент, чтобы отметить его сданным.',
      'Танҳо дидан: тағйир додан мумкин нест. Барои қайд кардани супориш ба унсур пахш кунед.',
      'Read-only preview. Tap an item to mark it submitted.');
  String get lockedItem => tr3('Откроется после сдачи предыдущего',
      'Баъд аз супоридани қаблӣ кушода мешавад', 'Opens after the previous item is submitted');
  String hiddenFromStudents(int n) => tr3('Скрыто от учеников: $n',
      'Аз хонандагон пинҳон: $n', 'Hidden from students: $n');
  String get previewEmpty => tr3('Ученикам пока нечего показать',
      'Ба хонандагон ҳоло чизе нишон додан лозим нест', 'Nothing visible to students yet');
  String get assignmentsReviewSection =>
      tr3('Задания', 'Вазифаҳо', 'Assignments');
  String get quizzesReviewSection => tr3('Тесты', 'Санҷишҳо', 'Quizzes');
  String get statusFilterLabel => tr3('Статус', 'Ҳолат', 'Status');
  String get typeFilterLabel => tr3('Тип', 'Навъ', 'Type');
  String get groupFilterLabel => tr3('Группа', 'Гурӯҳ', 'Group');
  String get topicCreated => tr3('Тема создана', 'Мавзӯъ сохта шуд', 'Topic created');
  String get itemSaved => tr3('Сохранено', 'Сабт шуд', 'Saved');

  // Содержимое материала: просмотр, редактор, версии
  String get materialScreenTitle =>
      tr3('Материал', 'Мавод', 'Material');
  String get noteEmpty => tr3('Текст конспекта пока пуст',
      'Матни конспект ҳоло холӣ аст', 'The note is empty so far');
  String get copyLink =>
      tr3('Копировать ссылку', 'Нусхабардории истинод', 'Copy link');
  String get copyFileName =>
      tr3('Копировать имя файла', 'Нусхабардории номи файл', 'Copy file name');
  String get linkCopied =>
      tr3('Скопировано', 'Нусха бардошта шуд', 'Copied');
  String get fileViewerHint => tr3(
      'Просмотр файла внутри приложения пока недоступен: здесь показаны сведения о нём.',
      'Дидани файл дар дохили барнома ҳоло дастнорас аст: маълумот дар бораи он нишон дода мешавад.',
      'In-app file viewing is not available yet: file details are shown instead.');
  String fileSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      final mb = bytes / (1024 * 1024);
      return '${mb.toStringAsFixed(1)} ${tr3('МБ', 'МБ', 'MB')}';
    }
    return '${(bytes / 1024).round()} ${tr3('КБ', 'КБ', 'KB')}';
  }

  String pagesCount(int n) =>
      tr3('$n стр.', '$n саҳ.', '$n pages');
  String slidesCount(int n) =>
      tr3('$n слайдов', '$n слайд', '$n slides');
  String durationLabel(int sec) {
    final m = sec ~/ 60;
    final r = (sec % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  String get attachmentsTitle => tr3('Вложения', 'Замимаҳо', 'Attachments');
  String get descriptionLabel => tr3('Описание', 'Тавсиф', 'Description');
  String get topicAndGroupLabel =>
      tr3('Тема и группа', 'Мавзӯъ ва гурӯҳ', 'Topic and group');
  String get visibilityLabel =>
      tr3('Видимость для учеников', 'Намоён барои хонандагон', 'Visible to students');
  String get visibleNow =>
      tr3('Видно ученикам', 'Барои хонандагон намоён', 'Visible to students');
  String get hiddenFromStudentsNow => tr3(
      'Скрыто от учеников', 'Аз хонандагон пинҳон', 'Hidden from students');
  String get openAtLabel =>
      tr3('Показать ученикам с', 'Нишон додан аз', 'Show to students from');
  String get openAtNone => tr3('Сразу после публикации',
      'Фавран пас аз нашр', 'Right after publishing');
  String get clearDate => tr3('Убрать дату', 'Тоза кардани сана', 'Clear date');
  String timeAgo(DateTime then, DateTime now) {
    final d = now.difference(then);
    if (d.inMinutes < 1) return tr3('только что', 'ҳозир', 'just now');
    if (d.inMinutes < 60) {
      return tr3('${d.inMinutes} мин назад', '${d.inMinutes} дақ пеш',
          '${d.inMinutes} min ago');
    }
    if (d.inHours < 24) {
      return tr3('${d.inHours} ч назад', '${d.inHours} соат пеш',
          '${d.inHours} h ago');
    }
    return tr3('${d.inDays} дн назад', '${d.inDays} рӯз пеш',
        '${d.inDays} d ago');
  }

  String updatedInfo(int version, String ago, String author) => tr3(
      'Версия $version · обновлено $ago · $author',
      'Нусха $version · навсозӣ $ago · $author',
      'Version $version · updated $ago · $author');
  String get historyTitle =>
      tr3('История версий', 'Таърихи нусхаҳо', 'Version history');
  String get historyKeepHint => tr3('Хранятся последние 10 версий.',
      '10 нусхаи охирин нигоҳ дошта мешавад.', 'The last 10 versions are kept.');
  String versionLabel(int n) => tr3('Версия $n', 'Нусха $n', 'Version $n');
  String get currentVersionBadge => tr3('Текущая', 'Ҷорӣ', 'Current');
  String get restoreVersion => tr3('Восстановить эту версию',
      'Барқарор кардани ин нусха', 'Restore this version');
  String restoreConfirmBody(int n) => tr3(
      'Версия $n станет текущей: будет создана новая версия. Статус, дата открытия и тема не изменятся.',
      'Нусхаи $n ҷорӣ мешавад: нусхаи нав сохта мешавад. Ҳолат, санаи кушодан ва мавзӯъ тағйир намеёбанд.',
      'Version $n becomes current as a new version. Status, open date and topic stay as they are.');
  String versionRestored(int n) => tr3('Восстановлена версия $n',
      'Нусхаи $n барқарор шуд', 'Version $n restored');
  String restoredFromLabel(int n) => tr3('Восстановлена версия $n',
      'Нусхаи $n барқарор карда шуд', 'Restored from version $n');
  String get versionInitial =>
      tr3('Первая версия', 'Нусхаи аввал', 'Initial version');
  String changedFieldLabel(String key) => switch (key) {
        'title' => tr3('название', 'ном', 'title'),
        'format' => tr3('тип', 'навъ', 'type'),
        'url' => tr3('ссылка/файл', 'истинод/файл', 'link/file'),
        'description' => tr3('описание', 'тавсиф', 'description'),
        'body' => tr3('текст конспекта', 'матни конспект', 'note text'),
        'attachments' => tr3('вложения', 'замимаҳо', 'attachments'),
        'fileMeta' => tr3('сведения о файле', 'маълумот дар бораи файл', 'file details'),
        'status' => tr3('статус', 'ҳолат', 'status'),
        'openAt' => tr3('дата открытия', 'санаи кушодан', 'open date'),
        'topic' => tr3('тема', 'мавзӯъ', 'topic'),
        _ => key,
      };
  String changedFieldsLine(List<String> keys) => tr3(
      'Изменено: ${keys.map(changedFieldLabel).join(', ')}',
      'Тағйир ёфт: ${keys.map(changedFieldLabel).join(', ')}',
      'Changed: ${keys.map(changedFieldLabel).join(', ')}');
  String get editMaterialTitle =>
      tr3('Правка материала', 'Таҳрири мавод', 'Edit material');
  String get changeNoteLabel => tr3('Что изменилось (необязательно)',
      'Чӣ тағйир ёфт (ихтиёрӣ)', 'What changed (optional)');
  String get bodyLabel => tr3('Конспект', 'Конспект', 'Note');
  String get bodyHintText => tr3(
      'Пишите текст; # — заголовок, - — пункт списка, **жирный**',
      'Матн нависед; # — сарлавҳа, - — банди феҳрист, **ғафс**',
      'Write text; # heading, - list item, **bold**');
  String get toolbarHeading => tr3('Заголовок', 'Сарлавҳа', 'Heading');
  String get toolbarList => tr3('Список', 'Феҳрист', 'List');
  String get toolbarBold => tr3('Жирный', 'Ғафс', 'Bold');
  String get pickFile => tr3('Выбрать файл', 'Интихоби файл', 'Choose file');
  String get fileNameLabel => tr3('Имя файла', 'Номи файл', 'File name');
  String get linkLabel => tr3('Ссылка (https://…)', 'Истинод (https://…)', 'Link (https://…)');
  String get unsavedTitle => tr3('Выйти без сохранения?',
      'Бе сабт баромадан?', 'Leave without saving?');
  String get unsavedBody => tr3('Внесённые изменения будут потеряны.',
      'Тағйироти воридшуда аз байн меравад.', 'Your changes will be lost.');
  String get leave => tr3('Выйти', 'Баромадан', 'Leave');
  String get restore => tr3('Восстановить', 'Барқарор кардан', 'Restore');
  String materialSaved(int v) => tr3('Материал сохранён (версия $v)',
      'Мавод сабт шуд (нусха $v)', 'Material saved (version $v)');
  String get noChangesToSave =>
      tr3('Нет изменений', 'Тағйирот нест', 'No changes');
  String get errTitleLength => tr3('Название — от 3 до 120 символов',
      'Ном — аз 3 то 120 аломат', 'Title must be 3 to 120 characters');
  String get errUrlRequired =>
      tr3('Укажите ссылку', 'Истинодро ворид кунед', 'Enter a link');
  String get errUrlInvalid => tr3('Ссылка должна начинаться с http:// или https://',
      'Истинод бояд бо http:// ё https:// оғоз шавад',
      'The link must start with http:// or https://');
  String get errFileRequired => tr3('Укажите файл или его имя',
      'Файл ё номи онро ворид кунед', 'Choose a file or enter its name');
  String get errFileNameInvalid => tr3(
      'Имя файла — до 255 символов, без «/» и «\\»',
      'Номи файл — то 255 аломат, бе «/» ва «\\»',
      'File name: up to 255 characters, no "/" or "\\"');
  String get errBodyRequired => tr3('Напишите текст конспекта',
      'Матни конспектро нависед', 'Write the note text');
  String get errBodyTooLong => tr3('Конспект — не более 20 000 символов',
      'Конспект — на зиёда аз 20 000 аломат', 'The note is limited to 20,000 characters');
  String get errDescriptionTooLong => tr3('Описание — не более 1000 символов',
      'Тавсиф — на зиёда аз 1000 аломат', 'Description is limited to 1000 characters');
  String materialIssue(String issue) => switch (issue) {
        'titleLength' => errTitleLength,
        'urlRequired' => errUrlRequired,
        'urlInvalid' => errUrlInvalid,
        'fileRequired' => errFileRequired,
        'fileNameInvalid' => errFileNameInvalid,
        'bodyRequired' => errBodyRequired,
        'bodyTooLong' => errBodyTooLong,
        'descriptionTooLong' => errDescriptionTooLong,
        _ => fieldRequired,
      };

  // --- Путь уроков (Lesson Path) ---

  String get studyPathSegment => tr3('Путь', 'Масир', 'Path');
  String get lessonPathTitle => tr3('Путь уроков', 'Масири дарсҳо', 'Lesson path');
  String get pathContinueBtn => tr3('Продолжить', 'Идома додан', 'Continue');
  String get pathStartBadge => tr3('СТАРТ', 'ОҒОЗ', 'START');
  String get pathNextBadge => tr3('ДАЛЕЕ', 'НАВБАТӢ', 'NEXT');
  String get pathAllDoneBanner => tr3(
      'Весь путь пройден!', 'Тамоми масир тай шуд!', 'All lessons completed!');
  String pathStepsProgress(int done, int total) => tr3(
      '$done из $total шагов',
      '$done аз $total қадам',
      '$done of $total steps');
  String pathUnitNumber(int n) => tr3('Раздел $n', 'Бахши $n', 'Unit $n');
  String get pathSequentialBadge =>
      tr3('По порядку', 'Бо тартиб', 'Sequential');
  String pathLockedByHint(String blocker) => blocker.isEmpty
      ? tr3(
          'Сначала завершите предыдущий шаг темы.',
          'Аввал қадами қаблии мавзӯъро анҷом диҳед.',
          'Complete the previous step first.',
        )
      : tr3(
          'Откроется после шага «$blocker».',
          'Пас аз «$blocker» кушода мешавад.',
          'Unlocks after "$blocker".',
        );
  String get pathEmptyTitle =>
      tr3('Путь уроков пока пуст', 'Масири дарсҳо ҳоло холӣ аст', 'No lessons on path yet');
  String get pathEmptySubtitle => tr3(
      'Как только преподаватель опубликует темы, здесь появится карта прохождения.',
      'Вақте ки омӯзгор мавзӯъҳоро нашр мекунад, масир дар ин ҷо пайдо мешавад.',
      'Published course topics will appear here as a learning path.');
  String pathMarkMaterialDone(int xp) => tr3(
      'Отметить изученным (+$xp XP)',
      'Ҳамчун омӯхта қайд кардан (+$xp XP)',
      'Mark completed (+$xp XP)');
  String get pathNodeDoneLabel => tr3('Шаг пройден', 'Қадам анҷом ёфт', 'Step completed');
  String pathNodeCompletedXp(int xp) => tr3(
      'Шаг пройден! +$xp XP',
      'Қадам анҷом ёфт! +$xp XP',
      'Step completed! +$xp XP');
  String get pathAnswerHint => tr3(
      'Напишите ответ или ссылку на решение…',
      'Ҷавоб ё истиноди ҳалро нависед…',
      'Write your answer or link to solution…');
  String pathSubmitAssignment(int xp) => tr3(
      'Отправить решение (+$xp XP)',
      'Фиристодани ҳал (+$xp XP)',
      'Submit work (+$xp XP)');
  String get pathOpenMaterialBtn =>
      tr3('Открыть материал', 'Кушодани мавод', 'Open material');
  String get pathOpenQuizBtn =>
      tr3('Пройти тест', 'Гузаштани санҷиш', 'Take quiz');
  String get pathQuizNotFound => tr3(
      'Тест пока недоступен в автономном режиме.',
      'Санҷиш ҳоло дастрас нест.',
      'Quiz is not available yet.');
  String get teacherCoursePathBtn =>
      tr3('Путь курса', 'Масири курс', 'Course path');
  String get teacherPathTitle =>
      tr3('Путь уроков группы', 'Масири дарсҳои гурӯҳ', 'Group lesson path');
  String get teacherSequentialToggle =>
      tr3('Открывать по порядку', 'Кушодан бо тартиб', 'Unlock sequentially');
  String teacherGroupProgressPill(int done, int total) => tr3(
      'Закрыто шагов: $done/$total',
      'Қадамҳои анҷомшуда: $done/$total',
      'Completed: $done/$total');
  String teacherToReviewCount(int n) =>
      tr3('Проверить: $n', 'Санҷиш: $n', 'To review: $n');
  String get teacherOpenDetailsBtn =>
      tr3('Открыть детали', 'Кушодани тафсилот', 'Open details');
  String get teacherChangeStatusTitle =>
      tr3('Видимость шага', 'Намоёнии қадам', 'Step visibility');

  // --- Анимации наград и поздравления ---

  String get rewardGreatBtn => tr3('Отлично', 'Олиҷаноб', 'Awesome');
  String get rewardQuizGreatTitle =>
      tr3('Тест пройден!', 'Санҷиш бомуваффақият гузашт!', 'Quiz completed!');
  String rewardQuizEarnedLabel(int coins) => tr3(
      '+$coins монет',
      '+$coins танга',
      '+$coins coins');

  // --- Кабинет преподавателя: Пакеты 1 и 2 (роли, приглашения, урок, календарь, лимиты) ---

  String get switchRoleOnly =>
      tr3('Сменить роль', 'Иваз кардани нақш', 'Switch role');
  String get selectRoleTitle =>
      tr3('Выберите роль', 'Нақшро интихоб кунед', 'Select role');
  String get currentRoleBadge =>
      tr3('Активная роль', 'Нақши фаъол', 'Active role');
  String get staffInvitationsTitle => tr3(
      'Приглашения в сотрудники',
      'Даъватномаҳо ба ҳайат',
      'Staff invitations');
  String staffInvitationsPendingLabel(int n) => tr3(
      'Новых заявок: $n',
      'Дархостҳои нав: $n',
      'Pending: $n');
  String get staffInvitationsEmpty => tr3(
      'Новых приглашений от учебных центров пока нет',
      'Ҳоло даъватномаҳои нав аз марказҳо нест',
      'No pending invitations from learning centers');
  String newStaffInvitationBanner(int n) => tr3(
      'Новое приглашение в штат ($n)',
      'Даъватномаи нав ба ҳайат ($n)',
      'New staff invitation ($n)');
  String invitationExpiry(Duration left) {
    if (left.isNegative) {
      return tr3('Срок истёк', 'Мӯҳлат гузашт', 'Expired');
    }
    final days = left.inDays;
    if (days <= 0) {
      return tr3('Истекает сегодня', 'Имрӯз ба охир мерасад', 'Expires today');
    }
    return tr3('Истекает через $days дн.', 'Баъд аз $days рӯз ба охир мерасад',
        'Expires in $days d');
  }

  String invitedByLabel(String name) =>
      tr3('Пригласил: $name', 'Даъват кард: $name', 'Invited by: $name');
  String get invitationHistoryTitle =>
      tr3('Обработанные', 'Коркардшуда', 'Processed');
  String get invitationAcceptedPill => tr3('Принято', 'Қабул шуд', 'Accepted');
  String get invitationDeclinedPill => tr3('Отклонено', 'Рад шуд', 'Declined');
  String get invitationRevokedPill =>
      tr3('Отозвано центром', 'Аз тарафи марказ бозпас гирифта шуд', 'Revoked');
  String get invitationExpiredPill =>
      tr3('Срок истёк', 'Мӯҳлат гузашт', 'Expired');
  String get invitationDeclineTitle =>
      tr3('Отклонить приглашение?', 'Даъватнома рад карда шавад?',
          'Decline the invitation?');
  String invitationDeclineBody(String center) => tr3(
      'Центр «$center» увидит отказ. Приглашение можно будет получить заново.',
      'Маркази «$center» рад кардани шуморо мебинад. Даъватнома дубора фиристода мешавад.',
      'The center “$center” will see the refusal. They can invite you again.');
  String invitationAcceptedMsg(String center) => tr3(
      'Вы добавлены в «$center»',
      'Шумо ба «$center» илова шудед',
      'You joined “$center”');
  String get notificationTargetGone => tr3(
      'Объект из уведомления больше недоступен',
      'Объекти аз огоҳинома дигар дастрас нест',
      'The item from this notification is no longer available');
  String get notificationNoCenterAccess => tr3(
      'У вас нет доступа к центру из этого уведомления',
      'Шумо ба маркази ин огоҳинома дастрасӣ надоред',
      'You have no access to the center from this notification');
  String get batchGrantAction =>
      tr3('Начислить группе', 'Ба гурӯҳ ҳол додан', 'Award the group');
  String get batchGrantTitle =>
      tr3('Баллы группе', 'Холҳо ба гурӯҳ', 'Group points');
  String get selectAllStudents =>
      tr3('Выбрать всех', 'Ҳамаро интихоб кардан', 'Select all');
  String get clearSelection => tr3('Снять выбор', 'Интихобро бекор кардан', 'Clear');
  String batchSummary(int n, int per, int total, int remaining) => tr3(
      '$n × $per = $total б. · остаток лимита: $remaining',
      '$n × $per = $total · бақияи лимит: $remaining',
      '$n × $per = $total pts · limit left: $remaining');
  String batchMaxHint(int max) => tr3(
      'Максимум на ученика: $max б.',
      'Ҳадди аксар барои хонанда: $max',
      'Max per student: $max pts');
  String get batchNoStudents => tr3('Выберите хотя бы одного ученика',
      'Ақаллан як хонандаро интихоб кунед', 'Select at least one student');
  String get batchBadAmount => tr3('От 1 до 10 000 баллов на ученика',
      'Аз 1 то 10 000 хол барои хонанда', '1 to 10,000 points per student');
  String batchOverLimit(int total, int remaining) => tr3(
      'Не хватает лимита: нужно $total, доступно $remaining',
      'Лимит намерасад: лозим $total, дастрас $remaining',
      'Over the limit: need $total, available $remaining');
  String get limitExhausted => tr3('Лимит баллов группы исчерпан',
      'Лимити холҳои гурӯҳ тамом шуд', 'Group points limit is used up');
  String batchGranted(int students, int total, int remaining) => tr3(
      'Начислено $total б. ($students уч.). Остаток лимита: $remaining',
      'Ҳол дода шуд: $total ($students хонанда). Бақия: $remaining',
      'Awarded $total pts ($students students). Limit left: $remaining');
  String amountOverRemaining(int remaining) => tr3(
      'Больше остатка лимита группы: доступно $remaining',
      'Аз бақияи лимити гурӯҳ зиёд: дастрас $remaining',
      'Above the group limit: $remaining available');
  String groupsLoadFailed(String centers) => tr3(
      'Не удалось загрузить группы: $centers',
      'Гурӯҳҳо бор нашуданд: $centers',
      'Could not load groups: $centers');
  String get groupCourseTitle => tr3('Курс группы', 'Курси гурӯҳ', 'Group course');
  String get courseNotAttached =>
      tr3('Курс не прикреплён', 'Курс пайваст нашудааст', 'No course attached');
  String get attachCourseAction =>
      tr3('Прикрепить курс', 'Курсро пайваст кардан', 'Attach course');
  String get replaceCourseAction =>
      tr3('Заменить курс', 'Курсро иваз кардан', 'Replace course');
  String get detachCourseAction => tr3('Открепить', 'Људо кардан', 'Detach');
  String get detachCourseTitle =>
      tr3('Открепить курс?', 'Курс људо карда шавад?', 'Detach the course?');
  String detachCourseBody(String course, String group) => tr3(
      'Материалы курса «$course» перестанут быть видны группе «$group». Собственные материалы, ДЗ, тесты и оценки группы останутся.',
      'Маводи курси «$course» барои гурӯҳи «$group» намоён нахоҳад буд. Маводи худии гурӯҳ, вазифаҳо, санҷишҳо ва баҳоҳо мемонанд.',
      'Materials of “$course” will no longer be visible to “$group”. The group’s own materials, homework, tests and grades stay.');
  String replaceCourseBody(String from, String to) => tr3(
      'Курс «$from» будет заменён на «$to».',
      'Курси «$from» ба «$to» иваз карда мешавад.',
      'Course “$from” will be replaced by “$to”.');
  String courseAttachedMsg(String course, String group) => tr3(
      'Курс «$course» прикреплён к группе «$group»',
      'Курси «$course» ба гурӯҳи «$group» пайваст шуд',
      'Course “$course” attached to “$group”');
  String courseDetachedMsg(String group) => tr3(
      'Курс откреплён от группы «$group»',
      'Курс аз гурӯҳи «$group» људо шуд',
      'Course detached from “$group”');
  String get pickCourseTitle =>
      tr3('Курс центра', 'Курси марказ', 'Center course');
  String get noCenterCourses => tr3(
      'В каталоге центра нет курсов. Передайте личный курс в центр.',
      'Дар феҳристи марказ курс нест. Курси шахсиро ба марказ диҳед.',
      'The center catalog has no courses. Transfer a personal course first.');
  String get attachNeedsTransfer => tr3(
      'Чтобы прикрепить курс к группе, сначала передайте его в центр.',
      'Барои пайваст кардан ба гурӯҳ аввал курсро ба марказ диҳед.',
      'Transfer the course to the center before attaching it to a group.');
  String get courseGroupsTitle =>
      tr3('Группы этого центра', 'Гурӯҳҳои ин марказ', 'Groups of this center');
  String get attachedBadge => tr3('Прикреплён', 'Пайваст', 'Attached');
  String courseOtherCenterHint(String center) => tr3(
      'Курс принадлежит центру «$center». Переключитесь на него, чтобы прикрепить курс к группе.',
      'Курс ба маркази «$center» тааллуқ дорад. Барои пайваст кардан ба он гузаред.',
      'The course belongs to “$center”. Switch to it to attach the course.');
  String get noGroupsInCenter => tr3('У вас нет групп в этом центре',
      'Шумо дар ин марказ гурӯҳ надоред', 'You have no groups in this center');
  String get openGroupMaterialsAction => tr3('Открыть материалы группы',
      'Маводи гурӯҳро кушодан', 'Open group materials');
  String get groupMaterialsHint => tr3(
      'Материалы, ДЗ и тесты группы и материалы её курса собраны во вкладке «Материалы».',
      'Мавод, вазифа ва санҷишҳои гурӯҳ дар ҷадвали «Мавод» ҷамъ шудаанд.',
      'Group materials, homework, tests and its course materials are in the Materials tab.');
  String get calendarTitle => tr3('Расписание', 'Ҷадвал', 'Schedule');
  String get calendarOpenAction =>
      tr3('Всё расписание', 'Ҷадвали пурра', 'Full schedule');
  String get periodWeek => tr3('Неделя', 'Ҳафта', 'Week');
  String get periodMonth => tr3('Месяц', 'Моҳ', 'Month');
  String get allMyCenters =>
      tr3('Все мои центры', 'Ҳамаи марказҳои ман', 'All my centers');
  String get calendarEmpty => tr3(
      'В выбранном периоде занятий нет',
      'Дар давраи интихобшуда дарс нест',
      'No lessons in the selected period');
  String nextLessonButton(String group, String time) => tr3(
      'Ближайший урок: $group ($time)',
      'Дарси наздиктарин: $group ($time)',
      'Next lesson: $group ($time)');
  String lessonInProgressButton(String group, String time) => tr3(
      'Урок идёт: $group ($time)',
      'Дарс идашистааст: $group ($time)',
      'Lesson in progress: $group ($time)');
  String get openCabinetAction =>
      tr3('Открыть кабинет', 'Кабинетро кушодан', 'Open cabinet');
  String get acceptInvitation =>
      tr3('Принять заявку', 'Қабул кардан', 'Accept');
  String get declineInvitation =>
      tr3('Отклонить', 'Рад кардан', 'Decline');
  String get makeActiveCenter => tr3(
      'Выбрать активным центром',
      'Маркази фаъол интихоб кардан',
      'Set as active center');
  String get startLessonAction =>
      tr3('Начать урок', 'Оғози дарс', 'Start lesson');
  String get finishLessonAction =>
      tr3('Закончить урок', 'Анҷоми дарс', 'Finish lesson');
  String get lessonInProgressBadge =>
      tr3('Идёт урок', 'Дарс идома дорад', 'Lesson in progress');
  String get lessonOvertimeLabel =>
      tr3('Сверх плана', 'Зиёда аз нақша', 'Over plan');
  String get lessonEndingSoonLabel =>
      tr3('Скоро конец занятия', 'Ба охир расидани дарс наздик аст',
          'Lesson ends soon');
  String finishSummary(int present, int absent) => tr3(
        'Присутствуют: $present · Отсутствуют: $absent',
        'Ҳозиранд: $present · Ғоибанд: $absent',
        'Present: $present · Absent: $absent',
      );
  String get scheduleCalendarTitle => tr3(
      'Календарь и расписание',
      'Тақвим ва ҷадвали дарсҳо',
      'Calendar & Schedule');
  String get scheduleWeekTab => tr3('Неделя', 'Ҳафта', 'Week');
  String get scheduleMonthTab => tr3('Месяц', 'Моҳ', 'Month');
  String get schedulePeriodTab => tr3('Период', 'Давра', 'Range');
  String get awardGroupPointsAction => tr3(
      'Начислить группе',
      'Хол ба гурӯҳ',
      'Award group');
  String groupPointsLimitLabel(int remaining, int total, String period) => tr3(
      'Лимит баллов группы: осталось $remaining из $total ($period)',
      'Лимити холҳои гурӯҳ: монд $remaining аз $total ($period)',
      'Group points limit: $remaining of $total left ($period)');
  String get openNotificationTarget =>
      tr3('Перейти', 'Гузаштан', 'Open');
}

/// Провайдер строк локализации через дерево виджетов.
class L10n extends InheritedWidget {
  const L10n({
    super.key,
    required this.strings,
    required super.child,
  });

  final AppStrings strings;

  static AppStrings of(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<L10n>();
    assert(widget != null, 'L10n widget not found in context');
    return widget!.strings;
  }

  @override
  bool updateShouldNotify(L10n oldWidget) =>
      oldWidget.strings.locale != strings.locale;
}
