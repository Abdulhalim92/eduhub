import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/material_remind_button.dart';
import 'package:liniya_mobile/features/teacher/payout_method_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_payouts_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_scheme_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_help_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_logout_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_notification_settings_screen.dart';
import 'package:liniya_mobile/core/notifications/teacher_notification_prefs.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:liniya_mobile/state/salary_statement_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Репозиторий в духе режима API: ручных записей и выплат на сервере нет.
class _ApiLikeRepo extends MockEduRepository {
  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async =>
      throw ApiException.notAvailable('записи');

  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('выплаты');
}

/// Репозиторий с одной выплатой картой, у которой «просочился» полный номер.
class _CardPayoutRepo extends MockEduRepository {
  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    final prev = DateTime(DateTime.now().year, DateTime.now().month - 1, 1);
    return [
      SalaryPayout(
        id: 1,
        centerId: centerId,
        periodLabel: payoutLabel(prev),
        amountDirams: 123400,
        channel: PayoutChannel.card,
        requisites: '4400123456784417',
        paidAt: DateTime(prev.year, prev.month + 1, 5),
      ),
    ];
  }
}

String payoutLabel(DateTime d) {
  const m = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
  return '${m[d.month - 1]} ${d.year}';
}

/// Месяц, где аванс больше начисленного: начислено 145 с., премия 100 с.,
/// аванс 300 с. (итог −55 с.). Отрицательный итог демо-данными не покрывается.
class _OverdrawnRepo extends MockEduRepository {
  _OverdrawnRepo({this.withAccruals = true});

  final bool withAccruals;

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    if (!withAccruals) return const [];
    final now = DateTime.now();
    return [
      SalaryAccrual(
        id: 1,
        teacherId: teacherId,
        lessonId: 1,
        amountDirams: 14500,
        schemeType: 'fixed',
        detail: 'Алгебра · Курс',
        at: DateTime(now.year, now.month, 1, 12),
        course: 'Курс',
      ),
    ];
  }

  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async {
    final d = DateTime(year, month, 2, 12);
    return [
      SalaryAdjustment(
          id: 1,
          kind: AdjustmentKind.bonus,
          amountDirams: 10000,
          reason: 'за урок',
          date: d),
      SalaryAdjustment(
          id: 2,
          kind: AdjustmentKind.advance,
          amountDirams: 30000,
          reason: 'наличными',
          date: d),
    ];
  }
}

/// Нет ни выплат, ни начислений: история пуста.
class _EmptyPayoutsRepo extends MockEduRepository {
  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async =>
      const [];

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async =>
      const [];

  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async =>
      const [];
}

Future<AppState> teacherState({MockEduRepository? repo}) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

Widget host(AppState s, Widget child) => MaterialApp(
    builder: (_, w) => L10n(strings: s.strings, child: w!), home: child);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  void tall(WidgetTester tester, {double w = 390, double h = 2600}) {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  DateTime prevMonth() {
    final n = DateTime.now();
    return DateTime(n.year, n.month - 1, 1);
  }

  group('Профиль', () {
    testWidgets(
        'шапка, плитки, доходы, аккаунт, меню видно; слова «Зарплата» нет',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('headerProfile')));
      await tester.pumpAndSettle();

      expect(find.text('Профиль'), findsWidgets);
      final name = state.effectiveName.isNotEmpty
          ? state.effectiveName
          : state.session!.phone;
      expect(
          tester.widget<Text>(find.byKey(const Key('profileName'))).data, name);
      expect(find.byKey(const Key('profileEditButton')), findsOneWidget);
      expect(find.byKey(const Key('profileStatGroups')), findsOneWidget);
      expect(find.byKey(const Key('profileStatStudents')), findsOneWidget);
      // Оценки родителей в данных нет: прочерк.
      expect(
          find.descendant(
              of: find.byKey(const Key('profileStatRating')),
              matching: find.text('—')),
          findsOneWidget);
      // Доходы вынесены во вкладку: в профиле карточки и кнопок ведомости нет.
      expect(find.byKey(const Key('profileIncomeCard')), findsNothing);
      expect(find.byKey(const Key('incomeTile')), findsNothing);
      expect(find.byKey(const Key('openStatement')), findsNothing);
      expect(find.byKey(const Key('openPayoutHistory')), findsNothing);
      expect(find.text('Центр выплачивает в конце месяца'), findsNothing);
      // Профиль открыт обычным экраном: «назад» есть, меню видно.
      expect(find.byKey(const Key('headerBack')), findsOneWidget);
      for (final t in [
        'Аккаунт',
        'Центры и роли',
        'Приглашения от центров',
        'Уведомления',
        'Помощь',
        'Выйти из аккаунта',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.byKey(const Key('invitationsBadge')), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Зарплата'), findsNothing);
    });

    testWidgets(
        '«Доходы» и вложенные экраны открываются во вкладке: меню видно',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.payments_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(SalaryIncomeScreen), findsOneWidget);
      expect(find.byKey(const Key('headerBack')), findsNothing,
          reason: 'вкладка «Доходы» без «назад»');
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Зарплата'), findsNothing);

      // «Схема выплат» и «Способ получения» тоже внутри вкладки.
      await tester.tap(find.byKey(const Key('openScheme')));
      await tester.pumpAndSettle();
      expect(find.byType(SalarySchemeScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openPayoutMethod')));
      await tester.pumpAndSettle();
      expect(find.byType(PayoutMethodScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('строки профиля переключаются на EN', (tester) async {
      tall(tester);
      final state = await teacherState();
      state.setLocale(AppLocale.en);
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('headerProfile')));
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Centers and roles'), findsOneWidget);
      expect(find.text('Payout history'), findsNothing);
    });

    testWidgets('выход: «Остаться» возвращает, «Выйти» завершает сеанс',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('headerProfile')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('logoutButton')));
      await tester.pumpAndSettle();
      expect(find.text('Выйти из аккаунта?'), findsOneWidget);
      expect(find.text('Остаться'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.byKey(const Key('logoutStay')));
      await tester.pumpAndSettle();
      expect(find.text('Выйти из аккаунта?'), findsNothing);
      expect(state.session, isNotNull);

      await tester.tap(find.byKey(const Key('logoutButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('logoutConfirm')));
      await tester.pumpAndSettle();
      expect(state.session, isNull);
    });
  });

  group('Доходы (ведомость)', () {
    testWidgets(
        'прошлый месяц: итог на экране совпадает с расчётом, суммы целые',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final p = prevMonth();
      final data =
          await loadSalaryStatement(state, year: p.year, month: p.month);
      final st = data.statement;
      expect(st.accruedDirams, greaterThan(0));
      expect(
          st.netDirams,
          st.accruedDirams +
              st.bonusDirams -
              st.advanceDirams -
              st.penaltyDirams);

      await tester.pumpWidget(host(state,
          SalaryIncomeScreen(appState: state, year: p.year, month: p.month)));
      await tester.pumpAndSettle();

      expect(find.text('Ведомость'), findsWidgets);
      expect(
          tester.widget<Text>(find.byKey(const Key('statementPayable'))).data,
          Dirams.format(st.payableDirams,
              currencyLabel: state.strings.somoniShort));
      expect(find.text('Начислено по схемам'), findsWidgets);
      expect(find.text('Ручные записи центра'), findsOneWidget);
      expect(find.byKey(const Key('statementTotals')), findsOneWidget);
      expect(find.byKey(const Key('statementNet')), findsOneWidget);
      for (final l in st.lines) {
        expect(find.byKey(Key('schemeLine-${l.schemeType}-${l.groupName}')),
            findsOneWidget);
      }
      for (final a in st.adjustments) {
        expect(find.byKey(Key('adjustment-${a.id}')), findsOneWidget);
      }
    });

    testWidgets('месяц без данных: пустые состояния и «Начислений нет»',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(
          state, SalaryIncomeScreen(appState: state, year: 2020, month: 1)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('statementNoAccruals')), findsOneWidget);
      expect(find.byKey(const Key('noManualRecords')), findsOneWidget);
      expect(find.text('Начислений нет'), findsOneWidget);
      expect(find.text('0 с.'), findsWidgets);
    });

    testWidgets(
        'аванс больше начисленного: к выплате 0, честная подпись, статус не «Начислений нет»',
        (tester) async {
      tall(tester);
      final state = await teacherState(repo: _OverdrawnRepo());
      await tester.pumpWidget(host(state, SalaryIncomeScreen(appState: state)));
      await tester.pumpAndSettle();

      Text txt(String key) => tester.widget<Text>(find.byKey(Key(key)));
      // Шапка и таблица «Итог» показывают одно число: к выплате 0.
      expect(txt('statementPayable').data, '0 с.');
      expect(txt('statementNet').data, '0 с.');
      // Начислено 145, премия 100, аванс 300 → удержано больше на 55.
      expect(txt('statementOverdrawnNote').data, contains('55 с.'));
      expect(txt('statementOverdrawnNote').data, contains('Остаток долга'));
      expect(find.textContaining('начислено 145 с.'), findsOneWidget);
      // Плашка: осмысленный статус, а не «Начислений нет».
      expect(find.text('Начислений нет'), findsNothing);
      expect(find.text('Удержано больше начисленного'), findsWidgets);
      expect(find.textContaining('Остаток долга перед центром: 55 с.'),
          findsOneWidget);
      expect(find.byKey(const Key('statementTotals')), findsOneWidget);
      // Демо-выплата при нулевом «к выплате» не предлагается.
      expect(find.byKey(const Key('emulatePayout')), findsNothing);
    });

    testWidgets('только ручные записи без начислений: не «Начислений нет»',
        (tester) async {
      tall(tester);
      final state =
          await teacherState(repo: _OverdrawnRepo(withAccruals: false));
      await tester.pumpWidget(host(state, SalaryIncomeScreen(appState: state)));
      await tester.pumpAndSettle();
      // Начислений 0, премия 100, аванс 300: записи центра есть.
      expect(find.text('Начислений нет'), findsNothing);
      expect(find.text('Удержано больше начисленного'), findsWidgets);
      expect(find.byKey(const Key('statementNoAccruals')), findsOneWidget,
          reason: 'блок схем пуст, но плашка статуса не противоречит записям');
    });

    testWidgets('нет ни начислений, ни записей: «Начислений нет»',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(
          state, SalaryIncomeScreen(appState: state, year: 2020, month: 1)));
      await tester.pumpAndSettle();
      expect(find.text('Начислений нет'), findsOneWidget);
      expect(find.byKey(const Key('statementOverdrawnNote')), findsNothing);
    });

    testWidgets(
        'режим API: записи центра и выплаты недоступны, статус «ожидает»',
        (tester) async {
      tall(tester);
      final state = await teacherState(repo: _ApiLikeRepo());
      final p = prevMonth();
      await tester.pumpWidget(host(state,
          SalaryIncomeScreen(appState: state, year: p.year, month: p.month)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjustmentsUnavailable')), findsOneWidget);
      expect(find.text('Ожидает выплаты'), findsOneWidget);
    });
  });

  group('История выплат', () {
    testWidgets('строка месяца со способом; строка открывает ведомость',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final p = prevMonth();
      await tester
          .pumpWidget(host(state, SalaryPayoutsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.text('Выплаты центра'), findsOneWidget);
      final row = find.byKey(Key('payoutMonth-${p.year}-${p.month}'));
      expect(row, findsOneWidget);
      expect(find.byKey(Key('payoutStatus-${p.year}-${p.month}')), findsOneWidget);
      expect(find.textContaining('наличными в центре'), findsWidgets);
      expect(find.byKey(const Key('payoutsImmutable')), findsOneWidget);
      expect(find.textContaining('сторно'), findsOneWidget,
          reason: 'подпись про сторно сохранена и на экране истории');

      // Строка раскрывается в разбивку; ведомость открывается кнопкой.
      expect(find.byKey(Key('payoutDetails-${p.year}-${p.month}')), findsNothing);
      await tester.tap(find.byKey(Key('payoutToggle-${p.year}-${p.month}')));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('payoutDetails-${p.year}-${p.month}')), findsOneWidget);
      final open = find.byKey(Key('payoutOpenStatement-${p.year}-${p.month}'));
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(SalaryIncomeScreen), findsOneWidget);
      expect(find.byKey(const Key('headerBack')), findsOneWidget);
    });

    testWidgets('способ «на карту •• 4417»: полный номер не показывается',
        (tester) async {
      tall(tester);
      final state = await teacherState(repo: _CardPayoutRepo());
      await tester
          .pumpWidget(host(state, SalaryPayoutsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.textContaining('на карту •• 4417'), findsOneWidget);
      expect(find.textContaining('4400'), findsNothing);
      expect(find.textContaining('123456784417'), findsNothing);
    });

    testWidgets('пусто и «недоступно в режиме API»', (tester) async {
      tall(tester);
      var state = await teacherState(repo: _EmptyPayoutsRepo());
      await tester
          .pumpWidget(host(state, SalaryPayoutsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('payoutsEmpty')), findsOneWidget);

      state = await teacherState(repo: _ApiLikeRepo());
      await tester.pumpWidget(const SizedBox()); // новый State экрана
      await tester
          .pumpWidget(host(state, SalaryPayoutsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('payoutsUnavailable')), findsOneWidget);
    });
  });

  group('Способ получения', () {
    testWidgets('карта: хранится только маска, полный номер нигде не остаётся',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state, PayoutMethodScreen(appState: state)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('payoutOption-card')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('payoutRequisites')), '4400 1234 5678 4417');
      await tester.tap(find.byKey(const Key('savePayoutMethod')));
      await tester.pumpAndSettle();

      expect(state.payoutMethod.channel, PayoutChannel.card);
      expect(state.payoutMethod.requisites, '•• 4417');
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getKeys().map((k) => '${prefs.get(k)}').join('|');
      expect(stored.contains('4400'), isFalse);
      expect(stored.contains('12345678'), isFalse);
    });

    testWidgets('сохранённая карта показана маской; короткий номер отклоняется',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      // Старое значение с полным номером: на экране только маска.
      await state.setPayoutMethod(const TeacherPayoutMethod(
          channel: PayoutChannel.card, requisites: '4400123456784417'));
      await tester.pumpWidget(host(state, PayoutMethodScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.text('•••• •••• •••• 4417'), findsOneWidget);
      expect(find.textContaining('4400'), findsNothing);
      expect(find.byKey(const Key('payoutMaskNote')), findsOneWidget);
      expect(find.textContaining('владелец центра'), findsOneWidget);

      // Без правок сохраняется маска, а не полный номер.
      await tester.tap(find.byKey(const Key('savePayoutMethod')));
      await tester.pumpAndSettle();
      expect(state.payoutMethod.requisites, '•• 4417');

      // Новый короткий номер отклоняется (сообщение о сохранении сначала скрываем).
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('payoutRequisites')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('payoutRequisites')), '1234');
      await tester.tap(find.byKey(const Key('savePayoutMethod')));
      await tester.pumpAndSettle();
      expect(find.textContaining('не менее 12 цифр'), findsOneWidget);
      expect(state.payoutMethod.requisites, '•• 4417');
    });

    testWidgets('наличные в центре: реквизитов нет', (tester) async {
      tall(tester);
      final state = await teacherState();
      await state.setPayoutMethod(const TeacherPayoutMethod(
          channel: PayoutChannel.card, requisites: '•• 4417'));
      await tester.pumpWidget(host(state, PayoutMethodScreen(appState: state)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('payoutOption-cash_center')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('payoutRequisites')), findsNothing);
      await tester.tap(find.byKey(const Key('savePayoutMethod')));
      await tester.pumpAndSettle();
      expect(state.payoutMethod.channel, PayoutChannel.cashCenter);
      expect(state.payoutMethod.requisites, '');
    });
  });

  group('Схема, помощь, уведомления', () {
    testWidgets('схема выплат: только просмотр, пояснение и кнопка чата',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state, SalarySchemeScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('schemeNote')), findsOneWidget);
      expect(find.byKey(const Key('schemeCard-0')), findsOneWidget);
      expect(find.text('Действует'), findsWidgets);
      expect(find.text('Написать администратору'), findsOneWidget);
      expect(find.byType(TextField), findsNothing,
          reason: 'схема не редактируется');
    });

    testWidgets('помощь: вопрос раскрывается', (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state, TeacherHelpScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('helpAnswer-0')), findsNothing);
      await tester.tap(find.byKey(const Key('helpItem-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('helpAnswer-0')), findsOneWidget);
      expect(find.text('Написать администратору'), findsOneWidget);
    });

    testWidgets('уведомления: переключатель сохраняется на устройстве',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(
          host(state, TeacherNotificationSettingsScreen(appState: state)));
      await tester.pumpAndSettle();
      final sw = find.byKey(const Key('notifSwitch-payroll'));
      expect(tester.widget<Switch>(sw).value, isFalse);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveNotifSettings')));
      await tester.pumpAndSettle();
      final prefs = await state.loadTeacherNotificationPrefs();
      expect(prefs.isOn(TeacherNotifTopic.payroll), isTrue);
      expect(prefs.isOn(TeacherNotifTopic.lessonStart), isTrue);
    });

    testWidgets(
        'выход: сообщение про неотправленные отметки только при очереди',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester
          .pumpWidget(host(state, TeacherLogoutScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(
          find.text(
              'Неотправленные отметки сохранятся на устройстве и уйдут при следующем входе.'),
          findsOneWidget);
      expect(find.byKey(const Key('logoutPending')), findsNothing);
    });
  });

  group('«Напомнить не открывшим»', () {
    testWidgets('mock: кнопка активна и срабатывает один раз', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: RemindUnopenedButton(count: 3)),
      ).wrapL10n());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remind-unavailable')), findsNothing);
      await tester.tap(find.byKey(const Key('remind-unopened')));
      await tester.pump();
      expect(find.textContaining('3'), findsWidgets);
    });

    testWidgets('API: кнопка отключена, есть пояснение «Недоступно»',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: RemindUnopenedButton(count: 3, available: false)),
      ).wrapL10n());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remind-unavailable')), findsOneWidget);
      expect(find.textContaining('Недоступно'), findsOneWidget);
      await tester.tap(find.byKey(const Key('remind-unopened')));
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}

extension on MaterialApp {
  Widget wrapL10n() => MaterialApp(
        builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
        home: home,
      );
}
