import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/motion.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/lesson_path_screen.dart';
import 'package:liniya_mobile/features/teacher/tests_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _loginAs(String role) async {
  final state = AppState(preferences: AppPreferences());
  await state.verifyOtp(
    MockEduRepository.demoPhone,
    MockEduRepository.demoOtp,
  );
  final m = state.pendingMemberships.firstWhere((x) => x.role == role);
  await state.selectMembership(m);
  return state;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  group('Motion-примитивы и reduce-motion', () {
    testWidgets('LiniyaPageTransitionsBuilder подключён к светлой и тёмной темам',
        (tester) async {
      for (final theme in [buildLiniyaTheme(), buildLiniyaDarkTheme()]) {
        final builder = theme.pageTransitionsTheme.builders[TargetPlatform.android];
        expect(builder, isA<LiniyaPageTransitionsBuilder>());
      }
    });

    testWidgets(
        'AnimatedCounterText, DuolingoPressScale и CelebrationBurst уважают disableAnimations',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  AnimatedCounterText(
                    value: 42,
                    formatter: (v) => '$v XP',
                  ),
                  const DuolingoPressScale(
                    child: SizedBox(width: 60, height: 40, child: Text('Tap')),
                  ),
                  const CelebrationBurst(
                    child: Icon(Icons.check),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('42 XP'), findsOneWidget);

      final gesture = await tester.press(find.text('Tap'));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Анимации переходов и наград в обоих кабинетах (390x844)', () {
    testWidgets(
        'ученик: нет ударного режима и лиг, плавный переход вкладок, путь уроков и RewardBurstBanner',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final state = await _loginAs('student');
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      // Ударный режим, цель дня, лиги, путь уроков и уровень удалены с главного экрана ученика.
      expect(find.byKey(const Key('student-daily-goal-card')), findsNothing);
      expect(find.byKey(const Key('student-streak-chip')), findsNothing);
      expect(find.byKey(const Key('student-league-card')), findsNothing);
      expect(find.byKey(const Key('home-lesson-path-card')), findsNothing);
      expect(find.textContaining('Исследователь'), findsNothing);

      // Плавное переключение вкладки «Учёба» без потери состояния.
      await tester.tap(find.text('Учёба'));
      await tester.pumpAndSettle();
      expect(find.byType(TabTransitionFrame), findsOneWidget);

      // Прохождение теста и проверка RewardBurstBanner без упоминания лиги.
      final unattempted =
          state.tests.firstWhere((t) => state.testResultFor(t.id) == null);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLiniyaTheme(),
          home: L10n(
            strings: AppStrings(AppLocale.ru),
            child: TestRunnerScreen(
              appState: state,
              test: unattempted,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (var qi = 0; qi < unattempted.questions.length; qi++) {
        final optText = unattempted.questions[qi].options.first;
        final optFinder = find.text(optText).first;
        await tester.scrollUntilVisible(
          optFinder,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(optFinder);
        await tester.pumpAndSettle();
      }

      final submitBtn =
          find.widgetWithText(ElevatedButton, 'Завершить и проверить');
      await tester.scrollUntilVisible(
        submitBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('test-reward-banner')), findsOneWidget);
      expect(find.textContaining('лиг'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'преподаватель (тёмная тема): нет ударного режима и лиг, переход вкладок и путь курса без overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final state = await _loginAs('teacher');
      state.setThemeMode(ThemeMode.dark);
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('teacher-daily-goal-card')), findsNothing);
      expect(find.byKey(const Key('teacher-streak-chip')), findsNothing);
      expect(find.byKey(const Key('teacher-league-card')), findsNothing);

      await tester.tap(find.text('Материалы'));
      await tester.pumpAndSettle();
      expect(find.byType(TabTransitionFrame), findsOneWidget);

      final pathBtn = find.byKey(const Key('teacher-lesson-path-btn'));
      await tester.ensureVisible(pathBtn);
      await tester.pumpAndSettle();
      await tester.tap(pathBtn);
      await tester.pumpAndSettle();
      expect(find.byType(TeacherLessonPathScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
