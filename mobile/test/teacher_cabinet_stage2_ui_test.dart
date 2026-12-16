import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/teacher_chat_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/chats_screen.dart';
import 'package:liniya_mobile/features/teacher/journal_comment_screen.dart';
import 'package:liniya_mobile/features/teacher/journal_student_row.dart';
import 'package:liniya_mobile/features/teacher/lesson_finish_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ChatsRepo extends MockEduRepository {
  _ChatsRepo({this.empty = false, this.fail = false});
  final bool empty;
  bool fail;

  @override
  Future<List<TeacherChatPreview>> listTeacherChats({
    required int teacherId,
    required String token,
  }) async {
    if (fail) throw const ApiException(code: 'server', message: 'boom');
    if (empty) return const [];
    return super.listTeacherChats(teacherId: teacherId, token: token);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  const membership = Membership(
    tenantId: 1,
    tenantName: 'Сино Академия',
    role: 'teacher',
    branchId: 11,
  );

  Future<AppState> teacherState([MockEduRepository? repo]) async {
    final state = AppState(initialRepository: repo);
    await state.verifyOtp(
        MockEduRepository.demoPhone, MockEduRepository.demoOtp);
    await state.selectMembership(membership);
    return state;
  }

  Widget host(AppState state, Widget child) => MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: child,
      );

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('нижнее меню: пять вкладок, «Зарплаты» нет, «Чаты» открывается',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final s = state.strings;
    for (final label in [
      s.tabMyDay,
      s.tabGroups,
      s.tabChats,
      s.tabMaterials,
      s.incomeTitle
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text(s.tabProfile), findsNothing,
        reason: 'профиль не вкладка: открывается по аватару');
    expect(find.byKey(const Key('chatsTabBadge')), findsOneWidget);

    await tester.tap(find.text(s.tabChats).last);
    await tester.pumpAndSettle();
    expect(find.byType(TeacherChatsScreen), findsOneWidget);
    expect(find.byKey(const Key('chatsSearch')), findsOneWidget);
  });

  group('экран «Чаты»', () {
    testWidgets('список, фильтр и поиск', (tester) async {
      phone(tester);
      final state = await teacherState();
      await tester.pumpWidget(
          host(state, Scaffold(body: TeacherChatsScreen(appState: state))));
      await tester.pumpAndSettle();

      final chats = await state.listTeacherChats();
      expect(chats, isNotEmpty);
      expect(find.byKey(Key('chat-${chats.first.id}')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('chatFilter-center')));
      await tester.tap(find.byKey(const Key('chatFilter-center')));
      await tester.pumpAndSettle();
      final centerIds =
          chats.where((c) => c.kind == TeacherChatKind.center).map((c) => c.id);
      for (final c in chats) {
        expect(find.byKey(Key('chat-${c.id}')),
            centerIds.contains(c.id) ? findsOneWidget : findsNothing);
      }

      await tester.ensureVisible(find.byKey(const Key('chatFilter-all')));
      await tester.tap(find.byKey(const Key('chatFilter-all')));
      await tester.enterText(find.byKey(const Key('chatsSearch')), 'zzzz-нет');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatsEmpty')), findsOneWidget);
    });

    testWidgets('пустой список', (tester) async {
      phone(tester);
      final state = await teacherState(_ChatsRepo(empty: true));
      await tester.pumpWidget(
          host(state, Scaffold(body: TeacherChatsScreen(appState: state))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatsEmpty')), findsOneWidget);
    });

    testWidgets('ошибка загрузки и повтор', (tester) async {
      phone(tester);
      final repo = _ChatsRepo(fail: true);
      final state = await teacherState(repo);
      await tester.pumpWidget(
          host(state, Scaffold(body: TeacherChatsScreen(appState: state))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatsError')), findsOneWidget);

      repo.fail = false;
      await tester.tap(find.text(state.strings.retry));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatsError')), findsNothing);
    });
  });

  group('строка ученика в журнале', () {
    testWidgets('четыре кнопки статуса, полоса и действия', (tester) async {
      phone(tester);
      final state = await teacherState();
      AttendanceStatus? tapped;
      var comment = 0;
      await tester.pumpWidget(host(
        state,
        Scaffold(
          body: JournalStudentRow(
            entry: const AttendanceEntry(
                studentId: 7,
                name: 'Нигина Рахимова',
                status: AttendanceStatus.present),
            onStatus: (st) => tapped = st,
            onComment: () => comment++,
            onPoints: () {},
          ),
        ),
      ));
      expect(find.byKey(const Key('statusStripe-7')), findsOneWidget);
      for (final st in ['present', 'late', 'absent', 'excused']) {
        final f = find.byKey(Key('status-7-$st'));
        expect(f, findsOneWidget);
        final size = tester.getSize(f);
        expect(size.width, 44);
        expect(size.height, 44);
      }
      await tester.tap(find.byKey(const Key('status-7-absent')));
      expect(tapped, AttendanceStatus.absent);
      await tester.tap(find.byKey(const Key('journalComment-7')));
      expect(comment, 1);
    });
  });

  group('экран комментария', () {
    Future<AttendanceEntry?> openAndSave(
      WidgetTester tester,
      AppState state, {
      required Future<void> Function() act,
    }) async {
      AttendanceEntry? result;
      await tester.pumpWidget(host(
        state,
        Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const Key('open'),
                onPressed: () async {
                  result = await Navigator.of(ctx)
                      .push<AttendanceEntry>(MaterialPageRoute(
                    builder: (_) => const StudentCommentScreen(
                      entry: AttendanceEntry(
                          studentId: 3,
                          name: 'Мадина',
                          status: AttendanceStatus.present),
                      groupName: 'Web Frontend',
                      gradeScale: 5,
                    ),
                  ));
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
      await act();
      return result;
    }

    testWidgets('новый тег «Отлично вёл себя» и оценка сохраняются',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      final res = await openAndSave(tester, state, act: () async {
        final tag = find.byKey(const Key('tag-Отлично вёл себя'));
        expect(tag, findsOneWidget);
        await tester.ensureVisible(tag);
        await tester.tap(tag);
        await tester.pump();
        await tester.tap(find.byKey(const Key('grade-5')));
        await tester.pump();
        await tester.enterText(find.byKey(const Key('commentText')), 'Молодец');
        final save = find.byKey(const Key('commentSave'));
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
      });
      expect(res, isNotNull);
      expect(res!.tags, contains('Отлично вёл себя'));
      expect(res.grade, 5);
      expect(res.comment, 'Молодец');
    });
  });

  group('экран «Урок проведён»', () {
    testWidgets('длительность, счётчики, родители; денег нет', (tester) async {
      phone(tester);
      final state = await teacherState();
      final opened = DateTime.now().subtract(const Duration(minutes: 80));
      await tester.pumpWidget(host(
        state,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => LessonFinishScreen(
              lesson: LessonDto(
                id: 1,
                groupId: 1,
                date: '2026-12-14',
                startTime: '10:00',
                durationMin: 90,
                status: 'conducted',
                adHoc: false,
                openedAt: opened,
                conductedAt: DateTime.now(),
                topic: 'Flexbox',
                homework: 'Задача 5',
              ),
              entries: const [
                AttendanceEntry(
                    studentId: 1, name: 'А', status: AttendanceStatus.present),
                AttendanceEntry(
                    studentId: 2, name: 'Б', status: AttendanceStatus.late),
                AttendanceEntry(
                    studentId: 3, name: 'В', status: AttendanceStatus.absent),
              ],
              groupName: 'Web Frontend',
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('finishTitle')), findsOneWidget);
      expect(find.byKey(const Key('finishDuration')), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(Key('finishTile-$i')), findsOneWidget);
      }
      expect(find.byKey(const Key('finishTile-3')), findsNothing,
          reason: 'нет «по уважительной»');
      expect(find.byKey(const Key('finishParents')), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('finishTopic')), 100,
          scrollable: find.byType(Scrollable).first);
      expect(find.byKey(const Key('finishTopic')), findsOneWidget);
      expect(find.byKey(const Key('finishWriteParent')), findsOneWidget);
      for (final money in ['сом', 'начисл', 'Начисл', 'TJS']) {
        expect(find.textContaining(money), findsNothing, reason: money);
      }
    });
  });
}
