import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/design.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/group_detail_widgets.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_payouts_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_header_parts.dart';
import 'package:liniya_mobile/features/teacher/teacher_tabs.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';
import 'package:liniya_mobile/l10n/teacher_profile_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> teacherState() async {
  final state = AppState();
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  void viewport(WidgetTester tester, {double w = 390, double h = 844}) {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  List<String> menuLabels(WidgetTester tester) => tester
      .widgetList<NavigationDestination>(find.byType(NavigationDestination))
      .map((d) => d.label)
      .toList();

  group('нижнее меню и вкладка «Доходы»', () {
    testWidgets('пять вкладок в нужном порядке, «Профиля» в меню нет',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      final s = state.strings;

      expect(menuLabels(tester),
          [s.tabMyDay, s.tabGroups, s.tabChats, s.tabMaterials, s.incomeTitle]);
      expect(menuLabels(tester), isNot(contains(s.tabProfile)));
      expect(kTeacherTabIncome, 4);
    });

    testWidgets('вкладка «Доходы»: без «назад», с итогом и «Историей выплат»',
        (tester) async {
      viewport(tester, h: 2600);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.payments_outlined));
      await tester.pumpAndSettle();

      expect(find.byType(SalaryIncomeScreen), findsOneWidget);
      expect(find.byKey(const Key('headerBack')), findsNothing);
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
      expect(find.byKey(const Key('headerCalendar')), findsOneWidget);
      expect(find.byKey(const Key('headerProfile')), findsOneWidget);

      final history = find.byKey(const Key('openPayoutHistory'));
      await tester.ensureVisible(history);
      await tester.pumpAndSettle();
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.byType(SalaryPayoutsScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('кнопки доходов на 360 px: подписи целы, без переполнения',
        (tester) async {
      viewport(tester, w: 360, h: 2600);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.payments_outlined));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final key in ['openScheme', 'openPayoutMethod', 'openPayoutHistory']) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      final history = state.strings.salaryHistoryTitle;
      expect(find.text(history), findsOneWidget);
      expect(find.text(state.strings.schemeButton), findsOneWidget);
    });

    testWidgets('прошлый месяц открывается с «назад» (не вкладка)',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: SalaryIncomeScreen(appState: state, year: 2026, month: 1),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('headerBack')), findsOneWidget);
      expect(find.byKey(const Key('headerProfile')), findsNothing);
    });

    testWidgets('плитка «начислено» на «Моём дне» открывает вкладку «Доходы»',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      final tile = find.byKey(const Key('kpiMonthSalary'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();

      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
          kTeacherTabIncome);
      expect(find.byType(SalaryIncomeScreen), findsOneWidget);
      expect(find.byKey(const Key('headerBack')), findsNothing);
    });
  });

  group('профиль по аватару', () {
    testWidgets('аватар открывает профиль с «назад», меню видно',
        (tester) async {
      viewport(tester, h: 2600);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('headerProfile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profileName')), findsOneWidget);
      expect(find.byKey(const Key('headerBack')), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byKey(const Key('profileIncomeCard')), findsNothing);
      expect(find.byKey(const Key('incomeTile')), findsNothing);

      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profileName')), findsNothing);
      expect(find.byKey(const Key('headerProfile')), findsOneWidget);
    });

    testWidgets('бейдж на аватаре показывает число приглашений',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      final n = state.pendingStaffInvitationsCount;
      expect(n, greaterThan(0));
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      expect(
          find.descendant(
              of: find.byKey(const Key('headerProfile')),
              matching: find.text('$n')),
          findsOneWidget);
    });

    testWidgets('три значка в шапке на 360 и 390 px без переполнения',
        (tester) async {
      for (final w in [360.0, 390.0]) {
        viewport(tester, w: w);
        final state = await teacherState();
        await tester.pumpWidget(LiniyaApp(appState: state));
        await tester.pumpAndSettle();
        final s = state.strings;
        for (final tab in [
          s.tabMyDay,
          s.tabGroups,
          s.tabChats,
          s.tabMaterials,
          s.incomeTitle,
        ]) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$tab на $w px');
          final right = tester
              .getRect(find.byKey(const Key('headerProfile')))
              .right;
          expect(right, lessThanOrEqualTo(w), reason: '$tab на $w px');
        }
      }
    });

    testWidgets('«в очереди N» и три значка помещаются в шапке на 360 px',
        (tester) async {
      viewport(tester, w: 360);
      final outbox = Outbox(store: MemoryOutboxStore());
      final state = AppState(
        initialRepository: MockEduRepository(),
        initialMode: DataMode.api,
        preferences: AppPreferences(sessionStore: MemorySessionStore()),
        outbox: outbox,
      )..debugSetSession(const MobileSession(
          accountId: 7,
          phone: '+992900000000',
          name: 'Т',
          tenantId: 3,
          tenantName: 'Центр',
          role: 'teacher',
          token: 'tok',
          refreshToken: '',
        ));
      await outbox.enqueue(OutboxOp(
        id: 'k1',
        kind: OutboxKind.attendance,
        accountId: 7,
        centerId: 3,
        payload: const {},
        createdAt: DateTime(2026, 1, 1),
      ));
      expect(state.pendingOutboxCount, 1);

      await tester.pumpWidget(MaterialApp(
        theme: buildLiniyaTheme(),
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: Scaffold(
          body: LiniyaMintHeader(
            title: 'Материалы',
            subtitle: 'Сино Академия · Преподаватель',
            actions: [TeacherHeaderActions(appState: state)],
          ),
        ),
      ));
      await tester.pump();

      expect(find.byKey(const Key('headerOutbox')), findsOneWidget);
      expect(find.byKey(const Key('headerProfile')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('вторичные кнопки и «Баллы»', () {
    Future<void> pumpButton(WidgetTester tester, ThemeData theme) =>
        tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: LiniyaButton.secondary(label: 'Схема', onPressed: () {}),
            ),
          ),
        ));

    Material buttonMaterial(WidgetTester tester) => tester.widget<Material>(
        find
            .descendant(
                of: find.byType(LiniyaButton), matching: find.byType(Material))
            .first);

    testWidgets('светлая тема: поверхность и рамка 1.5 px цвета бренда',
        (tester) async {
      await pumpButton(tester, buildLiniyaTheme());
      final m = buttonMaterial(tester);
      expect(m.color, LiniyaColors.surface);
      final shape = m.shape! as RoundedRectangleBorder;
      expect(shape.side.width, 1.5);
      expect(shape.side.color, LiniyaColors.brand);
      expect(shape.borderRadius, BorderRadius.circular(LiniyaRadii.button));
      final text = tester.widget<Text>(find.text('Схема'));
      expect(text.style!.color, LiniyaColors.brand);
    });

    testWidgets('тёмная тема: токены dark*', (tester) async {
      await pumpButton(tester, buildLiniyaDarkTheme());
      final m = buttonMaterial(tester);
      expect(m.color, LiniyaColors.darkSurface);
      final shape = m.shape! as RoundedRectangleBorder;
      expect(shape.side.color, LiniyaColors.darkBrand);
      expect(shape.side.width, 1.5);
    });

    testWidgets('основная кнопка без рамки', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildLiniyaTheme(),
        home: Scaffold(body: LiniyaButton(label: 'Ок', onPressed: () {})),
      ));
      final m = buttonMaterial(tester);
      expect((m.shape! as RoundedRectangleBorder).side, BorderSide.none);
    });

    testWidgets('строка ученика: «Баллы: N» вместо «Баланс»', (tester) async {
      for (final (locale, expected) in [
        (AppLocale.ru, 'Баллы: 120'),
        (AppLocale.tg, 'Баллҳо: 120'),
        (AppLocale.en, 'Points: 120'),
      ]) {
        final state = await teacherState();
        state.setLocale(locale);
        await tester.pumpWidget(MaterialApp(
          theme: buildLiniyaTheme(),
          builder: (_, w) => L10n(strings: state.strings, child: w!),
          home: Scaffold(
            body: GroupRosterRow(
              student: const GroupStudent(id: 1, name: 'Алишер', coin: 120),
              attendancePct: 90,
              onTap: () {},
              onGrantPoints: () {},
            ),
          ),
        ));
        expect(find.text(expected), findsOneWidget, reason: '$locale');
        expect(find.textContaining('Баланс'), findsNothing);
      }
    });
  });
}
