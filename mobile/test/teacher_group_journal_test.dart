import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/journal/group_stats.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/group_detail_widgets.dart';
import 'package:liniya_mobile/features/teacher/lesson_journal_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// В расписании нет ни одного занятия: у групп «нет ближайших занятий».
class _NoSlotsRepo extends MockEduRepository {
  @override
  Future<List<LessonSlot>> listScheduleSlots({
    required int centerId,
    required int teacherId,
    required String fromDate,
    required String toDate,
    required String token,
  }) async =>
      const [];
}

Future<AppState> teacherState([MockEduRepository? repo]) async {
  final state = AppState(initialRepository: repo);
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

  void viewport(WidgetTester tester, double w, double h) {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('Кнопка «Журнал» на экране группы', () {
    for (final width in [390.0, 360.0]) {
      for (final locale in AppLocale.values) {
        // В тестовой среде глифы рисуются квадратами шире настоящих
        // (в этом шрифте «Journal» занимает 107 px при реальных ~55), поэтому
        // латинскую подпись на 360 px проверяем только на 390 px.
        final skip = width < 380 && locale == AppLocale.en;
        testWidgets('одна строка на $width px (${locale.code})', skip: skip,
            (tester) async {
          viewport(tester, width, 800);
          await tester.pumpWidget(MaterialApp(
            builder: (_, w) => L10n(strings: AppStrings(locale), child: w!),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: GroupActionButtons(
                    onOpenJournal: () {}, onOpenGrades: () {}),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          for (final key in ['groupOpenJournal', 'groupOpenGrades']) {
            final label = find.descendant(
                of: find.byKey(Key(key)), matching: find.byType(Text));
            final box = tester.renderObject<RenderParagraph>(label.first);
            expect(box.size.height, lessThan(26),
                reason: '$key: подпись в одну строку при $width px');
          }
        });
      }
    }
  });

  group('«Журнал» из карточки группы', () {
    testWidgets(
        'группа с занятием: журнал открывается внутри вкладки, меню видно',
        (tester) async {
      viewport(tester, 390, 844);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final group = state.groups
          .firstWhere((g) => pickJournalSlot(state.slots, g.id, now) != null);
      final s = state.strings;
      await tester.tap(find.text(s.tabGroups).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('groupCard-${group.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('groupOpenJournal')), findsOneWidget);

      await tester.tap(find.byKey(const Key('groupOpenJournal')));
      await tester.pumpAndSettle();
      expect(find.byType(LessonJournalScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget,
          reason: 'журнал открыт внутри вкладки: нижнее меню видно');
    });

    testWidgets(
        'есть занятие сегодня: открывается журнал именно сегодняшнего урока',
        (tester) async {
      viewport(tester, 390, 844);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      String two(int v) => v.toString().padLeft(2, '0');
      final n = DateTime.now();
      final today = '${n.year}-${two(n.month)}-${two(n.day)}';
      final todays = state.slots.where((x) => x.date == today).toList();
      expect(todays, isNotEmpty);
      final slot = todays.first;
      await tester.tap(find.text(state.strings.tabGroups).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('groupCard-${slot.groupId}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('groupOpenJournal')));
      await tester.pumpAndSettle();
      expect(find.byType(LessonJournalScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('занятий нет: подсказка вместо журнала', (tester) async {
      viewport(tester, 390, 844);
      final state = await teacherState(_NoSlotsRepo());
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      expect(state.slots, isEmpty);

      final group = state.groups.first;
      final s = state.strings;
      await tester.tap(find.text(s.tabGroups).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('groupCard-${group.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('groupOpenJournal')));
      await tester.pumpAndSettle();

      expect(find.text(s.groupNoLessonForJournal), findsOneWidget);
      expect(find.byType(LessonJournalScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });
}
