import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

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

  // Сегодня и гео-чек-ин (LRN-TCH-010)
  String get shiftTitle => tr3('Рабочая смена', 'Басти корӣ', 'Work shift');
  String get shiftNotStarted =>
      tr3('Смена не начата', 'Баст оғоз нашудааст', 'Shift not started');
  String get shiftActive => tr3('Смена активна', 'Баст фаъол аст', 'Shift active');
  String get startShift =>
      tr3('Начать смену (Geo)', 'Оғози баст (Geo)', 'Start shift (Geo)');
  String get endShift =>
      tr3('Завершить смену', 'Анҷоми баст', 'End shift');
  String get branchLabel => tr3('Филиал', 'Филиал', 'Branch');
  String get geoRadiusNote => tr3(
      'Требуется нахождение в радиусе 100 м от филиала',
      'Дар доираи 100 м аз филиал будан лозим аст',
      'Must be within 100 m of branch');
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
      default:
        return role;
    }
  }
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
