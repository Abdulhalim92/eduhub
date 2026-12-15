import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/features/teacher/journal_comment_screen.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/widgets.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/error/error_formatter.dart';
import 'package:liniya_mobile/core/geo/haversine.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/payments/payment_widgets.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Пока урок идёт, таймер каждую секунду просит новый кадр, поэтому pumpAndSettle
/// не завершится: качаем кадры вручную, этого хватает для анимаций листов и диалогов.
Future<void> settleLive(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  group('Dirams.format (BR-027)', () {
    test('форматирует целые сомони и дирамы без float', () {
      expect(Dirams.format(0), '0 с.');
      expect(Dirams.format(6000), '60 с.');
      expect(Dirams.format(125050), '1 250,50 с.');
      expect(Dirams.format(-505), '-5,05 с.');
    });
  });

  group('Haversine (карта каталога)', () {
    test('расстояние между близкими и дальними точками считается в метрах', () {
      const lat = 38.5762;
      const lng = 68.7864;
      // 0.0002° широты ≈ 22 м, 0.004° ≈ 445 м.
      expect(distanceMeters(lat + 0.0002, lng, lat, lng), closeTo(22, 2));
      expect(distanceMeters(lat + 0.004, lng, lat, lng), closeTo(445, 5));
      expect(distanceMeters(lat, lng, lat, lng), 0);
    });
  });

  testWidgets('экран входа рендерится и переключает язык RU/TJ',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(LiniyaApp(appState: state));

    expect(find.text('Вход в «Линию»'), findsOneWidget);
    await tester.tap(find.text('RU'));
    await tester.pumpAndSettle();
    expect(find.text('Воридшавӣ ба «Линия»'), findsOneWidget);
  });

  testWidgets('маршрутизация в кабинет ученика отображает монеты и курсы',
      (tester) async {
    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        role: 'student',
        branchId: 31,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    expect(find.text('Ориён Лингва'), findsOneWidget);
    expect(find.text('Алишер Рахимов'), findsOneWidget);
    expect(find.text('180 б.'), findsOneWidget);
  });

  testWidgets('маршрутизация в кабинет родителя отображает детей и оплаты',
      (tester) async {
    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        branchId: 21,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    expect(find.text('Умед Плюс'), findsOneWidget);
    expect(find.text('Алишер Рахимов'), findsWidgets);
    await tester.tap(find.text('Оплаты'));
    await tester.pumpAndSettle();
    expect(find.text('480 с.'), findsWidgets);
  });

  testWidgets('SalaryBarChart и HeroImageBanner корректно строятся',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              HeroImageBanner(
                imageAsset: LiniyaAssets.bgAbstract,
                child: Text('Баннер'),
              ),
              SalaryBarChart(
                values: [6000, 8500],
                labels: ['01.11', '02.11'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Баннер'), findsOneWidget);
    expect(find.text('60 с.'), findsOneWidget);
    expect(find.text('85 с.'), findsOneWidget);
  });

  testWidgets('GroupDetailScreen начисляет баллы через sheet без ошибок контроллеров',
      (tester) async {
    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Группы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Python Junior A2'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Алишер Рахимов'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Баллы').first);
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), 'Отличная активность на уроке');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Баллы'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Остаток бюджета: 355'), findsOneWidget);
  });

  group('formatUserError & AppPreferences', () {
    test('formatUserError переводит системные и HTTP ошибки на RU/TJ', () {
      final ru = AppStrings(AppLocale.ru);
      final tg = AppStrings(AppLocale.tg);

      expect(
        formatUserError(
          const ApiException(
            code: 'UNAUTHENTICATED',
            message: 'Unauthorized',
            statusCode: 401,
          ),
          ru,
        ),
        contains('Сессия истекла'),
      );
      expect(
        formatUserError(
          const ApiException(
            code: 'VALIDATION',
            message: 'Поле обязательно',
            statusCode: 400,
          ),
          ru,
        ),
        'Поле обязательно',
      );
      expect(
        formatUserError(TimeoutException('timeout'), tg),
        contains('Сервер дар вақташ'),
      );
      expect(
        formatUserError(
          Exception('SocketException: Connection refused'),
          ru,
        ),
        contains('Нет связи с сервером'),
      );
    });

    test('AppPreferences сохраняет и очищает черновики журнала и тему',
        () async {
      final prefs = AppPreferences();
      await prefs.saveThemeMode(ThemeMode.dark);
      expect(await prefs.loadThemeMode(), ThemeMode.dark);

      await prefs.saveJournalDraft(200, [
        {'studentId': 101, 'status': 'present', 'grade': 5, 'tags': 'Активен'}
      ]);
      final loaded = await prefs.loadJournalDraft(200);
      expect(loaded, isNotNull);
      expect(loaded!.single['studentId'], 101);
      expect(loaded.single['grade'], 5);

      await prefs.clearJournalDraft(200);
      expect(await prefs.loadJournalDraft(200), isNull);
    });
  });

  testWidgets('Гостевой каталог центров фильтрует и отправляет заявку на пробный урок',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(LiniyaApp(appState: state));

    final catalogBtn = find.text('Найти учебный центр на карте');
    await tester.ensureVisible(catalogBtn);
    await tester.pumpAndSettle();
    await tester.tap(catalogBtn);
    await tester.pumpAndSettle();

    expect(find.text('Каталог центров на карте'), findsOneWidget);
    final roboticsChip = find.widgetWithText(ChoiceChip, 'Робототехника');
    await tester.ensureVisible(roboticsChip);
    await tester.pumpAndSettle();
    await tester.tap(roboticsChip);
    await tester.pumpAndSettle();

    expect(find.textContaining('Сино Академия'), findsWidgets);
    final bookTrialBtn = find.widgetWithText(ElevatedButton, 'Запись на пробный урок');
    await tester.ensureVisible(bookTrialBtn);
    await tester.pumpAndSettle();
    await tester.tap(bookTrialBtn);
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Тимур');
    await tester.enterText(fields.at(2), '+992905551234');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Отправить заявку'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Мои заявки на пробный урок'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Мои заявки на пробный урок'), findsOneWidget);
    expect(find.textContaining('Тимур'), findsWidgets);
    await tester.tap(find.text('Мои заявки на пробный урок'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Отправлена'), findsWidgets);
  });

  testWidgets('ProfileScreen переключает тему, меняет пароль и управляет сеансами',
      (tester) async {
    // Высокий экран: список профиля ленивый, нижние строки иначе не строятся.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();

    // Баннер приглашений сверху сдвигает переключатель темы: подтягиваем во вьюпорт.
    await tester.ensureVisible(find.text('Тёмная'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тёмная'));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.dark);

    final sessionsItem = find.text('Активные сеансы');
    await tester.ensureVisible(sessionsItem);
    await tester.pumpAndSettle();
    await tester.tap(sessionsItem);
    await tester.pumpAndSettle();

    expect(find.textContaining('Chrome 134'), findsOneWidget);
    await tester.tap(find.text('Завершить другие сеансы'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chrome 134'), findsNothing);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Закрыть'));
    await tester.pumpAndSettle();

    final changePassItem = find.text('Сменить пароль');
    await tester.ensureVisible(changePassItem);
    await tester.pumpAndSettle();
    await tester.tap(changePassItem);
    await tester.pumpAndSettle();
    final passFields = find.byType(TextField);
    await tester.enterText(passFields.at(0), 'Pass1234');
    await tester.enterText(passFields.at(1), 'Secure99');
    await tester.enterText(passFields.at(2), 'Secure99');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Сохранить'));
    await tester.pumpAndSettle();

    expect(find.text('Пароль успешно изменён'), findsOneWidget);
  });

  testWidgets('StudentShell на телефоне: NPS, отметка ДЗ и обмен награды за монеты',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        role: 'student',
        branchId: 31,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    expect(find.textContaining('Уровень'), findsNothing);
    expect(find.textContaining('Исследователь'), findsNothing);
    expect(find.text('Мои монеты'), findsOneWidget);
    // Шапка стала выше (плитки KPI): карточка оценки строится лениво, сначала прокручиваем.
    await tester.scrollUntilVisible(find.byTooltip('5'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('5'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Отправить оценку'),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Отправить оценку'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(state.pendingNps, isEmpty);

    await tester.tap(find.text('Учёба'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(state.doneHomeworkIds, isNotEmpty);

    await tester.tap(find.text('Награды'));
    await tester.pumpAndSettle();
    final rewardsScroll = find
        .ancestor(
          of: find.text('Доступный баланс'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Фирменный блокнот «Линия»'),
      200,
      scrollable: rewardsScroll,
    );
    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Обменять').first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Обменять').first);
    await tester.pumpAndSettle();

    expect(state.studentDashboard?.coins, 100);
    expect(find.text('Получено'), findsOneWidget);
    final activeRewardsScroll = find
        .ancestor(
          of: find.text('Получено'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('100 б.'),
      -250,
      scrollable: activeRewardsScroll,
    );
    expect(find.text('100 б.'), findsOneWidget);
  });

  testWidgets('ParentShell на телефоне: shadow-ребёнок, пропуск и оплата с квитанцией QR',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        branchId: 21,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    // Предупреждение о пропуске для первого ребёнка
    await tester.scrollUntilVisible(
      find.text('Предупредить о пропуске'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Предупредить о пропуске'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Семейная поездка');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Уведомили'), findsOneWidget);

    // Добавление shadow-ребёнка без телефона
    await tester.scrollUntilVisible(
      find.text('Добавить ребёнка'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Добавить ребёнка'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить ребёнка'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Самир Рахимов');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Без телефона'), findsOneWidget);

    // Оплата месяца наличными: заявка, демо-подтверждение центром, квитанция «не фискальный документ».
    await tester.tap(find.text('Оплаты'));
    // Снэкбар «ребёнок добавлен» закрывает нижние кнопки: убираем его.
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payStart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ChargeCard).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('amountContinue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('amountContinue')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('method_cash')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('method_cash')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('cashCreate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cashCreate')));
    await tester.pumpAndSettle();
    expect(find.text('Платёж создан'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('emulateConfirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('emulateConfirm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('openReceipt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openReceipt')));
    await tester.pumpAndSettle();
    expect(find.text('Не фискальный документ'), findsOneWidget);
  });

  testWidgets('Трёхъязычное переключение RU -> TJ -> EN -> RU на экране входа',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(LiniyaApp(appState: state));

    expect(find.text('Вход в «Линию»'), findsOneWidget);
    await tester.tap(find.text('RU'));
    await tester.pumpAndSettle();
    expect(find.text('Воридшавӣ ба «Линия»'), findsOneWidget);

    await tester.tap(find.text('TJ'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Liniya'), findsOneWidget);

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    expect(find.text('Вход в «Линию»'), findsOneWidget);
  });

  testWidgets('LessonJournalScreen: Teacher Toolkit (Таймер, Рандом) и расширенные теги',
      (tester) async {
    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final openJournal = find.byKey(const Key('nextLessonButton'));
    await tester.ensureVisible(openJournal);
    await tester.pumpAndSettle();
    await tester.tap(openJournal);
    await tester.pumpAndSettle();

    // Отметки доступны только после начала урока (req: преподаватель #1, #7).
    await tester.tap(find.byKey(const Key('startLesson')));
    await settleLive(tester);

    expect(find.text('Таймер'), findsOneWidget);
    expect(find.text('Рандом'), findsOneWidget);
    await tester.tap(find.text('Таймер'));
    await settleLive(tester);
    expect(find.textContaining('Таймер'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'Закрыть').last);
    await settleLive(tester);

    // «+ Комментарий» открывает экран комментария: теги поведения, оценка, свой текст.
    await tester.tap(find.text('+ Комментарий').first);
    await settleLive(tester);
    expect(find.text('Что получилось'), findsOneWidget);
    expect(find.text('Отлично вёл себя'), findsOneWidget);
    expect(find.text('Мешал на уроке'), findsOneWidget);
    // Сигнал центру и проверка ДЗ спрятаны в «Дополнительно».
    final more = find.byKey(const Key('commentMoreOptions'));
    await tester.scrollUntilVisible(
      more,
      200,
      scrollable: find
          .descendant(
            of: find.byType(StudentCommentScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(more);
    await settleLive(tester);
    final reportSwitch = find.text('Сообщить администрации центра');
    await tester.ensureVisible(reportSwitch);
    expect(reportSwitch, findsOneWidget);
  });

  testWidgets('CenterAdminShell: дашборд, QR чек-ин, разбор сигнала и чат с родителем',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'center_admin',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    expect(find.text('Пульс учебного центра'), findsOneWidget);

    await tester.tap(find.text('QR чек-ин'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Отметить вход'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Алишер Рахимов отмечен'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сигналы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Разобрать / Закрыть').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Связались с родителем');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Закрыть сигнал'));
    await tester.pumpAndSettle();
    expect(find.text('Сигнал закрыт'), findsOneWidget);

    await tester.tap(find.text('Чаты'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Ждём вас на занятие');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Ждём вас на занятие'), findsOneWidget);
  });

  testWidgets('StudentShell и ParentShell: QR-пропуск, Class Story, баланс поведения и сдача ДЗ',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // Контур ученика: QR-пропуск и сдача ДЗ
    final studentState = AppState();
    await studentState.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await studentState.selectMembership(
      const Membership(
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        role: 'student',
        branchId: 31,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: studentState));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('QR-пропуск'));
    await tester.pumpAndSettle();
    expect(find.text('LINIYA-STU-101'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Закрыть'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Учёба'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('study-segment-hw')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Сдать ДЗ'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сдать ДЗ').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Моё решение с тестами');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Отправить ДЗ'));
    await tester.pumpAndSettle();
    expect(find.text('Домашнее задание отправлено'), findsOneWidget);

    // Контур родителя: Баланс поведения и чат с центром
    final parentState = AppState();
    await parentState.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await parentState.selectMembership(
      const Membership(
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        branchId: 21,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: parentState));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('parent-segment-progress')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Баланс поведения (ClassDojo)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Баланс поведения (ClassDojo)'), findsOneWidget);

    await tester.tap(find.byTooltip('Чат с центром'));
    await tester.pumpAndSettle();
    expect(find.textContaining('администратор центра'), findsOneWidget);
  });

  testWidgets('Teacher upgrades: план дня, деление на команды и прогноз зарплаты',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    // Герой «Следующий урок» на экране «Мой день»
    expect(find.byKey(const Key('todayHero')), findsOneWidget);

    // Инструмент «Команды» в журнале урока
    final openJournal = find.byKey(const Key('nextLessonButton'));
    await tester.ensureVisible(openJournal);
    await tester.pumpAndSettle();
    await tester.tap(openJournal);
    await tester.pumpAndSettle();

    // Отметки доступны только после начала урока (req: преподаватель #1, #7).
    await tester.tap(find.byKey(const Key('startLesson')));
    await settleLive(tester);

    expect(find.text('Команды'), findsOneWidget);
    // Чипы инструментов прокручиваются по горизонтали: подводим «Команды» в видимую область.
    await tester.ensureVisible(find.text('Команды'));
    await settleLive(tester);
    await tester.tap(find.text('Команды'));
    await settleLive(tester);
    expect(find.text('Деление на команды'), findsOneWidget);
    expect(find.textContaining('Команда 1'), findsOneWidget);
    await tester.tap(find.text('3 команды'));
    await settleLive(tester);
    expect(find.textContaining('Команда 3'), findsOneWidget);
    // Лист команд скроллится — кнопки внизу нужно подтянуть во вьюпорт.
    final shuffle = find.text('Перемешать заново');
    await tester.ensureVisible(shuffle);
    await settleLive(tester);
    await tester.tap(shuffle);
    await settleLive(tester);
    final closeTeam = find.widgetWithText(TextButton, 'Закрыть').last;
    await tester.ensureVisible(closeTeam);
    await settleLive(tester);
    await tester.tap(closeTeam);
    await settleLive(tester);

    // Выход из журнала и проверка прогноза в «Доходах» (раздел профиля)
    await tester.tap(find.byKey(const Key('headerBack')));
    await settleLive(tester);
    await tester.tap(find.byIcon(Icons.person_outline));
    await settleLive(tester);
    await tester.tap(find.byKey(const Key('incomeTile')));
    await settleLive(tester);
    // «Доходы» — ведомость за месяц: плашка статуса и блок «Начислено по схемам».
    expect(find.byKey(const Key('statementStatus')), findsOneWidget);
    expect(find.text('Начислено по схемам'), findsWidgets);
  });

  testWidgets('Student upgrades: рейтинг группы, фильтр ДЗ, сертификат бейджа и QR приза',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await state.selectMembership(
      const Membership(
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        role: 'student',
        branchId: 31,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    // Фильтр ДЗ во вкладке Учёба
    await tester.tap(find.text('Учёба'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('study-segment-hw')));
    await tester.pumpAndSettle();
    final studyScroll = find
        .ancestor(
          of: find.text('Учебный процесс'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('К сдаче'),
      250,
      scrollable: studyScroll,
    );
    final verifiedChip = find.widgetWithText(ChoiceChip, 'Проверено');
    await tester.ensureVisible(verifiedChip);
    await tester.pumpAndSettle();
    await tester.tap(verifiedChip);
    await tester.pumpAndSettle();

    // Вкладка Награды: интерактивный сертификат достижения + QR-ваучер после обмена + Рейтинг группы
    await tester.tap(find.text('Награды'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Стабильная посещаемость'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Сертификат подтверждён'), findsOneWidget);
    expect(find.text('Поделиться достижением'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Закрыть'));
    await tester.pumpAndSettle();

    final rewardsScroll = find
        .ancestor(
          of: find.text('Доступный баланс'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Фирменный блокнот «Линия»'),
      200,
      scrollable: rewardsScroll,
    );
    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Обменять').first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Обменять').first);
    await tester.pumpAndSettle();

    ScaffoldMessenger.of(
      tester.element(find.text('Получено')),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Получено'));
    await tester.pumpAndSettle();
    expect(find.text('LINIYA-PRIZE-1-101'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Закрыть'));
    await tester.pumpAndSettle();

    // Рейтинг группы (LeaderboardCard) в сегменте «Рейтинг и история»
    final activeRewardsScroll = find
        .ancestor(
          of: find.text('Получено'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('rewards-segment-rating')),
      -250,
      scrollable: activeRewardsScroll,
    );
    await tester.tap(find.byKey(const Key('rewards-segment-rating')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Рейтинг группы'), findsOneWidget);
  });

  testWidgets('Parent & Admin upgrades: пульс явки, копирование квитанции, чат из инцидента и CRM воронка',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // Контур родителя: пульс посещаемости, сводка и копирование квитанции
    final parentState = AppState();
    await parentState.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await parentState.selectMembership(
      const Membership(
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        branchId: 21,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: parentState));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Средний балл'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Средний балл'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('parent-segment-progress')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('parent-segment-progress')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Пульс посещаемости'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Пульс посещаемости'), findsOneWidget);

    await tester.tap(find.text('Оплаты'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Квитанции'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('child_106')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('REC-2026-00800'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Скопировать квитанцию'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скопировать квитанцию'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // снэкбар успевает появиться
    expect(
      find.text('Квитанция скопирована в буфер обмена'),
      findsOneWidget,
    );
    // Квитанция открыта отдельным экраном (раньше была шторкой): закрываем перед сменой роли.
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Контур администратора центра: сводка дисциплины, чат из инцидента и смена статуса заявки
    final adminState = AppState();
    await adminState.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    await adminState.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'center_admin',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: adminState));
    await tester.pumpAndSettle();

    expect(find.text('Сводка дисциплины сегодня'), findsOneWidget);

    await tester.tap(find.text('Сигналы'));
    await tester.pumpAndSettle();
    expect(find.text('Чат с родителем'), findsWidgets);
    await tester.tap(find.text('Чат с родителем').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('администратор центра'), findsOneWidget);
    await tester.tapAt(const Offset(20, 100));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Чаты'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-chats-segment-leads')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Изменить статус заявки').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Изменить статус заявки').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записан в группу'));
    await tester.pumpAndSettle();
    expect(find.text('Статус заявки обновлён'), findsOneWidget);
    expect(
      adminState.trialLeads.first.status,
      'enrolled',
    );
  });
}


