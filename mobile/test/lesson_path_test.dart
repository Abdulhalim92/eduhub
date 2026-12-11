import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/gamification/lesson_path_logic.dart';
import 'package:liniya_mobile/core/grading/quiz_models.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _loginAs(String role, {SessionStore? sessionStore}) async {
  final state = AppState(
    preferences: AppPreferences(sessionStore: sessionStore),
  );
  await state.verifyOtp(
    MockEduRepository.demoPhone,
    MockEduRepository.demoOtp,
  );
  final membership = state.pendingMemberships.firstWhere((m) => m.role == role);
  await state.selectMembership(membership);
  return state;
}

ContentItem _item(
  int id, {
  int topicId = 1,
  ContentKind kind = ContentKind.material,
  String title = 'Шаг',
  PublishStatus status = PublishStatus.published,
  int order = 1,
  DateTime? openAt,
  int? quizId,
}) {
  return ContentItem(
    id: id,
    topicId: topicId,
    kind: kind,
    title: title,
    status: status,
    order: order,
    openAt: openAt,
    quizId: quizId,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  group('LessonPathEngine (чистая логика)', () {
    final now = DateTime(2026, 12, 7, 12);

    test('ученик: фильтрация скрытых, линейная блокировка и перенос current', () {
      final topics = [
        Topic(
          id: 2,
          groupId: 10,
          groupName: 'Python',
          courseName: 'Курс',
          title: 'Второй юнит',
          order: 2,
          sequentialUnlock: false,
          items: [
            _item(21, topicId: 2, title: 'Итоговый тест', kind: ContentKind.quiz),
          ],
        ),
        Topic(
          id: 1,
          groupId: 10,
          groupName: 'Python',
          courseName: 'Курс',
          title: 'Первый юнит',
          order: 1,
          sequentialUnlock: true,
          items: [
            _item(11, topicId: 1, title: 'Конспект', order: 1),
            _item(12,
                topicId: 1,
                title: 'Практика',
                kind: ContentKind.assignment,
                order: 2),
            _item(13,
                topicId: 1,
                title: 'Черновик',
                status: PublishStatus.draft,
                order: 3),
            _item(14,
                topicId: 1,
                title: 'Будущий шаг',
                openAt: now.add(const Duration(days: 2)),
                order: 4),
            _item(15,
                topicId: 1,
                title: 'Финал темы',
                kind: ContentKind.quiz,
                order: 5),
          ],
        ),
      ];

      // 0 завершено: шаг 11 — current, шаги 12 и 15 заблокированы, шаг 21 — available (другой несеквенц. юнит).
      final s0 = LessonPathEngine.buildStudentPath(
        topics: topics,
        completedItemIds: const {},
        now: now,
      );
      expect(s0.units.length, 2);
      expect(s0.units.first.topic.id, 1, reason: 'Сортировка по order');
      expect(s0.units.first.hiddenCount, 2);
      expect(s0.totalNodes, 4);
      expect(s0.completedNodes, 0);

      final u1Nodes0 = s0.units.first.nodes;
      expect(u1Nodes0[0].state, PathNodeState.current);
      expect(u1Nodes0[1].state, PathNodeState.locked);
      expect(u1Nodes0[1].lockedByTitle, 'Конспект');
      expect(u1Nodes0[2].state, PathNodeState.locked);
      expect(s0.currentNode?.item.id, 11);

      // Завершаем шаг 11: шаг 11 completed, шаг 12 становится current, шаг 15 ещё locked.
      final s1 = LessonPathEngine.buildStudentPath(
        topics: topics,
        completedItemIds: {11},
        now: now,
      );
      final u1Nodes1 = s1.units.first.nodes;
      expect(u1Nodes1[0].state, PathNodeState.completed);
      expect(u1Nodes1[1].state, PathNodeState.current);
      expect(u1Nodes1[2].state, PathNodeState.locked);
      expect(u1Nodes1[2].lockedByTitle, 'Практика');
      expect(s1.completedNodes, 1);

      // Завершаем весь путь.
      final sAll = LessonPathEngine.buildStudentPath(
        topics: topics,
        completedItemIds: {11, 12, 15, 21},
        now: now,
      );
      expect(sAll.isAllCompleted, true);
      expect(sAll.progress, 1.0);
      expect(sAll.currentNode, isNull);
    });

    test('преподаватель: все статусы видны, подсчёт черновиков и проверок', () {
      final topics = [
        Topic(
          id: 1,
          groupId: 10,
          groupName: 'Python',
          courseName: 'Курс',
          title: 'Функции',
          order: 1,
          items: [
            _item(1, title: 'Слайды', order: 1),
            _item(2,
                title: 'ДЗ', kind: ContentKind.assignment, order: 2),
            _item(3,
                title: 'Скрытый черновик',
                status: PublishStatus.draft,
                order: 3),
          ],
        ),
      ];
      final summary = LessonPathEngine.buildTeacherPath(
        topics: topics,
        progressByItemId: {
          1: ItemProgress(total: 5, opened: 5, submitted: 0, graded: 0),
          2: ItemProgress(total: 5, opened: 4, submitted: 3, graded: 1),
        },
        now: now,
      );
      expect(summary.units.single.nodes.length, 3);
      expect(summary.units.single.draftsCount, 1);
      expect(summary.units.single.toReviewCount, 2);
      expect(summary.completedNodes, 1);
      expect(summary.units.single.nodes[0].state, PathNodeState.completed);
      expect(summary.units.single.nodes[1].state, PathNodeState.current);
      expect(summary.units.single.nodes[2].state, PathNodeState.locked);
    });
  });

  group('AppState & persistence для Пути уроков', () {
    test('завершение шага начисляет XP один раз и сохраняется после restore()',
        () async {
      final sharedStore = MemorySessionStore();
      final state = await _loginAs('student', sessionStore: sharedStore);

      final path0 = state.studentLessonPath();
      expect(path0.units, isNotEmpty);
      expect(path0.units.first.topic.title, 'Циклы for и while');
      expect(path0.units.first.topic.sequentialUnlock, true);

      final firstNode = path0.currentNode!;
      final beforeXp = state.effectiveStudentXp;

      final added = await state.completePathNode(firstNode.item);
      expect(added, true);
      expect(
        state.effectiveStudentXp,
        beforeXp + firstNode.xpReward,
      );

      // Повторное завершение не даёт повторного XP.
      final addedAgain = await state.completePathNode(firstNode.item);
      expect(addedAgain, false);
      expect(
        state.effectiveStudentXp,
        beforeXp + firstNode.xpReward,
      );

      // Второй шаг в последовательном юните теперь разблокирован!
      final path1 = state.studentLessonPath();
      expect(path1.units.first.nodes[0].state, PathNodeState.completed);
      expect(path1.units.first.nodes[1].state, PathNodeState.current);

      // Пересоздание AppState с тем же SessionStore сохраняет пройденный путь.
      final restored = AppState(
        preferences: AppPreferences(sessionStore: sharedStore),
      );
      await restored.restore();
      expect(
        restored.completedPathItemIds.contains(firstNode.item.id),
        true,
      );
      expect(
        restored.studentLessonPath().units.first.nodes[0].state,
        PathNodeState.completed,
      );
    });

    test('сдача квиза курса из пути завершает узел пути и начисляет XP', () async {
      final state = await _loginAs('student');
      final path = state.studentLessonPath();
      final quizNode = path.units.first.nodes
          .firstWhere((n) => n.item.kind == ContentKind.quiz);
      expect(quizNode.item.quizId, isNotNull);

      final test = await state.findCourseTestForPathItem(quizNode.item.quizId!);
      expect(test, isNotNull);

      final beforeXp = state.effectiveStudentXp;
      final score = await state.submitPathCourseQuiz(
        pathItem: quizNode.item,
        test: test!,
        answers: const [
          QuizAnswer(selected: [1]),
          QuizAnswer(selected: [0, 1]),
          QuizAnswer(boolValue: true),
          QuizAnswer(text: 'print'),
          QuizAnswer(text: 'for по последовательности, while по условию'),
        ],
      );
      expect(score.percent, greaterThan(0));
      expect(state.completedPathItemIds.contains(quizNode.item.id), true);
      expect(state.effectiveStudentXp, greaterThan(beforeXp));
    });
  });

  group('UI Пути уроков (ученик и преподаватель)', () {
    void usePhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('ученик 390x844: путь уроков и уровень скрыты из кабинета',
        (tester) async {
      usePhoneViewport(tester);
      final state = await _loginAs('student');
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      // Главная: ни карточки пути уроков, ни уровня с «Исследователь» больше нет.
      expect(find.byKey(const Key('home-lesson-path-card')), findsNothing);
      expect(find.textContaining('Уровень'), findsNothing);
      expect(find.textContaining('Исследователь'), findsNothing);

      // Во вкладке «Учёба» остались только 3 рабочих сегмента: Уроки, ДЗ и Материалы.
      await tester.tap(find.text('Учёба'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('study-segment-schedule')), findsOneWidget);
      expect(find.byKey(const Key('study-segment-hw')), findsOneWidget);
      expect(find.byKey(const Key('study-segment-materials')), findsOneWidget);
      expect(find.byKey(const Key('study-segment-path')), findsNothing);
    });

    testWidgets(
        'преподаватель 390x844 (тёмная тема): карта пути, переключение группы и sequential',
        (tester) async {
      usePhoneViewport(tester);
      final state = await _loginAs('teacher');
      state.setThemeMode(ThemeMode.dark);
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Материалы'));
      await tester.pumpAndSettle();

      final pathBtn = find.byKey(const Key('teacher-lesson-path-btn'));
      expect(pathBtn, findsOneWidget);
      await tester.tap(pathBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lesson-path-summary')), findsOneWidget);
      expect(find.text('Циклы for и while'), findsOneWidget);

      // Переключение на другую группу (id: 11 — Квадратные уравнения).
      final g11Chip = find.byKey(const ValueKey('teacher-path-group-11'));
      if (g11Chip.evaluate().isNotEmpty) {
        await tester.ensureVisible(g11Chip);
        await tester.pumpAndSettle();
        await tester.tap(g11Chip);
        await tester.pumpAndSettle();
        expect(find.text('Квадратные уравнения'), findsOneWidget);
      }

      // Возвращаемся в группу 10 и проверяем переключатель sequentialUnlock + карточку узла.
      final g10Chip = find.byKey(const ValueKey('teacher-path-group-10'));
      await tester.ensureVisible(g10Chip);
      await tester.pumpAndSettle();
      await tester.tap(g10Chip);
      await tester.pumpAndSettle();

      final seqSwitch = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('path-seq-switch-'),
      );
      expect(seqSwitch, findsWidgets);

      final firstNodeFinder = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('path-node-'),
      );
      await tester.tap(firstNodeFinder.first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('teacher-path-open-details')), findsOneWidget);
    });
  });
}
