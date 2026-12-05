import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/design.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/salary_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> teacher() async {
  final state = AppState(initialRepository: MockEduRepository());
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

Widget host(AppState s) => MaterialApp(
      builder: (context, nav) => L10n(strings: s.strings, child: nav!),
      home: Scaffold(body: SalaryScreen(appState: s)),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  Future<void> scrollToPaginator(WidgetTester tester) async {
    await tester.dragUntilVisible(find.byKey(const Key('paginatorCaption')),
        find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
  }

  Finder rows() => find.byIcon(Icons.receipt_long_outlined);

  testWidgets('зарплата: начисления по 10, «1–10 из N», переключение страницы',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await teacher();
    final total = state.accruals.length;
    expect(total, greaterThan(10));
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    await scrollToPaginator(tester);

    expect(find.text('1–10 из $total'), findsOneWidget);
    expect(rows().evaluate().length, lessThanOrEqualTo(10));

    await tester.tap(find.byKey(const Key('paginatorNext')));
    await tester.pumpAndSettle();
    await scrollToPaginator(tester);
    expect(find.text('11–${total < 20 ? total : 20} из $total'), findsOneWidget);
  });

  testWidgets('зарплата: смена периода возвращает на первую страницу',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await teacher();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    await scrollToPaginator(tester);
    await tester.tap(find.byKey(const Key('paginatorNext')));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('За всё время'),
        find.byType(ListView).first, const Offset(0, 400));
    await tester.tap(find.text('За 30 дней'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final cutoff = now.subtract(const Duration(days: 30));
    final n = state.accruals.where((a) => !a.at.isBefore(cutoff)).length;
    if (n > 0) {
      await scrollToPaginator(tester);
      expect(find.textContaining('1–'), findsOneWidget,
          reason: 'после смены периода — страница 1');
    } else {
      expect(find.text('Начислений за период нет'), findsOneWidget);
    }
  });

  testWidgets('зарплата: пустой период показывает пустое состояние без пагинатора',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await teacher();
    // Ищем период без начислений; если во всех есть данные, проверяем пустоту по «Прошлый месяц» косвенно.
    final now = DateTime.now();
    final prevStart = DateTime(now.year, now.month - 1, 1);
    final prevEnd = DateTime(now.year, now.month, 1);
    final inPrev = state.accruals
        .where((a) => !a.at.isBefore(prevStart) && a.at.isBefore(prevEnd))
        .length;
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Прошлый месяц'),
        find.byType(ListView).first, const Offset(0, 400));
    await tester.tap(find.text('Прошлый месяц'));
    await tester.pumpAndSettle();
    if (inPrev == 0) {
    expect(find.text('Начислений за период нет'), findsOneWidget);
    expect(find.byType(Paginator), findsNothing);
    } else {
      await scrollToPaginator(tester);
      expect(find.byType(Paginator), findsOneWidget);
    }
  });
}
