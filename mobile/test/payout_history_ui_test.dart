import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_payouts_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_profile_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> teacherState({MockEduRepository? repo}) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

Widget host(AppState s, {ThemeData? theme}) => MaterialApp(
    theme: theme ?? buildLiniyaTheme(),
    builder: (_, w) => L10n(strings: s.strings, child: w!),
    home: SalaryPayoutsScreen(appState: s));

class _ApiLikeRepo extends MockEduRepository {
  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('выплаты');
}

class _FailingRepo extends MockEduRepository {
  bool fail = true;
  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    if (fail && fromDate != null) throw StateError('сеть');
    return super.listSalaryAccruals(
        centerId: centerId,
        teacherId: teacherId,
        fromDate: fromDate,
        toDate: toDate,
        token: token);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  void viewport(WidgetTester tester, {double w = 390, double h = 2600}) {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> openChip(WidgetTester tester, String chip) async {
    await tester.ensureVisible(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String chip, String option) async {
    await openChip(tester, chip);
    await tester.tap(find.byKey(Key(option)));
    await tester.pumpAndSettle();
  }

  DateTime prevMonth() {
    final n = DateTime.now();
    return DateTime(n.year, n.month - 1, 1);
  }

  /// Значения колонок «начислено → к выплате → выплачено» строки месяца.
  List<String> flowValues(WidgetTester tester, String tag) {
    final texts = find
        .descendant(
            of: find.byKey(Key('payoutFlow-$tag')), matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data!)
        .toList();
    // Пары «подпись, сумма».
    return [for (var i = 1; i < texts.length; i += 2) texts[i]];
  }

  testWidgets('строка: «начислено → к выплате → выплачено», способ и статус',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';
    expect(find.byKey(Key('payoutMonth-$tag')), findsOneWidget);
    final values = flowValues(tester, tag);
    expect(values.length, 3);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsWidgets);
    expect(find.text('Начислено'), findsWidgets);
    expect(find.text('К выплате'), findsWidgets);
    expect(find.text('Выплачено'), findsWidgets);
    expect(find.textContaining('наличными в центре'), findsWidgets);
    expect(find.byKey(Key('payoutStatus-$tag')), findsOneWidget);
    // Текущий месяц без выплаты: «Выплата ещё не проведена».
    expect(find.text('Выплата ещё не проведена'), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('аккордеон: раскрывается в разбивку по схемам и сворачивается',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';

    expect(find.byKey(Key('payoutDetails-$tag')), findsNothing);
    await tester.tap(find.byKey(Key('payoutToggle-$tag')));
    await tester.pumpAndSettle();
    final details = find.byKey(Key('payoutDetails-$tag'));
    expect(details, findsOneWidget);
    for (final t in [
      'Разбивка по схемам',
      'Премии',
      'Аванс',
      'Штрафы',
      'Итого к выплате',
      'Выплаты центра'
    ]) {
      expect(
          find.descendant(of: details, matching: find.text(t)), findsOneWidget,
          reason: t);
    }
    // Схемы месяца: хотя бы фиксированная есть в демо-данных центра.
    expect(
        find.descendant(
            of: details, matching: find.text('Фиксированная ставка')),
        findsOneWidget);
    expect(find.byKey(Key('payoutOpenStatement-$tag')), findsOneWidget);

    await tester.tap(find.byKey(Key('payoutToggle-$tag')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('payoutDetails-$tag')), findsNothing);
  });

  testWidgets(
      '«Открыть ведомость месяца» открывает ведомость того же месяца и центра',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';
    await tester.tap(find.byKey(Key('payoutToggle-$tag')));
    await tester.pumpAndSettle();
    final open = find.byKey(Key('payoutOpenStatement-$tag'));
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byType(SalaryIncomeScreen), findsOneWidget);
    expect(find.byKey(const Key('headerBack')), findsOneWidget);
    expect(find.text(state.strings.statementArchiveTitle), findsOneWidget);
    expect(find.byKey(const Key('statementStatus')), findsOneWidget);
  });

  testWidgets(
      'фильтр схемы: начислено по схеме меняется, выплачено нет, есть подпись',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';
    final before = flowValues(tester, tag);
    expect(find.byKey(const Key('historySchemeNote')), findsOneWidget);
    expect(
        find.textContaining('выплата за месяц — одна сумма'), findsOneWidget);
    expect(find.byKey(Key('payoutWholeMonth-$tag')), findsNothing);

    await pick(
        tester, 'historyChipScheme', 'historyOption-scheme-substitution');
    expect(find.byKey(Key('payoutWholeMonth-$tag')), findsOneWidget);
    expect(find.text('Выплачено: сумма за весь месяц'), findsWidgets);
    final after = flowValues(tester, tag);
    expect(after[0], isNot(before[0]), reason: 'начислено только по замене');
    expect(after[1], before[1], reason: 'к выплате — весь месяц');
    expect(after[2], before[2], reason: 'выплачено — весь месяц');
    expect(find.textContaining('Начислено по схеме «Замены»'), findsWidgets);
  });

  testWidgets('фильтр года: другой год — пусто, текущий — снова строки',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';
    final now = DateTime.now();
    expect(find.text('${now.year}'), findsOneWidget);

    await pick(tester, 'historyChipYear', 'historyOption-year-${now.year - 1}');
    expect(find.text('${now.year - 1}'), findsOneWidget);
    if (p.year != now.year - 1) {
      expect(find.byKey(Key('payoutMonth-$tag')), findsNothing);
      expect(find.byKey(const Key('payoutsEmpty')), findsOneWidget);
    }
    await pick(tester, 'historyChipYear', 'historyOption-year-${now.year}');
    expect(find.byKey(Key('payoutMonth-$tag')), findsOneWidget);
  });

  testWidgets(
      'центры: чип виден, «Все центры» даёт строки по центрам и пагинацию по 10',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('historyChipCenter')), findsOneWidget);

    await pick(tester, 'historyChipCenter', 'historyOption-center-all');
    // Названия центров в строках.
    expect(find.textContaining('Умед Плюс'), findsWidgets);
    final cards = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('payoutMonth-'));
    expect(cards, findsNWidgets(10), reason: 'на странице по 10');
    expect(find.byKey(const Key('paginatorNext')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('paginatorNext')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('paginatorNext')));
    await tester.pumpAndSettle();
    expect(cards, findsWidgets);
    expect(cards.evaluate().length, lessThan(10));
  });

  testWidgets('один центр: чипа центра нет', (tester) async {
    viewport(tester);
    final state = AppState(initialRepository: MockEduRepository());
    state.debugSetSession(const MobileSession(
      accountId: 1,
      phone: '+992905550101',
      name: 'Т',
      tenantId: 1,
      tenantName: 'Сино Академия',
      role: 'teacher',
      teacherId: 1,
      token: 't',
      refreshToken: '',
      memberships: [
        Membership(
            tenantId: 1,
            tenantName: 'Сино Академия',
            role: 'teacher',
            branchId: 11),
      ],
    ));
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('historyChipCenter')), findsNothing);
    expect(find.byKey(const Key('historyChipYear')), findsOneWidget);
    expect(find.byKey(const Key('historyChipScheme')), findsOneWidget);
  });

  testWidgets('режим API: выплаты недоступны, начисления показаны без статуса',
      (tester) async {
    viewport(tester);
    final state = await teacherState(repo: _ApiLikeRepo());
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payoutsUnavailable')), findsOneWidget);
    final p = prevMonth();
    expect(find.byKey(Key('payoutMonth-${p.year}-${p.month}')), findsOneWidget);
    expect(find.byKey(Key('payoutStatus-${p.year}-${p.month}')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ошибка загрузки: «Повторить» перезагружает', (tester) async {
    viewport(tester);
    final repo = _FailingRepo();
    final state = await teacherState(repo: repo);
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payoutsError')), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text(state.strings.retry));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payoutsError')), findsNothing);
    final p = prevMonth();
    expect(find.byKey(Key('payoutMonth-${p.year}-${p.month}')), findsOneWidget);
  });

  testWidgets('меню видно: история открыта из вкладки «Доходы»',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.payments_outlined));
    await tester.pumpAndSettle();
    final history = find.byKey(const Key('openPayoutHistory'));
    await tester.scrollUntilVisible(history, 300,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.ensureVisible(history);
    await tester.pumpAndSettle();
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.byType(SalaryPayoutsScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    // Из истории — в ведомость месяца: меню остаётся.
    final p = prevMonth();
    final tag = '${p.year}-${p.month}';
    await tester.tap(find.byKey(Key('payoutToggle-$tag')));
    await tester.pumpAndSettle();
    final open = find.byKey(Key('payoutOpenStatement-$tag'));
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('headerBack')), findsOneWidget);
  });

  testWidgets(
      'строка фильтров помещается на 360 и 390 px: без прокрутки и скрытых чипов',
      (tester) async {
    for (final w in [360.0, 390.0]) {
      viewport(tester, w: w);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      // Самые длинные подписи: «Все центры» и название схемы.
      await pick(tester, 'historyChipCenter', 'historyOption-center-all');
      await pick(tester, 'historyChipScheme', 'historyOption-scheme-revshare');

      expect(find.byType(SingleChildScrollView), findsNothing,
          reason: 'строка без горизонтальной прокрутки на $w px');
      var prevRight = 0.0;
      for (final k in [
        'historyChipYear',
        'historyChipCenter',
        'historyChipScheme'
      ]) {
        final r = tester.getRect(find.byKey(Key(k)));
        expect(r.left, greaterThanOrEqualTo(prevRight), reason: '$k, $w px');
        expect(r.right, lessThanOrEqualTo(w - 16 + 0.5), reason: '$k, $w px');
        prevRight = r.right;
      }
      expect(find.byKey(const Key('historySchemeNote')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'overflow на $w px');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('360 px, светлая и тёмная тема: без переполнения',
      (tester) async {
    for (final theme in [buildLiniyaTheme(), buildLiniyaDarkTheme()]) {
      viewport(tester, w: 360);
      final state = await teacherState();
      await tester.pumpWidget(host(state, theme: theme));
      await tester.pumpAndSettle();
      await pick(tester, 'historyChipCenter', 'historyOption-center-all');
      await pick(tester, 'historyChipScheme', 'historyOption-scheme-perhead');
      final p = prevMonth();
      final tag = '${p.year}-${p.month}';
      final toggle = find.byKey(Key('payoutToggle-$tag-1'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
