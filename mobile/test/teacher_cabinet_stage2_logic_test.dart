import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/person_avatar.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/chat/teacher_chat_logic.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/journal/lesson_finish_summary.dart';
import 'package:liniya_mobile/core/journal/today_summary.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/teacher_chat_models.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/behavior_tags.dart';
import 'package:liniya_mobile/features/teacher/teacher_tabs.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/l10n/teacher_cabinet_strings.dart';

LessonSlot _slot({
  required int groupId,
  required String date,
  String start = '10:00',
  String status = 'planned',
  DateTime? openedAt,
}) =>
    LessonSlot(
      groupId: groupId,
      groupName: 'Группа $groupId',
      courseName: 'Курс',
      branchName: 'Филиал',
      date: date,
      weekday: 0,
      startTime: start,
      durationMin: 60,
      status: status,
      openedAt: openedAt,
    );

TeacherGroup _group(int id, int members) => TeacherGroup(
      id: id,
      name: 'Группа $id',
      course: 'Курс',
      branch: 'Филиал',
      days: const [],
      startTime: '10:00',
      durationMin: 60,
      endTime: '11:00',
      scheduleLabel: '',
      membersCount: members,
      capacity: 20,
    );

LessonDto _lesson(
        {DateTime? opened,
        DateTime? conducted,
        String topic = '',
        String hw = ''}) =>
    LessonDto(
      id: 1,
      groupId: 1,
      date: '2026-12-14',
      startTime: '10:00',
      durationMin: 90,
      status: 'conducted',
      adHoc: false,
      openedAt: opened,
      conductedAt: conducted,
      topic: topic,
      homework: hw,
    );

AttendanceEntry _entry(int id, AttendanceStatus st,
        {String tags = '', String comment = ''}) =>
    AttendanceEntry(
        studentId: id,
        name: 'Ученик $id',
        status: st,
        tags: tags,
        comment: comment);

void main() {
  group('вкладки кабинета преподавателя', () {
    test('порядок: Мой день, Группы, Чаты, Материалы, Профиль', () {
      expect(kTeacherTabToday, 0);
      expect(kTeacherTabGroups, 1);
      expect(kTeacherTabChats, 2);
      expect(kTeacherTabMaterials, 3);
      expect(kTeacherTabProfile, 4);
    });
  });

  group('buildTodaySummary', () {
    final now = DateTime(2026, 12, 14, 12, 0);
    const today = '2026-12-14';

    test('считает уроки, учеников (группа один раз) и начисления за месяц', () {
      final slots = [
        _slot(groupId: 1, date: today, start: '09:00', status: 'conducted'),
        _slot(groupId: 1, date: today, start: '15:00'),
        _slot(groupId: 2, date: today, start: '16:00'),
        _slot(groupId: 3, date: '2026-12-15'),
      ];
      final accruals = [
        SalaryAccrual(
            id: 1,
            teacherId: 1,
            lessonId: 1,
            amountDirams: 5000,
            schemeType: 'fixed',
            detail: '',
            at: DateTime(2026, 12, 3)),
        SalaryAccrual(
            id: 2,
            teacherId: 1,
            lessonId: 2,
            amountDirams: 7000,
            schemeType: 'fixed',
            detail: '',
            at: DateTime(2026, 11, 28)),
      ];
      final sum = buildTodaySummary(
        slots: slots,
        groups: [_group(1, 8), _group(2, 5), _group(3, 99)],
        accruals: accruals,
        now: now,
      );
      expect(sum.today.length, 3);
      expect(sum.conducted, 1);
      expect(sum.studentsTotal, 13);
      expect(sum.monthDirams, 5000);
      expect(sum.next?.startTime, '15:00');
    });

    test('прошедший непроведённый урок — «без отметок»; идущий — running', () {
      final unmarked = _slot(groupId: 1, date: today, start: '08:00');
      final running = _slot(
          groupId: 2,
          date: today,
          start: '11:30',
          openedAt: DateTime(2026, 12, 14, 11, 31));
      final later = _slot(groupId: 3, date: today, start: '17:00');
      final sum = buildTodaySummary(
        slots: [unmarked, running, later],
        groups: const [],
        accruals: const [],
        now: now,
      );
      expect(sum.unmarked, [unmarked]);
      expect(sum.running, running);
      expect(sum.stateOf(unmarked, now), TodaySlotState.unmarked);
      expect(sum.stateOf(running, now), TodaySlotState.running);
      expect(sum.stateOf(later, now), TodaySlotState.next);
    });

    test('день без уроков: пусто, следующий — завтрашний', () {
      final tomorrow = _slot(groupId: 1, date: '2026-12-15');
      final sum = buildTodaySummary(
        slots: [tomorrow],
        groups: const [],
        accruals: const [],
        now: now,
      );
      expect(sum.today, isEmpty);
      expect(sum.next, tomorrow);
      expect(sum.monthDirams, 0);
    });
  });

  group('buildLessonFinishSummary', () {
    test('фактическая длительность, счётчики и родители без денег', () {
      final opened = DateTime(2026, 12, 14, 10, 2);
      final sum = buildLessonFinishSummary(
        lesson: _lesson(
          opened: opened,
          conducted: opened.add(const Duration(minutes: 95)),
          topic: 'Flexbox',
          hw: 'Задача 5',
        ),
        entries: [
          _entry(1, AttendanceStatus.present),
          _entry(2, AttendanceStatus.present, tags: 'Сдал ДЗ'),
          _entry(3, AttendanceStatus.late),
          _entry(4, AttendanceStatus.absent),
          _entry(5, AttendanceStatus.excused),
        ],
        now: DateTime(2026, 12, 14, 13),
      );
      expect(sum.plannedMin, 90);
      expect(sum.actualMin, 95);
      expect(sum.present, 2);
      expect(sum.late, 1);
      expect(sum.absent, 1);
      expect(sum.excused, 1);
      expect(sum.parentNotices, 4);
      expect(sum.hasTopic, isTrue);
      expect(sum.hasHomework, isTrue);
    });

    test('урок не запускали кнопкой: фактической длительности нет', () {
      final sum = buildLessonFinishSummary(
        lesson: _lesson(),
        entries: [_entry(1, AttendanceStatus.present)],
        now: DateTime(2026, 12, 14, 13),
      );
      expect(sum.actualMin, isNull);
      expect(sum.startedAt, isNull);
      expect(sum.parentNotices, 0);
      expect(sum.hasTopic, isFalse);
      expect(sum.hasHomework, isFalse);
    });
  });

  group('чаты преподавателя', () {
    final now = DateTime(2026, 12, 14, 12);
    final chats = [
      TeacherChatPreview(
          id: 1,
          kind: TeacherChatKind.parent,
          title: 'Мама Нигины',
          subtitle: 'Web',
          lastMessage: 'a',
          lastAt: now,
          unread: 2),
      TeacherChatPreview(
          id: 2,
          kind: TeacherChatKind.group,
          title: 'Web Frontend',
          subtitle: '',
          lastMessage: 'b',
          lastAt: now,
          unread: 1,
          parentsCount: 13),
      TeacherChatPreview(
          id: 3,
          kind: TeacherChatKind.center,
          title: 'Администратор',
          subtitle: 'центр',
          lastMessage: 'c',
          lastAt: now.subtract(const Duration(days: 2))),
    ];

    test('сортировка: новые сверху, при равенстве по id', () {
      expect(filterChats(chats).map((c) => c.id), [1, 2, 3]);
    });

    test('фильтр по виду и поиску', () {
      expect(filterChats(chats, kind: TeacherChatKind.group).map((c) => c.id),
          [2]);
      expect(filterChats(chats, query: ' нигины ').map((c) => c.id), [1]);
      expect(filterChats(chats, query: 'нет такого'), isEmpty);
    });

    test('totalUnread суммирует по всем чатам', () {
      expect(totalUnread(chats), 3);
      expect(totalUnread(const []), 0);
    });

    test('chatTimeLabel: время, вчера, день недели, дата', () {
      final s = AppStrings(AppLocale.ru);
      expect(chatTimeLabel(DateTime(2026, 12, 14, 9, 5), now, s), '09:05');
      expect(chatTimeLabel(DateTime(2026, 12, 13, 20), now, s), 'Вчера');
      expect(chatTimeLabel(DateTime(2026, 12, 11, 20), now, s), 'Пт');
      expect(chatTimeLabel(DateTime(2026, 11, 1), now, s), '01.11');
    });

    test('mock отдаёт чаты, HTTP — notAvailable', () async {
      final mock =
          await MockEduRepository().listTeacherChats(teacherId: 1, token: 't');
      expect(mock, isNotEmpty);
      expect(
        () => HttpEduRepository(baseUrl: 'http://x')
            .listTeacherChats(teacherId: 1, token: 't'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('аватары и теги', () {
    test('initialsOf: две буквы, пустое имя — «?»', () {
      expect(initialsOf('Нигина Рахимова'), 'НР');
      expect(initialsOf('  мадина '), 'М');
      expect(initialsOf('   '), '?');
    });

    test('AvatarPalette.forName стабилен и в пределах палитры', () {
      final a = AvatarPalette.forName('Нигина Рахимова');
      expect(identical(a, AvatarPalette.forName('Нигина Рахимова')), isTrue);
      expect(AvatarPalette.all, contains(a));
    });

    test('тег «Отлично вёл себя» есть среди положительных и не замечание', () {
      expect(kPositiveBehaviorTags, contains('Отлично вёл себя'));
      expect(isWarningBehaviorTag('Отлично вёл себя'), isFalse);
      expect(isWarningBehaviorTag('Мешал на уроке'), isTrue);
      expect(parseBehaviorTags('Сдал ДЗ, , Помог группе'),
          ['Сдал ДЗ', 'Помог группе']);
    });

    test('behaviorTagLabel локализует новый тег', () {
      expect(AppStrings(AppLocale.ru).behaviorTagLabel('Отлично вёл себя'),
          'Отлично вёл себя');
      expect(AppStrings(AppLocale.en).behaviorTagLabel('Отлично вёл себя'),
          isNot('Отлично вёл себя'));
    });
  });
}
