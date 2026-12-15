import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/course_cover.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/teacher_chat_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/group_gradebook_screen.dart';
import 'package:liniya_mobile/features/teacher/student_card_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_chat_thread_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Репозиторий, у которого первая отправка падает: проверяем повтор с тем же ключом.
class _FlakyRepo extends MockEduRepository {
  final keys = <String>[];
  int calls = 0;

  @override
  Future<TeacherChatMessage> sendTeacherChatMessage({
    required int chatId,
    required String text,
    required String idempotencyKey,
    required String token,
  }) async {
    keys.add(idempotencyKey);
    if (calls++ == 0) {
      throw const ApiException(code: 'server', message: 'boom');
    }
    return super.sendTeacherChatMessage(
        chatId: chatId,
        text: text,
        idempotencyKey: idempotencyKey,
        token: token);
  }
}

/// Режим API: у сервера нет чатов.
class _NoChatsRepo extends MockEduRepository {
  @override
  Future<List<TeacherChatMessage>> listTeacherChatMessages({
    required int chatId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('чаты преподавателя');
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

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Finder bubbles() => find.byWidgetPredicate((w) =>
      w.key is ValueKey<String> &&
      (w.key as ValueKey<String>).value.startsWith('bubble-'));

  Finder keyed(String prefix) => find.byWidgetPredicate((w) =>
      w.key is ValueKey<String> &&
      (w.key as ValueKey<String>).value.startsWith(prefix));

  Future<void> openThread(WidgetTester tester, AppState state, int chatId,
      {String title = 'Парвина Ашурова'}) async {
    await tester.pumpWidget(host(
      state,
      TeacherChatThreadScreen(
        appState: state,
        chatId: chatId,
        title: title,
        subtitle: 'мама Нигины · Web Frontend',
        kind: TeacherChatKind.parent,
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('CourseCover', () {
    testWidgets('фото по предмету рисуется', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Center(child: CourseCover(subject: 'Python Junior A2')),
      ));
      await tester.pump();
      expect(find.byKey(const Key('courseCoverImage')), findsOneWidget);
      final img =
          tester.widget<Image>(find.byKey(const Key('courseCoverImage')));
      expect(img.fit, BoxFit.cover);
    });

    testWidgets('нет файла: запасной градиент с иконкой, а не пустота',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Center(
          child: CourseCover(
            asset: 'assets/images/no_such_cover.jpg',
            semanticLabel: 'Обложка курса',
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('courseCoverFallback')), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Обложка курса'), findsOneWidget);
    });
  });

  group('переписка', () {
    testWidgets('шаблон → отправка → пузырь, поле очищается, чат прочитан',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openThread(tester, state, 1);

      final s = state.strings;
      expect(
          find.byKey(Key(
              'chatDay-${DateTime.now().year}-${DateTime.now().month}-${DateTime.now().day}')),
          findsWidgets);
      final before = bubbles().evaluate().length;
      expect(before, greaterThan(0));

      // Открытие переписки отметило чат прочитанным.
      final chats = await state.listTeacherChats();
      expect(chats.firstWhere((c) => c.id == 1).unread, 0);

      await tester.tap(find.byKey(const Key('quickReply-0')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chatInput')))
            .controller!
            .text,
        s.chatQuickReplies[0],
      );
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();

      expect(bubbles().evaluate().length, before + 1);
      expect(
        find.descendant(
            of: find.byType(ListView),
            matching: find.text(s.chatQuickReplies[0])),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chatInput')))
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('пустой ввод не отправляется', (tester) async {
      phone(tester);
      final state = await teacherState();
      await openThread(tester, state, 1);
      final before = bubbles().evaluate().length;
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('chatInput')), '   ');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();
      expect(bubbles().evaluate().length, before);
    });

    testWidgets('сбой отправки: текст остаётся, повтор идёт с тем же ключом',
        (tester) async {
      phone(tester);
      final repo = _FlakyRepo();
      final state = await teacherState(repo);
      await openThread(tester, state, 1);
      final before = bubbles().evaluate().length;

      await tester.enterText(
          find.byKey(const Key('chatInput')), 'Проверка связи');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSendError')), findsOneWidget);
      expect(bubbles().evaluate().length, before);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chatInput')))
            .controller!
            .text,
        'Проверка связи',
      );

      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();
      expect(repo.keys, hasLength(2));
      expect(repo.keys[0], repo.keys[1]);
      expect(bubbles().evaluate().length, before + 1);
      expect(find.byKey(const Key('chatSendError')), findsNothing);
    });

    testWidgets('API-режим: «недоступно» с повтором', (tester) async {
      phone(tester);
      final state = await teacherState(_NoChatsRepo());
      await openThread(tester, state, 1);
      expect(find.byKey(const Key('threadError')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);
      expect(find.text(state.strings.retry), findsOneWidget);
    });
  });

  group('вкладки «Группы» и «Чаты»: меню видно на каждом экране', () {
    testWidgets('чаты: список → переписка → «Назад»; новое сообщение → чат',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      final s = state.strings;
      final menu = find.text(s.tabMaterials);

      await tester.tap(find.text(s.tabChats).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('chat-1')));
      await tester.pumpAndSettle();
      expect(find.byType(TeacherChatThreadScreen), findsOneWidget);
      expect(menu, findsWidgets, reason: 'меню видно в переписке');
      // Счётчик в списке снят сразу после открытия.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TeacherChatThreadScreen), findsNothing);
      final chats = await state.listTeacherChats();
      expect(chats.firstWhere((c) => c.id == 1).unread, 0);

      // Новое сообщение: поиск, подпись про приватность, выбор родителя.
      await tester.tap(find.byKey(const Key('newChatButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('newChatPrivacy')), findsOneWidget);
      expect(menu, findsWidgets);
      await tester.enterText(
          find.byKey(const Key('newChatSearch')), 'zzzz-нет');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('newChatEmpty')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('newChatSearch')), '');
      await tester.pumpAndSettle();

      final contacts = await state.listTeacherChatContacts();
      final fresh = contacts.firstWhere(
          (c) => c.kind == TeacherChatKind.parent && c.chatId >= 1000);
      await tester.ensureVisible(find.byKey(Key('contact-${fresh.chatId}')));
      await tester.tap(find.byKey(Key('contact-${fresh.chatId}')));
      await tester.pumpAndSettle();
      expect(find.byType(TeacherChatThreadScreen), findsOneWidget);
      expect(find.byKey(const Key('threadEmpty')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chatInput')), 'Добрый день');
      await tester.pump();
      await tester.tap(find.byKey(const Key('chatSendButton')));
      await tester.pumpAndSettle();
      expect(bubbles(), findsOneWidget);

      // «Назад» ведёт в список чатов (экран выбора заменён перепиской).
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('newChatSearch')), findsNothing);
      expect(find.byKey(Key('chat-${fresh.chatId}')), findsOneWidget);
      expect(find.textContaining('Добрый день'), findsOneWidget);
    });

    testWidgets(
        'группы: карточки с посещаемостью → группа → ученик → чат родителю',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      final s = state.strings;
      final menu = find.text(s.tabMaterials);

      await tester.tap(find.text(s.tabGroups).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('groupsMineTitle')), findsOneWidget);
      expect(find.byKey(const Key('groupCard-10')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('groupAttendance-10'))).data,
        matches(RegExp(r'^Посещаемость \d+%$')),
      );
      expect(find.byKey(const Key('courseCoverImage')), findsWidgets);

      // Группа с курсом и без: подписи по эскизу.
      expect(find.text(s.groupCourseNone), findsNothing,
          reason: 'в демо у всех групп центра курс прикреплён');
      await tester.tap(find.byKey(const Key('groupCard-12')));
      await tester.pumpAndSettle();
      expect(menu, findsWidgets, reason: 'меню видно в карточке группы');
      expect(find.byKey(const Key('groupOpenJournal')), findsOneWidget);
      expect(find.byKey(const Key('groupOpenGrades')), findsOneWidget);

      // Оценки группы.
      await tester.tap(find.byKey(const Key('groupOpenGrades')));
      await tester.pumpAndSettle();
      expect(find.byType(GroupGradebookScreen), findsOneWidget);
      expect(menu, findsWidgets, reason: 'меню видно в оценках');
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Карточка ученика.
      await tester.scrollUntilVisible(
        find.byKey(const Key('rosterRow-118')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('rosterRow-118')));
      await tester.pumpAndSettle();
      expect(find.byType(StudentCardScreen), findsOneWidget);
      expect(menu, findsWidgets, reason: 'меню видно в карточке ученика');

      await tester.tap(find.byKey(const Key('studentWriteParent')));
      await tester.pumpAndSettle();
      expect(find.byType(TeacherChatThreadScreen), findsOneWidget);
      expect(find.text('Парвина Ашурова'), findsWidgets);
      expect(menu, findsWidgets, reason: 'меню видно в чате с родителем');
    });
  });

  testWidgets(
      'узкий экран 360×640: группы, группа, ученик, оценки, чаты без overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    final s = state.strings;

    await tester.tap(find.text(s.tabGroups).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('groupCard-10')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('groupOpenGrades')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('rosterRow-101')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('rosterRow-101')));
    await tester.pumpAndSettle();
    expect(find.byType(StudentCardScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text(s.tabChats).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('chat-1')));
    await tester.pumpAndSettle();
    expect(find.byType(TeacherChatThreadScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('карточка ученика', () {
    testWidgets('нет телефона родителей и долгов; есть показатели и занятия',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      final g = state.groups.firstWhere((x) => x.id == 12);
      final st = g.students.firstWhere((x) => x.id == 118);
      await tester.pumpWidget(host(
        state,
        StudentCardScreen(appState: state, group: g, student: st),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('studentAvg')), findsOneWidget);
      expect(find.byKey(const Key('studentPoints')), findsOneWidget);
      expect(find.byKey(const Key('studentAbsences')), findsOneWidget);
      expect(find.byKey(const Key('studentAttendancePill')), findsOneWidget);
      expect(keyed('studentLesson-'), findsWidgets);
      expect(find.text('${st.coin}'), findsOneWidget);
      expect(find.byKey(const Key('studentPrivacyNote')), findsOneWidget);

      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .join('\n');
      expect(RegExp(r'\+?\d[\d\s\-()]{8,}').hasMatch(texts), isFalse,
          reason: 'телефонов нет');
      expect(texts.toLowerCase().contains('долг'), isFalse);
      expect(texts.toLowerCase().contains('задолж'), isFalse);
      expect(find.byKey(const Key('studentWriteParent')), findsOneWidget);
    });
  });

  group('оценки группы', () {
    testWidgets('4 последних занятия, строка на ученика, подпись про шкалу',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final g = state.groups.firstWhere((x) => x.id == 10);
      await tester.pumpWidget(
          host(state, GroupGradebookScreen(appState: state, group: g)));
      await tester.pumpAndSettle();

      expect(keyed('gradebookDate-'), findsNWidgets(4));
      expect(keyed('gradebookRow-'),
          findsNWidgets(g.students.length.clamp(0, 10)));
      expect(find.text(state.strings.gradebookLegend), findsOneWidget);
      expect(find.text(state.strings.gradebookTitle), findsOneWidget);
    });

    testWidgets('нет проведённых занятий: пустое состояние', (tester) async {
      phone(tester);
      final state = await teacherState();
      final g = state.groups.firstWhere((x) => x.id == 10);
      await tester.pumpWidget(host(
          state,
          GroupGradebookScreen(
              appState: state, group: g, history: const <LessonDetail>[])));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gradebookEmpty')), findsOneWidget);
    });
  });
}
