import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/core/salary/income_chart_data.dart';
import 'package:liniya_mobile/core/salary/income_filter.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/income_charts/income_donut_chart.dart';
import 'package:liniya_mobile/features/teacher/income_filter_bar.dart';
import 'package:liniya_mobile/l10n/teacher_income_strings.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:liniya_mobile/state/income_controller.dart';
import 'package:liniya_mobile/state/income_loader.dart';
import 'package:liniya_mobile/state/income_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> teacherState({MockEduRepository? repo}) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

/// Преподаватель с единственным центром: чипа центра быть не должно.
Future<AppState> singleCenterState() async {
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
  return state;
}

Widget host(AppState s, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? buildLiniyaTheme(),
      builder: (_, w) => L10n(strings: s.strings, child: w!),
      home: SalaryIncomeScreen(appState: s, asTab: true),
    );

String money(int dirams) => Dirams.format(dirams, currencyLabel: 'с.');

/// Ожидаемая сводка по фильтру, посчитанная независимо от экрана.
Future<IncomeSummary> expectedSummary(AppState state, IncomeFilter f) async {
  final c = IncomeController(state);
  final data = await loadIncomeData(state, c.requestFor(f));
  c.dispose();
  return buildIncomeSummary(
      filter: f, entries: data.entries, adjustments: data.adjustments);
}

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

  Future<void> pick(WidgetTester tester, String chip, String option) async {
    await tester.ensureVisible(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(option)));
    await tester.pumpAndSettle();
  }

  Future<void> openChip(WidgetTester tester, String chip) async {
    await tester.ensureVisible(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(chip)));
    await tester.pumpAndSettle();
  }

  /// Прокручивает список вкладки (а не горизонтальную строку чипов).
  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 300,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  /// Открывает лист «Фильтры», выбирает группу и (или) схему и применяет.
  Future<void> filterVia(WidgetTester tester,
      {String? scheme, String? group}) async {
    await openChip(tester, 'incomeChipFilters');
    if (group != null) {
      await tester.tap(find.byKey(const Key('incomeFiltersRow-group')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(group)));
      await tester.pumpAndSettle();
    }
    if (scheme != null) {
      await tester.tap(find.byKey(const Key('incomeFiltersRow-scheme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(scheme)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('incomeFiltersApply')));
    await tester.pumpAndSettle();
  }

  String heroAmount(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('incomeHeroAmount'))).data!;

  group('панель фильтров', () {
    testWidgets('чипы: период, центр, «Фильтры»; «Сбросить» нет по умолчанию',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      for (final k in [
        'incomeChipPeriod',
        'incomeChipCenter',
        'incomeChipFilters'
      ]) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      // Группа и схема — внутри листа «Фильтры», отдельных чипов нет.
      expect(find.byKey(const Key('incomeChipGroup')), findsNothing);
      expect(find.byKey(const Key('incomeChipScheme')), findsNothing);
      expect(find.byKey(const Key('incomeFiltersCount')), findsNothing);
      final now = DateTime.now();
      expect(find.text('${state.strings.monthLong(now.month)} ${now.year}'),
          findsWidgets);
      expect(find.text('Сино Академия'), findsWidgets);
      expect(find.byKey(const Key('incomeResetFilters')), findsNothing);
      // Вид как раньше: плашка статуса, итог, кнопки.
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
      expect(find.byKey(const Key('statementTotals')), findsOneWidget);
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
      expect(find.byKey(const Key('openPayoutHistory')), findsOneWidget);
    });

    testWidgets('один центр — чипа центра нет', (tester) async {
      viewport(tester);
      final state = await singleCenterState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('incomeChipCenter')), findsNothing);
      expect(find.byKey(const Key('incomeChipPeriod')), findsOneWidget);
      expect(find.byKey(const Key('incomeChipFilters')), findsOneWidget);
      await openChip(tester, 'incomeChipFilters');
      expect(find.byKey(const Key('incomeFiltersRow-center')), findsNothing,
          reason: 'в листе центра тоже нет');
      expect(find.byKey(const Key('incomeFiltersRow-period')), findsOneWidget);
      expect(find.byKey(const Key('incomeFiltersRow-group')), findsOneWidget);
      expect(find.byKey(const Key('incomeFiltersRow-scheme')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'схема: суммы меняются, ручные записи и итог скрыты, «Сбросить» возвращает вид',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await filterVia(tester, scheme: 'incomeOption-scheme-fixed');

      final now = DateTime.now();
      final f =
          IncomeFilter.initial(now, 1).copyWith(scheme: IncomeScheme.fixed);
      final exp = await expectedSummary(state, f);
      expect(exp.accruedDirams, greaterThan(0));
      expect(heroAmount(tester), money(exp.accruedDirams));
      expect(find.text('Начислено за период'), findsOneWidget);
      expect(find.byKey(const Key('incomeAccrualOnlyNote')), findsOneWidget);
      expect(find.text('Группа и схема влияют только на начисления'),
          findsOneWidget);
      expect(find.byKey(const Key('statementStatus')), findsNothing);
      expect(find.byKey(const Key('statementTotals')), findsNothing);
      expect(find.byKey(const Key('incomePeriodTotals')), findsNothing);
      expect(find.byKey(const Key('noManualRecords')), findsNothing);
      expect(find.byKey(const Key('incomeResetFilters')), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(const Key('incomeFiltersCount'))).data,
          '1');

      await tester.tap(find.byKey(const Key('incomeResetFilters')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('incomeResetFilters')), findsNothing);
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
      expect(find.byKey(const Key('incomeFiltersCount')), findsNothing);
    });

    testWidgets('группа: только начисления группы', (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      const groupId = 10;
      await filterVia(tester, group: 'incomeOption-group-$groupId');

      final f =
          IncomeFilter.initial(DateTime.now(), 1).copyWith(groupId: groupId);
      final exp = await expectedSummary(state, f);
      expect(heroAmount(tester), money(exp.accruedDirams));
      expect(find.byKey(const Key('incomeAccrualOnlyNote')), findsOneWidget);
      // Название группы видно в строках начислений.
      expect(find.text('Python Junior A2'), findsWidgets);
    });

    testWidgets('период «Квартал»: итоги за период без плашки статуса',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await openChip(tester, 'incomeChipPeriod');
      await tester.tap(find.byKey(const Key('incomePeriodKind-quarter')));
      await tester.pumpAndSettle();
      // Следующий период — в будущем: стрелка вперёд недоступна для текущего квартала.
      expect(
          tester
              .widget<IconButton>(find.byKey(const Key('incomePeriodNext')))
              .onPressed,
          isNull);
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final q = (now.month - 1) ~/ 3 + 1;
      final f = IncomeFilter(
          period: IncomePeriod.quarter(now.year, q), centerIds: const {1});
      final exp = await expectedSummary(state, f);
      expect(find.text('Итоги за период'), findsOneWidget);
      expect(heroAmount(tester), money(exp.totalDirams!));
      expect(find.byKey(const Key('statementStatus')), findsNothing);
      expect(find.byKey(const Key('statementPayable')), findsNothing);
      expect(find.byKey(const Key('incomePeriodTotals')), findsOneWidget);
      expect(find.byKey(const Key('incomeResetFilters')), findsOneWidget);
    });

    testWidgets(
        'период «Месяц»: стрелка назад меняет месяц, будущее недоступно',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await openChip(tester, 'incomeChipPeriod');
      expect(
          tester
              .widget<IconButton>(find.byKey(const Key('incomePeriodNext')))
              .onPressed,
          isNull);
      await tester.tap(find.byKey(const Key('incomePeriodPrev')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();

      final prev = YearMonth.of(DateTime.now()).plus(-1);
      final f = IncomeFilter(
          period: IncomePeriod.month(prev.year, prev.month),
          centerIds: const {1});
      final exp = await expectedSummary(state, f);
      // Один целый месяц одного центра: ведомость со статусом и «к выплате».
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(const Key('statementPayable'))).data,
          money(exp.payableDirams!));
      expect(find.byKey(const Key('incomeResetFilters')), findsOneWidget);
    });

    testWidgets('центр: «Все центры» суммирует, чип выбора центра меняет суммы',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await pick(tester, 'incomeChipCenter', 'incomeOption-center-all');
      final now = DateTime.now();
      final all = IncomeFilter(
          period: IncomePeriod.currentMonth(now), centerIds: const {1, 2, 3});
      final expAll = await expectedSummary(state, all);
      expect(find.text('Итоги за период'), findsOneWidget);
      expect(heroAmount(tester), money(expAll.totalDirams!));
      expect(find.text('Все центры'), findsOneWidget);
      expect(find.byKey(const Key('statementStatus')), findsNothing);

      await pick(tester, 'incomeChipCenter', 'incomeOption-center-2');
      final two = all.copyWith(centerIds: const {2});
      final expTwo = await expectedSummary(state, two);
      expect(expTwo.accruedDirams, isNot(expAll.accruedDirams));
      // Один центр, один месяц: снова ведомость.
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(const Key('statementPayable'))).data,
          money(expTwo.payableDirams!));
    });

    testWidgets('смена центра сбрасывает группу другого центра',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await filterVia(tester, group: 'incomeOption-group-10');
      expect(find.byKey(const Key('incomeFiltersCount')), findsOneWidget);
      await pick(tester, 'incomeChipCenter', 'incomeOption-center-2');
      expect(find.byKey(const Key('incomeFiltersCount')), findsNothing,
          reason: 'группа другого центра сброшена');
    });

    testWidgets(
        '360 px: панель с четырьмя чипами и «Сбросить» без переполнения',
        (tester) async {
      viewport(tester, w: 360);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await pick(tester, 'incomeChipCenter', 'incomeOption-center-all');
      await filterVia(tester, scheme: 'incomeOption-scheme-perhead');
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('incomeResetFilters')), findsOneWidget);
    });

    testWidgets('режим API: записей и выплат нет — «недоступно», без падения',
        (tester) async {
      viewport(tester);
      final state = await teacherState(repo: _ApiLikeRepo());
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjustmentsUnavailable')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-year');
    });

    testWidgets('ошибка загрузки: «Повторить» перезагружает', (tester) async {
      viewport(tester);
      final repo = _FailingRepo();
      final state = await teacherState(repo: repo);
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('statementError')), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text(state.strings.retry));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('statementError')), findsNothing);
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
    });
  });

  group('чип «Фильтры» и строка чипов', () {
    testWidgets(
        'лист: все фильтры, изменения применяются только кнопкой «Применить»',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await openChip(tester, 'incomeChipFilters');
      for (final k in ['period', 'center', 'group', 'scheme']) {
        expect(find.byKey(Key('incomeFiltersRow-$k')), findsOneWidget,
            reason: k);
      }
      expect(find.byKey(const Key('incomeFiltersApply')), findsOneWidget);
      expect(find.byKey(const Key('incomeFiltersReset')), findsOneWidget);

      // Выбор в листе — черновик: чип и данные не меняются до «Применить».
      await tester.tap(find.byKey(const Key('incomeFiltersRow-scheme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incomeOption-scheme-perhead')));
      await tester.pumpAndSettle();
      expect(find.text('Подушевая'), findsOneWidget,
          reason: 'значение в строке листа');
      expect(find.byKey(const Key('incomeFiltersCount')), findsNothing);
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);

      await tester.tap(find.byKey(const Key('incomeFiltersApply')));
      await tester.pumpAndSettle();
      expect(
          tester.widget<Text>(find.byKey(const Key('incomeFiltersCount'))).data,
          '1');
      expect(find.byKey(const Key('statementStatus')), findsNothing);
    });

    testWidgets(
        'счётчик считает группу и схему вместе; «Сбросить» в листе возвращает умолчание',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();

      await filterVia(tester,
          group: 'incomeOption-group-10',
          scheme: 'incomeOption-scheme-perhead');
      expect(
          tester.widget<Text>(find.byKey(const Key('incomeFiltersCount'))).data,
          '2');

      await openChip(tester, 'incomeChipFilters');
      await tester.tap(find.byKey(const Key('incomeFiltersReset')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incomeFiltersApply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('incomeFiltersCount')), findsNothing);
      expect(find.byKey(const Key('incomeResetFilters')), findsNothing);
      expect(find.byKey(const Key('statementStatus')), findsOneWidget);
    });

    testWidgets(
        'период и центр из листа «Фильтры» применяются вместе с остальным',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await openChip(tester, 'incomeChipFilters');
      await tester.tap(find.byKey(const Key('incomeFiltersRow-center')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incomeOption-center-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incomeFiltersApply')));
      await tester.pumpAndSettle();
      expect(find.text('Все центры'), findsOneWidget);
      expect(find.text('Итоги за период'), findsOneWidget);
    });

    testWidgets(
        'строка помещается на 360 и 390 px: без прокрутки и скрытых чипов',
        (tester) async {
      for (final w in [360.0, 390.0]) {
        viewport(tester, w: w);
        final state = await teacherState();
        await tester.pumpWidget(host(state));
        await tester.pumpAndSettle();
        // Самые длинные подписи: все центры и квартал.
        await pick(tester, 'incomeChipCenter', 'incomeOption-center-all');
        await openChip(tester, 'incomeChipPeriod');
        await tester.tap(find.byKey(const Key('incomePeriodKind-quarter')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('incomePeriodApply')));
        await tester.pumpAndSettle();
        await filterVia(tester,
            group: 'incomeOption-group-10',
            scheme: 'incomeOption-scheme-perhead');

        expect(
            find.descendant(
                of: find.byType(IncomeFilterBar),
                matching: find.byType(SingleChildScrollView)),
            findsNothing,
            reason: 'строка без горизонтальной прокрутки на $w px');
        var prevRight = 0.0;
        for (final k in [
          'incomeChipPeriod',
          'incomeChipCenter',
          'incomeChipFilters'
        ]) {
          final r = tester.getRect(find.byKey(Key(k)));
          expect(r.left, greaterThanOrEqualTo(prevRight),
              reason: '$k не наезжает на соседа, $w px');
          expect(r.right, lessThanOrEqualTo(w - 16 + 0.5),
              reason: '$k в пределах экрана, $w px');
          prevRight = r.right;
        }
        expect(tester.takeException(), isNull, reason: 'overflow на $w px');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets(
        'подпись «Фильтры»: словом на 390 px, значком на 360 px; смысл — в семантике',
        (tester) async {
      final sem = tester.ensureSemantics();
      viewport(tester, w: 390);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const Key('incomeChipFilters')),
              matching: find.text('Фильтры')),
          findsOneWidget);
      viewport(tester, w: 360);
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const Key('incomeChipFilters')),
              matching: find.text('Фильтры')),
          findsNothing);
      expect(find.bySemanticsLabel('Фильтры'), findsOneWidget);
      sem.dispose();
    });
  });

  group('шапка без дубля периода', () {
    testWidgets(
        'ведомость месяца: подзаголовок «Ведомость», месяц только на чипе',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      final month = '${state.strings.monthLong(now.month)} ${now.year}';
      expect(find.text('Ведомость'), findsOneWidget);
      expect(find.text(month), findsOneWidget,
          reason: 'месяц — только на чипе');
      expect(find.textContaining('Ведомость ·'), findsNothing);
      expect(find.textContaining('· ведомость'), findsNothing);
      // Сумма и строка «к выплате · начислено …» остались.
      expect(find.byKey(const Key('statementPayable')), findsOneWidget);
      expect(find.textContaining('к выплате · начислено'), findsOneWidget);
    });

    testWidgets(
        'период и «только начисления»: название один раз, период не повторяется',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-year');
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(find.text('Итоги за период'), findsOneWidget);
      expect(find.text('${now.year}'), findsOneWidget,
          reason: 'год — только на чипе');
      expect(find.byKey(const Key('incomeHeroTitle')), findsNothing);
      await filterVia(tester, scheme: 'incomeOption-scheme-fixed');
      expect(find.text('Начислено за период'), findsOneWidget);
      expect(find.text('Итоги за период'), findsNothing);
    });
  });

  group('«По месяцам»: идущий месяц', () {
    testWidgets(
        'текущий месяц — пунктирный столбец и подпись «идёт месяц»; прошлые без пометки',
        (tester) async {
      viewport(tester);
      final sem = tester.ensureSemantics();
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('incomeMonthBars')));

      final now = DateTime.now();
      final s = state.strings;
      final caption = tester
          .widget<Text>(find.byKey(const Key('incomeMonthCaption')))
          .data!;
      expect(caption,
          startsWith('${s.monthLong(now.month)} ${now.year}, идёт месяц: '));

      // Painter знает, какой столбец идёт: только последний (текущий месяц).
      final paint = tester.widget<CustomPaint>(find
          .descendant(
              of: find.byKey(const Key('incomeMonthBars')),
              matching: find.byType(CustomPaint))
          .first);
      final inProgress = (paint.painter as dynamic).inProgress as List<bool>;
      expect(inProgress, [false, false, false, false, false, true]);

      // Semantics подписи оси: «Декабрь 2026, идёт месяц: 145 с.», прошлые — без пометки.
      expect(find.bySemanticsLabel(RegExp(r', идёт месяц: ')), findsNWidgets(2),
          reason: 'подпись выбранного столбца и ось');
      final prev = YearMonth.of(now).plus(-1);
      expect(
          find.bySemanticsLabel(
              RegExp('^${s.monthLong(prev.month)} ${prev.year}: ')),
          findsOneWidget);

      // Нажатие на прошлый месяц: подпись без «идёт месяц».
      final rect = tester.getRect(find.byKey(const Key('incomeMonthBars')));
      await tester.tapAt(Offset(rect.left + 5, rect.center.dy));
      await tester.pumpAndSettle();
      expect(
          tester.widget<Text>(find.byKey(const Key('incomeMonthCaption'))).data,
          isNot(contains('идёт месяц')));
      sem.dispose();
    });

    test('подпись «идёт месяц» на ru, tg и en', () {
      expect(
          AppStrings(AppLocale.ru)
              .incomeMonthBarSemantics(2026, 12, 14500, inProgress: true),
          'Декабрь 2026, идёт месяц: 145 с.');
      expect(AppStrings(AppLocale.ru).incomeMonthBarSemantics(2026, 11, 14500),
          'Ноябрь 2026: 145 с.');
      expect(AppStrings(AppLocale.tg).incomeMonthInProgress, 'моҳ идома дорад');
      expect(
          AppStrings(AppLocale.en)
              .incomeMonthBarSemantics(2026, 12, 14500, inProgress: true),
          'December 2026, month in progress: 145 TJS');
    });
  });

  group('диаграммы', () {
    testWidgets('кольцо, легенда с суммами и процентами, полосы групп, месяцы',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      final sem = tester.ensureSemantics();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      // Квартал: данных больше, чем за первые дни месяца.
      await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-quarter');
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('incomeAnalytics')), findsOneWidget);
      expect(find.byKey(const Key('incomeDonut')), findsOneWidget);
      expect(find.text('Из чего складывается доход'), findsOneWidget);

      final now = DateTime.now();
      final f = IncomeFilter(
          period: IncomePeriod.quarter(now.year, (now.month - 1) ~/ 3 + 1),
          centerIds: const {1});
      final exp = await expectedSummary(state, f);
      expect(
          tester.widget<Text>(find.byKey(const Key('incomeDonutTotal'))).data,
          money(exp.accruedDirams));

      // Легенда: цвет, название, сумма, процент; семантика целиком.
      final legend = find.byKey(const Key('incomeLegend-fixed'));
      expect(legend, findsOneWidget);
      expect(find.descendant(of: legend, matching: find.textContaining('%')),
          findsOneWidget);
      expect(
          find.bySemanticsLabel(
              RegExp(r'^Фиксированная ставка: .* с\., \d+%$')),
          findsOneWidget);

      // Проценты сегментов в сумме дают 100.
      var total = 0;
      for (final k in IncomeSliceKind.values) {
        final row = find.byKey(Key('incomeLegend-${k.name}'));
        if (row.evaluate().isEmpty) continue;
        final pct =
            find.descendant(of: row, matching: find.textContaining('%'));
        total += int.parse(tester.widget<Text>(pct).data!.replaceAll('%', ''));
      }
      expect(total, 100);

      // Полосы по группам: топ и сортировка по убыванию.
      final groupBars = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('incomeGroupBar-'));
      expect(groupBars, findsWidgets);
      expect(find.text('По группам'), findsOneWidget);
      // Центры: один центр — блока нет.
      expect(find.text('По центрам'), findsNothing);

      // Месяцы: 6 подписей, подсказка по нажатию.
      expect(find.text('По месяцам'), findsOneWidget);
      expect(find.byKey(const Key('incomeMonthBars')), findsOneWidget);
      final labels = find.byWidgetPredicate((w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('incomeMonthLabel-'));
      expect(labels, findsNWidgets(6));
      await scrollTo(tester, find.byKey(const Key('incomeMonthBars')));
      final before =
          tester.widget<Text>(find.byKey(const Key('incomeMonthCaption'))).data;
      final rect = tester.getRect(find.byKey(const Key('incomeMonthBars')));
      await tester.tapAt(Offset(rect.left + 5, rect.center.dy));
      await tester.pumpAndSettle();
      final after =
          tester.widget<Text>(find.byKey(const Key('incomeMonthCaption'))).data;
      expect(after, isNot(before));
      expect(tester.takeException(), isNull);
      sem.dispose();
    });

    testWidgets('«Все центры»: появляется диаграмма «По центрам»',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await pick(tester, 'incomeChipCenter', 'incomeOption-center-all');
      expect(find.text('По центрам'), findsOneWidget);
      expect(find.byKey(const Key('incomeCenterBar-center-1')), findsOneWidget);
      expect(find.byKey(const Key('incomeCenterBar-center-2')), findsOneWidget);
      // Выбор только двух из трёх — это не «Все центры»: блока нет.
      await pick(tester, 'incomeChipCenter', 'incomeOption-center-2');
      expect(find.text('По центрам'), findsNothing);
    });

    testWidgets('удержания (аванс, штрафы) — подпись под кольцом, не сегмент',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-year');
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('incomeDeductions')), findsOneWidget);
      expect(find.textContaining('Удержано: аванс'), findsOneWidget);
      // Премии есть в демо-данных центра 1: отдельный сегмент.
      expect(find.byKey(const Key('incomeLegend-bonus')), findsOneWidget);
      expect(find.byKey(const Key('incomeLegend-advance')), findsNothing);
    });

    testWidgets('при фильтре схемы премий и удержаний в диаграмме нет',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-year');
      await tester.tap(find.byKey(const Key('incomePeriodApply')));
      await tester.pumpAndSettle();
      await filterVia(tester, scheme: 'incomeOption-scheme-perhead');
      expect(find.byKey(const Key('incomeLegend-bonus')), findsNothing);
      expect(find.byKey(const Key('incomeDeductions')), findsNothing);
      expect(find.byKey(const Key('incomeLegend-perhead')), findsOneWidget);
      expect(find.byKey(const Key('incomeLegend-fixed')), findsNothing);
    });

    testWidgets('пустой период: «Пока нет начислений за выбранный период»',
        (tester) async {
      viewport(tester);
      final state = await teacherState();
      await tester.pumpWidget(host(state));
      await tester.pumpAndSettle();
      // В текущем месяце замен нет: фильтр даёт ноль начислений.
      await filterVia(tester, scheme: 'incomeOption-scheme-substitution');
      expect(find.byKey(const Key('incomeAnalyticsEmpty')), findsOneWidget);
      expect(
          find.text('Пока нет начислений за выбранный период'), findsWidgets);
      expect(find.byKey(const Key('incomeDonut')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360 px и тёмная тема: диаграммы без переполнения',
        (tester) async {
      for (final theme in [buildLiniyaTheme(), buildLiniyaDarkTheme()]) {
        viewport(tester, w: 360);
        final state = await teacherState();
        await tester.pumpWidget(host(state, theme: theme));
        await tester.pumpAndSettle();
        await pick(tester, 'incomeChipCenter', 'incomeOption-center-all');
        await pick(tester, 'incomeChipPeriod', 'incomePeriodKind-year');
        await tester.tap(find.byKey(const Key('incomePeriodApply')));
        await tester.pumpAndSettle();
        for (final k in ['incomeDonut', 'incomeMonthBars']) {
          await scrollTo(tester, find.byKey(Key(k)));
          expect(find.byKey(Key(k)), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('кольцо: один сегмент — 100%; без удержаний подписи нет',
        (tester) async {
      viewport(tester, w: 360, h: 900);
      final state = await teacherState();
      await tester.pumpWidget(MaterialApp(
        theme: buildLiniyaTheme(),
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: const Scaffold(
          body: IncomeDonutChart(
            slices: [
              IncomeSlice(
                  kind: IncomeSliceKind.fixed,
                  amountDirams: 120000,
                  percent: 100),
            ],
            accruedDirams: 120000,
          ),
        ),
      ));
      expect(find.text('1 200 с.'), findsWidgets);
      expect(find.text('100%'), findsOneWidget);
      expect(find.byKey(const Key('incomeDeductions')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('режим вида соответствует фильтру', (tester) async {
    final state = await teacherState();
    final c = IncomeController(state);
    await c.load();
    final m = IncomeViewModel.build(c.filter, c.data!);
    expect(m.mode, IncomeViewMode.statement);
    c.dispose();
  });
}
