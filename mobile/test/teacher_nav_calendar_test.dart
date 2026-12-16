import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/pill_chips.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_scheme_screen.dart';
import 'package:liniya_mobile/features/teacher/schedule_calendar_screen.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';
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

  void viewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('чипы в Wrap занимают ширину содержимого, а не всю строку',
      (tester) async {
    viewport(tester);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            children: [
              for (final l in const ['Все', 'Запланирован', 'Проведён'])
                LiniyaPillChip(key: Key('chip-$l'), label: l),
            ],
          ),
        ),
      ),
    ));
    final first = tester.getRect(find.byKey(const Key('chip-Все')));
    final second = tester.getRect(find.byKey(const Key('chip-Запланирован')));
    expect(first.width, lessThan(120));
    expect(second.top, first.top, reason: 'чипы стоят в одной строке');
  });

  testWidgets('кнопка календаря в шапке открывает расписание, меню видно',
      (tester) async {
    viewport(tester);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    for (final tab in [
      state.strings.tabMyDay,
      state.strings.tabGroups,
      state.strings.tabChats,
      state.strings.tabMaterials,
      state.strings.incomeTitle,
    ]) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('headerCalendar')), findsOneWidget,
          reason: 'календарь рядом с колокольчиком на вкладке $tab');
      expect(find.byKey(const Key('headerBell')), findsOneWidget,
          reason: 'колокольчик на вкладке $tab');
      expect(find.byKey(const Key('headerProfile')), findsOneWidget,
          reason: 'аватар профиля на вкладке $tab');
    }

    await tester.tap(find.byKey(const Key('headerCalendar')));
    await tester.pumpAndSettle();
    expect(find.byType(ScheduleCalendarScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('пункт меню показывает главную страницу вкладки', (tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    final s = state.strings;

    // «Доходы»: открываем «Схему выплат» внутри вкладки.
    await tester.tap(find.text(s.incomeTitle).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openScheme')));
    await tester.pumpAndSettle();
    expect(find.byType(SalarySchemeScreen), findsOneWidget);

    await tester.tap(find.text(s.tabGroups).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.incomeTitle).last);
    await tester.pumpAndSettle();
    expect(find.byType(SalarySchemeScreen), findsNothing,
        reason: 'возврат на вкладку открывает её главную страницу');
    expect(find.byType(SalaryIncomeScreen), findsOneWidget);
    expect(find.byKey(const Key('openScheme')), findsOneWidget);
  });
}
