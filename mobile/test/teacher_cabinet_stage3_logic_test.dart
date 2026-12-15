import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/course_cover.dart';
import 'package:liniya_mobile/core/chat/teacher_chat_logic.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/journal/group_stats.dart';
import 'package:liniya_mobile/core/journal/schedule_logic.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/teacher_chat_models.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';

LessonDetail _lesson(int id, String date, List<AttendanceEntry> entries,
        {String status = 'conducted'}) =>
    LessonDetail(
      lesson: LessonDto(
        id: id,
        groupId: 1,
        date: date,
        startTime: '10:00',
        durationMin: 60,
        status: status,
        adHoc: false,
        topic: 'Тема $id',
      ),
      students: entries,
    );

AttendanceEntry _e(int sid, AttendanceStatus st,
        {int? grade, String tags = ''}) =>
    AttendanceEntry(
        studentId: sid,
        name: 'Ученик $sid',
        status: st,
        grade: grade,
        tags: tags);

void main() {
  final ru = AppStrings(AppLocale.ru);

  group('чаты: репозиторий (mock)', () {
    test('отправка: сообщение сразу в истории, пустой текст отклоняется',
        () async {
      final repo = MockEduRepository();
      final before = await repo.listTeacherChatMessages(chatId: 1, token: 't');
      final msg = await repo.sendTeacherChatMessage(
          chatId: 1,
          text: '  Материалы пришлю  ',
          idempotencyKey: 'k1',
          token: 't');
      expect(msg.fromMe, isTrue);
      expect(msg.text, 'Материалы пришлю');
      final after = await repo.listTeacherChatMessages(chatId: 1, token: 't');
      expect(after.length, before.length + 1);
      expect(after.last.id, msg.id);

      await expectLater(
        repo.sendTeacherChatMessage(
            chatId: 1, text: '   ', idempotencyKey: 'k2', token: 't'),
        throwsA(
            isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
      );
      await expectLater(
        repo.listTeacherChatMessages(chatId: 99999, token: 't'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')),
      );
    });

    test('идемпотентность: повтор с тем же ключом не дублирует', () async {
      final repo = MockEduRepository();
      final a = await repo.sendTeacherChatMessage(
          chatId: 2, text: 'ДЗ не сдано', idempotencyKey: 'same', token: 't');
      final b = await repo.sendTeacherChatMessage(
          chatId: 2, text: 'ДЗ не сдано', idempotencyKey: 'same', token: 't');
      expect(b.id, a.id);
      final list = await repo.listTeacherChatMessages(chatId: 2, token: 't');
      expect(list.where((m) => m.id == a.id), hasLength(1));
      // Другой ключ — другое сообщение.
      final c = await repo.sendTeacherChatMessage(
          chatId: 2, text: 'ДЗ не сдано', idempotencyKey: 'other', token: 't');
      expect(c.id, isNot(a.id));
    });

    test('непрочитанные сбрасываются отметкой прочтения', () async {
      final repo = MockEduRepository();
      var chats = await repo.listTeacherChats(teacherId: 1, token: 't');
      final unread = chats.firstWhere((c) => c.unread > 0);
      await repo.markTeacherChatRead(chatId: unread.id, token: 't');
      chats = await repo.listTeacherChats(teacherId: 1, token: 't');
      expect(chats.firstWhere((c) => c.id == unread.id).unread, 0);
    });

    test('новый чат появляется в списке после первого сообщения', () async {
      final repo = MockEduRepository();
      final contacts =
          await repo.listTeacherChatContacts(teacherId: 1, token: 't');
      final fresh = contacts.firstWhere(
          (c) => c.kind == TeacherChatKind.parent && c.chatId >= 1000);
      var chats = await repo.listTeacherChats(teacherId: 1, token: 't');
      expect(chats.any((c) => c.id == fresh.chatId), isFalse);
      await repo.sendTeacherChatMessage(
          chatId: fresh.chatId,
          text: 'Здравствуйте',
          idempotencyKey: 'n',
          token: 't');
      chats = await repo.listTeacherChats(teacherId: 1, token: 't');
      final created = chats.firstWhere((c) => c.id == fresh.chatId);
      expect(created.lastFromMe, isTrue);
      expect(created.lastMessage, 'Здравствуйте');
      expect(chats.first.id, fresh.chatId, reason: 'свежий чат — сверху');
    });

    test('собеседники: группы, родители, центр; телефонов нет', () async {
      final contacts = await MockEduRepository()
          .listTeacherChatContacts(teacherId: 1, token: 't');
      for (final k in TeacherChatKind.values) {
        expect(contacts.any((c) => c.kind == k), isTrue, reason: k.name);
      }
      final ids = contacts.map((c) => c.chatId).toList();
      expect(ids.toSet().length, ids.length, reason: 'chatId уникальны');
      final phone = RegExp(r'\+?\d[\d\s\-()]{6,}');
      for (final c in contacts) {
        expect(phone.hasMatch('${c.title} ${c.subtitle}'), isFalse);
      }
    });

    test('HTTP-режим: четыре новых метода — notAvailable', () async {
      final http = HttpEduRepository(baseUrl: 'http://x');
      final calls = <Future<Object?> Function()>[
        () => http.listTeacherChatMessages(chatId: 1, token: 't'),
        () => http.sendTeacherChatMessage(
            chatId: 1, text: 'a', idempotencyKey: 'k', token: 't'),
        () => http.markTeacherChatRead(chatId: 1, token: 't').then((_) => null),
        () => http.listTeacherChatContacts(teacherId: 1, token: 't'),
      ];
      for (final c in calls) {
        await expectLater(c(), throwsA(isA<ApiException>()));
      }
    });
  });

  group('чаты: чистая логика', () {
    final now = DateTime(2026, 12, 14, 19, 0);
    TeacherChatMessage m(int id, DateTime at, {bool me = true}) =>
        TeacherChatMessage(
            id: id, chatId: 1, text: 't$id', sentAt: at, fromMe: me);

    test('лента: разделитель дня перед первым сообщением каждого дня', () {
      final items = buildThreadItems([
        m(3, DateTime(2026, 12, 14, 18, 44)),
        m(1, DateTime(2026, 12, 13, 10, 0)),
        m(2, DateTime(2026, 12, 14, 18, 36)),
      ]);
      expect(items.map((e) => e.runtimeType.toString()).toList(), [
        'ChatDayItem',
        'ChatBubbleItem',
        'ChatDayItem',
        'ChatBubbleItem',
        'ChatBubbleItem',
      ]);
      final ids = items.whereType<ChatBubbleItem>().map((e) => e.message.id);
      expect(ids, [1, 2, 3]);
    });

    test('подпись дня: Сегодня, Вчера, дата', () {
      expect(chatDayLabel(DateTime(2026, 12, 14), now, ru), 'Сегодня');
      expect(chatDayLabel(DateTime(2026, 12, 13), now, ru), 'Вчера');
      expect(chatDayLabel(DateTime(2026, 12, 1), now, ru), '1 дек');
      expect(chatMessageTime(DateTime(2026, 12, 14, 8, 5)), '08:05');
    });

    test('mergeMessage не дублирует сообщение с тем же id', () {
      final a = m(1, DateTime(2026, 12, 14, 10));
      final list = mergeMessage(mergeMessage(const [], a), a);
      expect(list, hasLength(1));
    });

    test('resetUnread и «Вы:» у своих сообщений', () {
      final chats = [
        TeacherChatPreview(
            id: 1,
            kind: TeacherChatKind.parent,
            title: 'A',
            subtitle: 's',
            lastMessage: 'привет',
            lastAt: now,
            unread: 3,
            lastFromMe: true),
        TeacherChatPreview(
            id: 2,
            kind: TeacherChatKind.parent,
            title: 'B',
            subtitle: 's',
            lastMessage: 'ок',
            lastAt: now,
            unread: 1),
      ];
      final reset = resetUnread(chats, 1);
      expect(reset.map((c) => c.unread), [0, 1]);
      expect(totalUnread(reset), 1);
      expect(chatLastLine(chats[0], ru), 'Вы: привет');
      expect(chatLastLine(chats[1], ru), 'ок');
    });

    test('фильтры чатов и собеседников', () async {
      final repo = MockEduRepository();
      final chats = await repo.listTeacherChats(teacherId: 1, token: 't');
      for (final k in TeacherChatKind.values) {
        expect(filterChats(chats, kind: k).every((c) => c.kind == k), isTrue);
      }
      final contacts =
          await repo.listTeacherChatContacts(teacherId: 1, token: 't');
      expect(filterContacts(contacts, 'zzzz-нет'), isEmpty);
      final found = filterContacts(contacts, 'ПАРВИНА');
      expect(found.map((c) => c.title), contains('Парвина Ашурова'));
      expect(
          found.every((c) =>
              '${c.title} ${c.subtitle}'.toLowerCase().contains('парвина')),
          isTrue);
    });

    test('быстрые ответы: четыре шаблона на ru и tg', () {
      expect(ru.chatQuickReplies, [
        'Материалы пришлю',
        'ДЗ не сдано',
        'Хорошая работа',
        'Вопрос по оценке'
      ]);
      final tg = AppStrings(AppLocale.tg).chatQuickReplies;
      expect(tg, hasLength(4));
      expect(tg.toSet().length, 4);
      expect(tg.first, isNot(ru.chatQuickReplies.first));
      expect(canSendChatText('  '), isFalse);
      expect(canSendChatText(' да '), isTrue);
    });
  });

  group('статистика группы и ученика', () {
    final history = [
      _lesson(1, '2026-12-07', [
        _e(1, AttendanceStatus.present, grade: 5),
        _e(2, AttendanceStatus.absent),
      ]),
      _lesson(2, '2026-12-09', [
        _e(1, AttendanceStatus.late, grade: 3),
        _e(2, AttendanceStatus.excused),
      ]),
      _lesson(3, '2026-12-11', [
        _e(1, AttendanceStatus.present, grade: 4, tags: 'Активен'),
        _e(2, AttendanceStatus.present),
      ]),
      _lesson(4, '2026-12-14', [_e(1, AttendanceStatus.absent)],
          status: 'planned'),
    ];

    test('ученик: посещаемость, средняя, пропуски, последние занятия', () {
      final st = computeStudentStats(history, studentId: 1, name: 'Ученик 1');
      expect(st.lessons, 3, reason: 'запланированное не считается');
      expect(st.attended, 3);
      expect(st.attendancePct, 100);
      expect(st.absences, 0);
      expect(st.averageGrade, closeTo(4.0, 1e-9));
      expect(st.recent.first.date, '2026-12-11');
      expect(st.recent.first.tags, 'Активен');

      final s2 = computeStudentStats(history, studentId: 2, name: 'Ученик 2');
      expect(s2.attended, 1);
      expect(s2.absences, 2);
      expect(s2.attendancePct, 33);
      expect(s2.averageGrade, isNull);
    });

    test('нет занятий: проценты и средняя — null', () {
      final st = computeStudentStats(const [], studentId: 1, name: 'A');
      expect(st.attendancePct, isNull);
      expect(st.averageGrade, isNull);
      expect(groupAttendancePct(const []), isNull);
    });

    test('посещаемость группы по всем отметкам', () {
      // 3 занятия × 2 ученика = 6 отметок, были: 1+1+1+0+0+1 = 4 из 6.
      expect(groupAttendancePct(history), 67);
    });

    test('формат средней: запятая для ru/tg, точка для en', () {
      expect(formatAverage(4.25), '4,3');
      expect(formatAverage(4.0, comma: false), '4.0');
    });

    test('оценки группы: 4 последних занятия, «б» и пустые ячейки', () {
      const students = [
        GroupStudent(id: 1, name: 'Ученик 1', coin: 0),
        GroupStudent(id: 2, name: 'Ученик 2', coin: 0),
        GroupStudent(id: 3, name: 'Нет отметок', coin: 0),
      ];
      final book = buildGradebook(history, students);
      expect(book.dates, ['2026-12-07', '2026-12-09', '2026-12-11']);
      expect(book.rows.map((r) => r.studentId), [1, 2, 3],
          reason: 'порядок ростера сохранён');
      final r1 = book.rows[0].cells;
      expect([for (final c in r1) c.grade], [5, 3, 4]);
      final r2 = book.rows[1].cells;
      expect(r2[0].kind, GradeCellKind.empty, reason: 'пропуск без причины');
      expect(r2[1].kind, GradeCellKind.sick, reason: 'уважительная — «б»');
      expect(r2[2].kind, GradeCellKind.empty, reason: 'был, оценки нет');
      expect(book.rows[2].cells.every((c) => c.kind == GradeCellKind.empty),
          isTrue);

      final many = [
        for (var i = 1; i <= 6; i++)
          _lesson(10 + i, '2026-11-0$i',
              [_e(1, AttendanceStatus.present, grade: 5)]),
      ];
      final last4 = buildGradebook(many, students);
      expect(last4.dates, hasLength(4));
      expect(last4.dates.last, '2026-11-06');
    });

    test('тон оценки: пятибалльная и стобалльная шкалы', () {
      expect(gradeTone(5, 5), GradeTone.good);
      expect(gradeTone(4, 5), GradeTone.good);
      expect(gradeTone(3, 5), GradeTone.fair);
      expect(gradeTone(2, 5), GradeTone.poor);
      expect(gradeTone(85, 100), GradeTone.good);
      expect(gradeTone(65, 100), GradeTone.fair);
      expect(gradeTone(40, 100), GradeTone.poor);
    });

    test('«Открыть журнал»: идущее, ближайшее, последнее проведённое', () {
      LessonSlot slot(String date, String st,
              {String status = 'planned', DateTime? opened, int g = 1}) =>
          LessonSlot(
              groupId: g,
              groupName: 'g',
              courseName: 'c',
              branchName: 'b',
              date: date,
              weekday: 0,
              startTime: st,
              durationMin: 60,
              status: status,
              openedAt: opened);
      final now = DateTime(2026, 12, 14, 12);
      final running =
          slot('2026-12-14', '11:30', opened: DateTime(2026, 12, 14, 11, 31));
      final later = slot('2026-12-15', '10:00');
      final done = slot('2026-12-13', '10:00', status: 'conducted');
      expect(pickJournalSlot([later, done, running], 1, now), same(running));
      expect(pickJournalSlot([later, done], 1, now), same(later));
      expect(pickJournalSlot([done], 1, now), same(done));
      expect(
          pickJournalSlot([slot('2026-12-15', '10:00', g: 2)], 1, now), isNull);
    });

    test('статус плитки расписания', () {
      LessonSlot slot(String status, String start, {DateTime? opened}) =>
          LessonSlot(
              groupId: 1,
              groupName: 'g',
              courseName: 'c',
              branchName: 'b',
              date: '2026-12-14',
              weekday: 0,
              startTime: start,
              durationMin: 60,
              status: status,
              openedAt: opened);
      final now = DateTime(2026, 12, 14, 12);
      expect(scheduleSlotStatus(slot('conducted', '09:00'), now),
          ScheduleSlotStatus.conducted);
      expect(
          scheduleSlotStatus(
              slot('planned', '11:30', opened: DateTime(2026, 12, 14, 11, 31)),
              now),
          ScheduleSlotStatus.inProgress);
      expect(scheduleSlotStatus(slot('planned', '09:00'), now),
          ScheduleSlotStatus.unmarked);
      expect(scheduleSlotStatus(slot('planned', '18:00'), now),
          ScheduleSlotStatus.upcoming);
    });
  });

  group('подбор обложки', () {
    test('предмет → фото', () {
      expect(coverAssetFor('Web Frontend Start'), CoverAssets.webDev);
      expect(coverAssetFor('Python Junior A2'), CoverAssets.python);
      expect(coverAssetFor('Алгебра 9-класс Профи'), CoverAssets.math);
      expect(coverAssetFor('English Pre-Intermediate'), CoverAssets.english);
      expect(coverAssetFor('Графический дизайн'), CoverAssets.design);
      expect(coverAssetFor('Физика 8 класс'), CoverAssets.science);
      expect(coverAssetFor('Химия'), CoverAssets.science);
      expect(coverAssetFor('Биология'), CoverAssets.nature);
      expect(coverAssetFor('Творчество для детей'), CoverAssets.artKids);
      expect(coverAssetFor('Что-то непонятное'), CoverAssets.classroom);
      expect(coverAssetFor(''), CoverAssets.classroom);
    });
  });
}
