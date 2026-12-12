import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/groups_screen.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Курс группы (BR-042): прикрепление, замена, открепление; правила сервера в моке;
// переход из карточки группы в «Материалы» с фильтром по группе.
void main() {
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

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget host(AppState s, Widget child) =>
      L10n(strings: s.strings, child: MaterialApp(home: child));

  group('правила в моке', () {
    late MockEduRepository repo;
    setUp(() => repo = MockEduRepository());

    test('курс каталога центра прикрепляется, название для показа обновляется', () async {
      final g = await repo.setGroupCourse(
          centerId: 1, groupId: 10, courseId: 202, token: 't');
      expect(g.courseId, 202);
      expect(g.course, 'Основы программирования (методкурс центра)');
      final listed = (await repo.listTeacherGroups(1, 1, token: 't'))
          .firstWhere((x) => x.id == 10);
      expect(listed.courseId, 202);
    });

    test('неразрешённый, архивный, своя копия в центре и несуществующий отклоняются с полем courseId', () async {
      for (final id in [104, 201, 204, 9999]) {
        await expectLater(
          () => repo.setGroupCourse(centerId: 1, groupId: 10, courseId: id, token: 't'),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'VALIDATION')
              .having((e) => e.fields.containsKey('courseId'), 'fields', isTrue)),
        );
      }
      final g = (await repo.listTeacherGroups(1, 1, token: 't'))
          .firstWhere((x) => x.id == 10);
      expect(g.courseId, 101, reason: 'отказ ничего не меняет');
    });

    test('курс другого центра отклоняется', () async {
      // Курс 202 лежит в каталоге центра 1; у группы центра 2 его прикрепить нельзя.
      final other = (await repo.listTeacherGroups(2, 1, token: 't')).first;
      await expectLater(
        () => repo.setGroupCourse(
            centerId: 2, groupId: other.id, courseId: 202, token: 't'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
      );
    });

    test('открепление снимает привязку, название остаётся, группа не меняется', () async {
      final before = (await repo.listTeacherGroups(1, 1, token: 't'))
          .firstWhere((x) => x.id == 11);
      expect(before.courseId, 102);
      final after = await repo.setGroupCourse(
          centerId: 1, groupId: 11, courseId: null, token: 't');
      expect(after.courseId, isNull);
      expect(after.course, before.course);
      expect(after.name, before.name);
      expect(after.students.length, before.students.length);
    });

    test('группа не найдена', () async {
      await expectLater(
        () => repo.setGroupCourse(centerId: 1, groupId: 999, courseId: 202, token: 't'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')),
      );
    });
  });

  group('экраны', () {
    testWidgets('карточка группы: открепление, выбор курса и замена через шторку',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final g = state.groups.firstWhere((x) => x.id == 10);
      await tester.pumpWidget(host(state, GroupDetailScreen(appState: state, group: g)));
      await tester.pumpAndSettle();

      // Изначально прикреплён курс 101 -> открепляем.
      expect(find.byKey(const Key('detachGroupCourse')), findsOneWidget);
      await tester.tap(find.byKey(const Key('detachGroupCourse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmDetach')));
      await tester.pumpAndSettle();
      expect(state.groups.firstWhere((x) => x.id == 10).courseId, isNull);
      expect(state.groups.any((x) => x.id == 10), isTrue);
      expect(find.text('Курс не прикреплён'), findsOneWidget);

      // Выбор курса 202 из каталога центра.
      await tester.tap(find.byKey(const Key('pickGroupCourse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick-course-202')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('attach-confirm-btn')));
      await tester.pumpAndSettle();
      expect(state.groups.firstWhere((x) => x.id == 10).courseId, 202);
      expect(find.byKey(const Key('detachGroupCourse')), findsOneWidget);

      // Замена на курс 203.
      await tester.tap(find.byKey(const Key('pickGroupCourse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick-course-203')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('attach-confirm-btn')));
      await tester.pumpAndSettle();
      expect(state.groups.firstWhere((x) => x.id == 10).courseId, 203);
    });

    testWidgets('курс центра: привязать к группе через шторку выбора группы', (tester) async {
      tall(tester);
      final state = await teacherState();
      final course = (await state.listCenterCourses(1)).firstWhere((c) => c.id == 202);
      await tester.pumpWidget(
          host(state, CourseDetailScreen(appState: state, course: course)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('course-attach-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('att-group-10')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('att-go')));
      await tester.pumpAndSettle();
      expect(state.groups.firstWhere((x) => x.id == 10).courseId, 202);
    });

    testWidgets('копия курса в центре и архивный курс не привязываются из карточки курса',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final copy = (await state.listCenterCourses(1)).firstWhere((c) => c.isMineInCenter);
      await tester.pumpWidget(
          host(state, CourseDetailScreen(appState: state, course: copy)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('course-attach-btn')), findsNothing);
      expect(find.textContaining('Это копия вашего курса'), findsOneWidget);

      final archived = (await state.listMyCourses()).firstWhere((c) => c.archived);
      await tester.pumpWidget(
          host(state, CourseDetailScreen(appState: state, course: archived)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('course-attach-btn')), findsNothing);
    });

    testWidgets('«Уроки и ДЗ»: старого списка материалов нет, кнопка ведёт в «Материалы» группы',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Python Junior A2').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-segment-work')));
      await tester.pumpAndSettle();

      expect(find.text('Материалы выбранного типа пока не прикреплены'), findsNothing);
      await tester.tap(find.byKey(const Key('openGroupMaterials')));
      await tester.pumpAndSettle();

      expect(find.byType(MaterialsScreen), findsOneWidget);
      // Контекст группы выставлен в выпадающем селекторе.
      expect(
        find.descendant(
          of: find.byKey(const Key('materials-group-dropdown')),
          matching: find.text('Python Junior A2'),
        ),
        findsOneWidget,
      );
    });
  });
}
