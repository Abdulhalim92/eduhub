import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/grading/quiz_models.dart';
import 'package:liniya_mobile/core/salary/accrual_query.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

const _t = 't';

void main() {
  late MockEduRepository repo;
  setUp(() => repo = MockEduRepository());

  Future<List<TeacherGroup>> groups(int c) =>
      repo.listTeacherGroups(c, 1, token: _t);

  group('демо-данные: группы и ученики', () {
    test('в каждом центре 2–3 группы по прототипу, в каждой 5–10 учеников, имена уникальны',
        () async {
      for (final c in [1, 2, 3]) {
        final gs = await groups(c);
        expect(gs.length, inInclusiveRange(2, 3), reason: 'центр $c');
        for (final g in gs) {
          expect(g.students.length, inInclusiveRange(5, 10), reason: g.name);
          expect(g.membersCount, g.students.length);
          expect(g.students.map((s) => s.name).toSet().length,
              g.students.length,
              reason: 'без повторов имён в ${g.name}');
          expect(g.days, isNotEmpty);
        }
      }
    });

    test('идентификаторы учеников уникальны во всех центрах', () async {
      final ids = <int>[];
      for (final c in [1, 2, 3]) {
        for (final g in await groups(c)) {
          ids.addAll(g.students.map((s) => s.id));
        }
      }
      expect(ids.toSet().length, ids.length);
    });

    test('города: Душанбе, Худжанд, Бохтар, Куляб; предметы разнообразны',
        () async {
      final branches = <String>[];
      for (final c in [1, 2, 3]) {
        branches.addAll(
            (await repo.listBranches(c, token: _t)).map((b) => b.address));
      }
      for (final city in ['Душанбе', 'Худжанд', 'Бохтар', 'Куляб']) {
        expect(branches.any((a) => a.endsWith(city)), true, reason: city);
      }
      final courses = {
        for (final c in [1, 2, 3])
          for (final g in await groups(c)) g.course,
      };
      for (final w in ['Python', 'Математика', 'Веб-разработка', 'Робототехника', 'Английский']) {
        expect(courses.any((c) => c.contains(w)), true, reason: w);
      }
    });

    test('данные детерминированы: два экземпляра дают одинаковые группы и учеников',
        () async {
      final other = MockEduRepository();
      for (final c in [1, 2, 3]) {
        final a = await groups(c);
        final b = await other.listTeacherGroups(c, 1, token: _t);
        expect(a.map((g) => '${g.id}:${g.students.map((s) => '${s.id}${s.name}').join()}'),
            b.map((g) => '${g.id}:${g.students.map((s) => '${s.id}${s.name}').join()}'));
      }
    });

    test('расписание: слоты на несколько недель, история проведённых занятий',
        () async {
      final now = DateTime.now();
      String ymd(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final slots = await repo.listScheduleSlots(
          centerId: 3,
          teacherId: 1,
          fromDate: ymd(now.subtract(const Duration(days: 42))),
          toDate: ymd(now.add(const Duration(days: 28))),
          token: _t);
      expect(slots.length, greaterThanOrEqualTo(50));
      expect(slots.where((s) => s.status == 'conducted').length, greaterThan(20));
      expect(slots.where((s) => s.status == 'planned').length, greaterThan(10));
    });
  });

  group('демо-данные: материалы и сдачи', () {
    test('в центре 1 есть 10 тем и 20+ материалов, страниц больше одной',
        () async {
      final topics = await repo.listTopics(centerId: 1, token: _t);
      expect(topics.length, greaterThanOrEqualTo(10), reason: 'центр 1');
      final p = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          pageSize: 10,
          token: _t);
      expect(p.total, greaterThan(20), reason: 'центр 1');
      expect(p.hasMore, true);
      expect(p.entries.length, 10);
      for (final c in [2, 3]) {
        final t = await repo.listTopics(centerId: c, token: _t);
        expect(t.length, greaterThanOrEqualTo(2), reason: 'центр $c');
      }
    });

    test('статусы: черновик, опубликовано, архив; практика и домашнее; все форматы',
        () async {
      final all = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          pageSize: 5000,
          token: _t);
      final items = all.entries.map((e) => e.item).toList();
      expect(items.map((i) => i.status).toSet(), PublishStatus.values.toSet());
      expect(
          items
              .where((i) => i.kind == ContentKind.assignment)
              .map((i) => i.assignmentKind)
              .toSet(),
          AssignmentKind.values.toSet());
      expect(
          items.where((i) => i.kind == ContentKind.material).map((i) => i.format).toSet(),
          MaterialFormat.values.toSet());
      expect(items.any((i) => i.kind == ContentKind.quiz), true);
      expect(items.any((i) => i.openAt != null && i.openAt!.isAfter(DateTime.now())), true,
          reason: 'есть материалы с отложенным открытием');
    });

    test('сдачи: не сдано, сдано, проверено, с опозданием', () async {
      final all = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all, kind: ContentKind.assignment),
          pageSize: 5000,
          token: _t);
      var late = 0, graded = 0, pending = 0, missing = 0;
      for (final e in all.entries) {
        final p = all.progress[e.item.id]!;
        missing += p.notSubmitted;
        final subs = await repo.listAssignmentSubmissions(
            centerId: 1, itemId: e.item.id, token: _t);
        for (final s in subs) {
          if (e.item.dueAt != null && s.submittedAt.isAfter(e.item.dueAt!)) late++;
          if (s.isGraded) {
            graded++;
          } else {
            pending++;
          }
        }
      }
      expect([late, graded, pending, missing].every((n) => n > 0), true,
          reason: 'late=$late graded=$graded pending=$pending missing=$missing');
    });

    test('пустые состояния достижимы фильтрами', () async {
      final p = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(
              view: ContentView.all,
              kind: ContentKind.quiz,
              status: PublishStatus.draft),
          token: _t);
      expect(p.total, 0);
      final s = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(search: 'нет-такого-слова'),
          token: _t);
      expect(s.total, 0);
    });
  });

  group('демо-данные: тесты и зарплата', () {
    test('есть тест со всеми шестью типами вопросов', () async {
      final courses = await repo.listMyCourses(teacherId: 1, token: _t);
      final types = <QuizQuestionType>{};
      for (final c in courses) {
        for (final t in c.tests) {
          if (t.questions.map((q) => q.type).toSet().length ==
              QuizQuestionType.values.length) {
            types.addAll(t.questions.map((q) => q.type));
          }
        }
      }
      expect(types, QuizQuestionType.values.toSet());
    });

    test('начисления: 6 месяцев, три схемы, все статусы, 2+ страницы по 15',
        () async {
      final page = await repo.listSalaryAccrualsPage(
          teacherId: 1,
          filters: AccrualFilters.empty,
          pageSize: 15,
          token: _t);
      expect(page.total, greaterThan(30));
      expect(page.items.length, 15);
      final all = await repo.listSalaryAccrualsPage(
          teacherId: 1,
          filters: AccrualFilters.empty,
          pageSize: 100000,
          token: _t);
      final list = all.items.map((e) => e.accrual).toList();
      expect(list.map((a) => a.status).toSet(), {
        SalaryAccrual.accruedStatus,
        SalaryAccrual.postedStatus,
        SalaryAccrual.pendingStatus,
      });
      expect(list.map((a) => a.schemeType).toSet(),
          {'fixed', 'perhead', 'revshare'});
      final months = list.map((a) => '${a.at.year}-${a.at.month}').toSet();
      expect(months.length, greaterThanOrEqualTo(6));
      expect(all.items.map((e) => e.centerId).toSet(), {1, 2, 3});
      expect(list.every((a) => a.amountDirams > 0), true,
          reason: 'суммы в целых дирамах');
      expect(all.branches.length, greaterThan(5));
      final none = await repo.listSalaryAccrualsPage(
          teacherId: 1,
          filters: const AccrualFilters(centerId: 1, status: 'pending', course: 'Нет такого'),
          token: _t);
      expect(none.total, 0);
    });
  });

  group('демо-данные: родитель, ученик, уведомления', () {
    test('дети привязаны к существующим группам и входят в их списки', () async {
      final children = await repo.listParentChildren(centerId: 2, token: _t);
      final byName = {
        for (final c in [1, 2, 3])
          for (final g in await groups(c)) g.name: g,
      };
      for (final ch in children) {
        final g = byName[ch.groupName];
        expect(g, isNotNull, reason: ch.groupName);
        expect(g!.students.any((s) => s.id == ch.id && s.name == ch.name), true,
            reason: '${ch.name} должен быть в группе ${g.name}');
      }
    });

    test('история посещаемости и расписание у детей родителя', () async {
      final children = await repo.listParentChildren(centerId: 2, token: _t);
      final fresh = children.where((c) => c.branchName.startsWith('Умед')).toList();
      expect(fresh.length, 2);
      for (final c in fresh) {
        final att = await repo.listChildAttendance(centerId: 2, childId: c.id, token: _t);
        expect(att.length, greaterThanOrEqualTo(5));
        expect(att.map((a) => a.status).toSet().length, greaterThan(1));
        final sched = await repo.listChildSchedule(centerId: 2, childId: c.id, token: _t);
        expect(sched, isNotEmpty);
      }
      final inv = await repo.listParentInvoices(centerId: 2, token: _t);
      expect(inv.any((i) => i.overdue), true);
      expect(inv.any((i) => i.paid), true);
    });

    test('уведомления: занятия, оценки, оплата, объявления у всех ролей', () async {
      for (final role in ['teacher', 'student', 'parent', 'center_admin']) {
        final n = await repo.listNotifications(centerId: 1, role: role, token: _t);
        final kinds = n.map((e) => e.kind).toSet();
        expect(kinds.containsAll({'lesson', 'grade', 'announcement'}), true,
            reason: role);
        expect(n.length, greaterThan(5), reason: role);
        expect(n.map((e) => e.id).toSet().length, n.length, reason: 'id уникальны');
      }
      final p = await repo.listNotifications(centerId: 2, role: 'parent', token: _t);
      expect(p.any((e) => e.kind == 'payment'), true);
    });

    test('история баллов ученика длиннее и содержит списания', () async {
      final h = await repo.listStudentPointHistory(centerId: 3, token: _t);
      expect(h.length, greaterThan(20));
      expect(h.any((e) => e.delta < 0), true);
      expect(h.map((e) => e.id).toSet().length, h.length);
    });

    test('неизвестный центр не получает данные центра 1', () async {
      final d = await repo.loadCenterDashboard(centerId: 99, token: _t);
      expect(d.totalStudents, 0);
    });
  });
}
