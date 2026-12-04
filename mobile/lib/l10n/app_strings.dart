import 'package:flutter/widgets.dart';

/// Языки интерфейса платформы «Линия» (SYS-I18-010).
enum AppLocale {
  ru('ru', 'Русский'),
  tg('tg', 'Тоҷикӣ');

  const AppLocale(this.code, this.label);
  final String code;
  final String label;
}

/// Словарь UI-строк RU / TJ для всех экранов мобильного приложения.
class AppStrings {
  AppStrings(this.locale);

  final AppLocale locale;

  bool get isTg => locale == AppLocale.tg;

  String tr(String ru, String tg) => isTg ? tg : ru;

  // Общие
  String get appName => tr('Линия', 'Хати таълим');
  String get appSubtitle =>
      tr('Платформа для учебных центров', 'Платформа барои марказҳои таълимӣ');
  String get somoniShort => tr('с.', 'с.');
  String get cancel => tr('Отмена', 'Бекор кардан');
  String get save => tr('Сохранить', 'Сабт кардан');
  String get close => tr('Закрыть', 'Пӯшидан');
  String get retry => tr('Повторить', 'Такрор кардан');
  String get loading => tr('Загрузка...', 'Боркунӣ...');

  // Авторизация (SYS-ACC-030, SYS-ACC-010)
  String get loginTitle => tr('Вход в «Линию»', 'Воридшавӣ ба «Линия»');
  String get otpTab => tr('По SMS-коду', 'Бо рамзи SMS');
  String get passwordTab => tr('Логин и пароль', 'Логин ва рамз');
  String get phoneLabel => tr('Номер телефона', 'Рақами телефон');
  String get phoneHint => '+992 90 123 45 67';
  String get sendCode => tr('Получить SMS-код', 'Гирифтани рамзи SMS');
  String get otpCodeLabel => tr('Код из SMS', 'Рамз аз SMS');
  String get verifyCode => tr('Войти по коду', 'Ворид шудан бо рамз');
  String get changePhone => tr('Изменить номер', 'Иваз кардани рақам');
  String get loginLabel => tr('Логин', 'Логин');
  String get passwordLabel => tr('Пароль', 'Рамз');
  String get signIn => tr('Войти', 'Ворид шудан');
  String get demoBannerTitle =>
      tr('Демо-режим (без сервера)', 'Реҷаи намоишӣ (бе сервер)');
  String get demoTeacherHint =>
      tr('Преподаватель: +992 90 555 01 01 · код 1234',
          'Омӯзгор: +992 90 555 01 01 · рамз 1234');
  String get fillDemo => tr('Подставить', 'Ворид кардан');

  // Выбор членства (BR-035, BR-040)
  String get selectMembershipTitle =>
      tr('Выберите центр и роль', 'Марказ ва нақшро интихоб кунед');
  String get selectMembershipSubtitle => tr(
      'Ваш аккаунт привязан к нескольким ролям. Переключиться можно в любой момент.',
      'Ҳисоби шумо ба якчанд нақш пайваст аст. Ҳар вақт иваз кардан мумкин аст.');
  String get noMemberships => tr(
      'К этому номеру пока не привязан ни один учебный центр.',
      'Ба ин рақам ҳоло ягон маркази таълимӣ пайваст нест.');

  // Вкладки преподавателя
  String get tabToday => tr('Сегодня', 'Имрӯз');
  String get tabGroups => tr('Группы', 'Гурӯҳҳо');
  String get tabTests => tr('Тесты', 'Санҷишҳо');
  String get tabSalary => tr('Зарплата', 'Маош');
  String get tabProfile => tr('Профиль', 'Профил');

  // Сегодня и гео-чек-ин (LRN-TCH-010)
  String get shiftTitle => tr('Рабочая смена', 'Басти корӣ');
  String get shiftNotStarted => tr('Смена не начата', 'Баст оғоз нашудааст');
  String get shiftActive => tr('Смена активна', 'Баст фаъол аст');
  String get startShift => tr('Начать смену (Geo)', 'Оғози баст (Geo)');
  String get endShift => tr('Завершить смену', 'Анҷоми баст');
  String get branchLabel => tr('Филиал', 'Филиал');
  String get geoRadiusNote => tr(
      'Требуется нахождение в радиусе 100 м от филиала',
      'Дар доираи 100 м аз филиал будан лозим аст');
  String get todayLessons => tr('Занятия', 'Дарсҳо');
  String get noLessonsToday =>
      tr('На выбранный период занятий нет', 'Барои ин давра дарс нест');
  String get openJournal => tr('Открыть журнал', 'Кушодани журнал');
  String get adHocLesson => tr('Внеплановый урок', 'Дарси ғайринақшавӣ');

  // Статусы урока и посещаемости (LRN-TCH-020)
  String get statusPlanned => tr('Запланирован', 'Банақшагирифта');
  String get statusConducted => tr('Проведён', 'Гузаронида шуд');
  String get attPresent => tr('Был', 'Ҳозир');
  String get attLate => tr('Опоздал', 'Дер монд');
  String get attAbsent => tr('Не был', 'Ғоиб');
  String get attExcused => tr('Уважит.', 'Узрнок');
  String get saveAttendance => tr('Сохранить отметки', 'Сабти қайдҳо');
  String get conductLesson => tr('Провести занятие', 'Гузаронидани дарс');
  String get conductConfirmTitle =>
      tr('Завершить и провести урок?', 'Дарсро анҷом ва сабт кунем?');
  String get conductConfirmText => tr(
      'После перевода в статус «Проведён» система начислит вознаграждение за занятие и спишет оплаченные уроки у присутствующих.',
      'Пас аз мақоми «Гузаронида шуд» система маоши дарсро ҳисоб мекунад ва дарсҳои пардохтшударо менависад.');
  String get grantPoints => tr('Баллы', 'Холҳо');
  String get grantPointsTitle =>
      tr('Начислить бонусные баллы', 'Додани холҳои бонусӣ');
  String get pointsAmount => tr('Количество баллов', 'Миқдори холҳо');
  String get pointsReason =>
      tr('Причина (мин. 5 символов)', 'Сабаб (кам. 5 аломат)');
  String get gradeLabel => tr('Оценка', 'Баҳо');
  String get commentTagLabel => tr('Тег / комментарий', 'Тег / шарҳ');

  // Группы и материалы (LRN-TCH-030, LRN-TCH-040)
  String get groupsTitle => tr('Мои группы', 'Гурӯҳҳои ман');
  String get groupStudents => tr('Ученики группы', 'Донишҷӯёни гурӯҳ');
  String get privacyHint => tr(
      'Телефоны родителей и долги скрыты по правилам роли (BR-022 / LRN-TCH-040)',
      'Телефонҳои волидон ва қарзҳо тибқи қоида пинҳон карда шудаанд');
  String get budgetLabel => tr('Бюджет баллов', 'Буҷети холҳо');
  String get materialsTitle => tr('Материалы урока', 'Маводи дарс');
  String get attachMaterial => tr('Добавить материал', 'Иловаи мавод');

  // Тесты (LRN-TCH-030)
  String get testsTitle => tr('Тесты и автопроверка', 'Санҷишҳо ва худсанҷӣ');
  String get createTest => tr('Создать тест', 'Сохтани санҷиш');
  String get testTitleField => tr('Название теста', 'Номи санҷиш');
  String get questionsLabel => tr('Вопросы', 'Саволҳо');
  String get addQuestion => tr('Добавить вопрос', 'Иловаи савол');

  // Зарплата (CTR-PAY-010)
  String get salaryTitle => tr('Моя ведомость', 'Варақаи маош');
  String get salarySchemes => tr('Схемы расчёта', 'Нақшаҳои ҳисоб');
  String get salaryAccruals => tr('Начисления за уроки', 'Ҳисобкунии дарсҳо');
  String get totalEarned => tr('Начислено за период', 'Ҳисобшуда дар давра');

  // Профиль и единое приложение (NFR-CLI-020)
  String get profileTitle => tr('Профиль', 'Профил');
  String get switchRole => tr('Сменить центр / роль', 'Иваз кардани марказ / нақш');
  String get languageLabel => tr('Язык интерфейса', 'Забони интерфейс');
  String get dataModeLabel => tr('Источник данных', 'Манбаи маълумот');
  String get logout => tr('Выйти из аккаунта', 'Баромадан аз ҳисоб');

  String roleName(String role) {
    switch (role) {
      case 'teacher':
        return tr('Преподаватель', 'Омӯзгор');
      case 'parent':
        return tr('Родитель', 'Волидайн');
      case 'student':
        return tr('Ученик', 'Донишҷӯ');
      case 'center_admin':
        return tr('Администратор центра', 'Маъмури марказ');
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
