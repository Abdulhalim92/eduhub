import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/points/points_limit.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/groups_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Лимит баллов группы и групповое начисление (LRN-TCH-040): N × X <= остаток.
void main() {
  group('логика лимита', () {
    test('сумма и максимум на ученика', () {
      expect(batchTotal(5, 20), 100);
      expect(maxPerStudent(380, 5), 76);
      expect(maxPerStudent(380, 0), 0);
      expect(maxPerStudent(0, 5), 0);
      expect(maxPerStudent(-3, 2), 0);
      expect(maxPerStudent(7, 3), 2, reason: 'остаток от деления не округляется вверх');
    });

    test('проверка: порядок выбор → значение → лимит', () {
      BatchCheck c(int n, int x, int r) =>
          checkBatch(students: n, perStudent: x, remaining: r);
      expect(c(0, 10, 100), BatchCheck.noStudents);
      expect(c(0, 0, 100), BatchCheck.noStudents, reason: 'сначала выбор');
      expect(c(3, 0, 100), BatchCheck.badAmount);
      expect(c(3, 10001, 100000), BatchCheck.badAmount);
      expect(c(3, 34, 100), BatchCheck.overLimit);
      expect(c(3, 33, 100), BatchCheck.ok);
      expect(c(4, 25, 100), BatchCheck.ok, reason: 'ровно в лимит — можно');
      expect(c(1, 1, 0), BatchCheck.overLimit);
    });
  });

  group('экран группы', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    Future<AppState> teacherState() async {
      final state = AppState();
      await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ));
      return state;
    }

    Future<void> open(WidgetTester tester, AppState state, TeacherGroup g) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // L10n над MaterialApp, как в приложении: нижние листы живут в оверлее навигатора.
      await tester.pumpWidget(L10n(
        strings: state.strings,
        child: MaterialApp(home: GroupDetailScreen(appState: state, group: g)),
      ));
      await tester.pumpAndSettle();
    }

    TeacherGroup group10(AppState s) => s.groups.firstWhere((g) => g.id == 10);

    testWidgets('групповое начисление: сумма N × X, лимит и успех', (tester) async {
      final state = await teacherState();
      final g = group10(state);
      final n = g.students.length;
      expect(n, greaterThan(1));
      await open(tester, state, g);

      await tester.tap(find.byKey(const Key('batchGrantButton')));
      await tester.pumpAndSettle();

      // Все выбраны, кнопка выключена: нет причины.
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('batchSubmit'))).onPressed,
          isNull);

      await tester.enterText(find.byKey(const Key('batchReason')), 'Командная работа на уроке');
      // Сверх лимита: 380 / n + 1 на каждого.
      final over = 380 ~/ n + 1;
      await tester.enterText(find.byKey(const Key('batchAmount')), '$over');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('batchProblem')), findsOneWidget);
      expect(find.textContaining('Не хватает лимита'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('batchSubmit'))).onPressed,
          isNull);

      // Ровно в лимит или ниже — разрешено.
      const ok = 10;
      await tester.enterText(find.byKey(const Key('batchAmount')), '$ok');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('batchProblem')), findsNothing);
      expect(find.textContaining('$n × $ok = ${n * ok} б.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('batchSubmit')));
      await tester.pumpAndSettle();

      final budget = await state.getPointBudget(10);
      expect(budget.spent, 120 + n * ok);
      expect(budget.remaining, 380 - n * ok);
      expect(find.textContaining('Начислено ${n * ok} б.'), findsOneWidget);
    });

    testWidgets('получатели: «Снять выбор» блокирует, выбранные считаются',
        (tester) async {
      final state = await teacherState();
      final g = group10(state);
      await open(tester, state, g);
      await tester.tap(find.byKey(const Key('batchGrantButton')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('batchReason')), 'Хорошая работа');
      await tester.enterText(find.byKey(const Key('batchAmount')), '5');

      await tester.tap(find.byKey(const Key('batchClear')));
      await tester.pumpAndSettle();
      expect(find.text('Выберите хотя бы одного ученика'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('batchSubmit'))).onPressed,
          isNull);

      await tester.tap(find.byKey(Key('batch-student-${g.students.first.id}')));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 × 5 = 5 б.'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('batchSubmit'))).onPressed,
          isNotNull);
    });

    testWidgets('лимит исчерпан: кнопка недоступна, сообщение видно', (tester) async {
      final state = await teacherState();
      final g = group10(state);
      await state.grantPoints(
          groupId: 10,
          studentId: g.students.first.id,
          amount: 380,
          reason: 'Исчерпываем лимит');
      expect((await state.getPointBudget(10)).remaining, 0);

      await open(tester, state, state.groups.firstWhere((x) => x.id == 10));
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('batchGrantButton'))).onPressed,
          isNull);
      expect(find.byKey(const Key('limitExhausted')), findsOneWidget);
    });

    test('сервер: N × X сверх лимита отклоняется и ничего не списывает', () async {
      final repo = MockEduRepository();
      final before = await repo.getPointBudget(centerId: 1, groupId: 10, token: 't');
      await expectLater(
        () => repo.grantPointsBatch(
          centerId: 1,
          groupId: 10,
          studentIds: const [1, 2, 3],
          amountPerStudent: 200,
          reason: 'Слишком много',
          token: 't',
        ),
        throwsA(anything),
      );
      final after = await repo.getPointBudget(centerId: 1, groupId: 10, token: 't');
      expect(after.remaining, before.remaining);
      expect(after.spent, before.spent);
    });
  });
}
