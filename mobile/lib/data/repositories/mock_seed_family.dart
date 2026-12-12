import '../../core/salary/salary_calc.dart';
import '../models/journal_models.dart';
import '../models/role_models.dart';
import 'mock_seed_catalog.dart';
import 'mock_seed_groups.dart';
import 'mock_seed_lessons.dart';

const _wd = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

String _dm(String ymd) {
  final p = ymd.split('-');
  return '${p[2]}.${p[1]}';
}

/// Дети родителя из групп центра 2 (Умед Плюс): 20 «Робототехника Arduino» и 21 «Python Kids».
/// Данные берутся из тех же групп и истории занятий, поэтому имена, посещаемость и оценки совпадают
/// с журналом преподавателя.
class SeedFamily {
  SeedFamily(DateTime now, Map<int, List<TeacherGroup>> groups, SeedLessons lessons) {
    final today = DateTime(now.year, now.month, now.day);
    final center2 = groups[2]!;
    final picks = [
      (center2.firstWhere((g) => g.id == 20), 0, 9),
      (center2.firstWhere((g) => g.id == 21), 1, 8),
    ];
    var eventId = 5000;
    var invoiceId = 710;
    for (final (g, idx, age) in picks) {
      final st = g.students[idx];
      final spec = SeedGroups.spec(g.id);
      // Посещаемость и оценки из истории занятий группы.
      final lessonIds = [
        for (final e in lessons.keyToId.entries)
          if (e.key.startsWith('${g.id}|')) e.value,
      ]..sort((a, b) => lessons.lessonsById[b]!.date
          .compareTo(lessons.lessonsById[a]!.date));
      final records = <AttendanceRecordItem>[];
      final grades = <StudentGradeItem>[];
      var attended = 0;
      for (final lid in lessonIds) {
        final l = lessons.lessonsById[lid]!;
        final e = lessons.attendance[lid]!.firstWhere((x) => x.studentId == st.id);
        final ok = e.status == AttendanceStatus.present ||
            e.status == AttendanceStatus.late;
        if (ok) attended++;
        records.add(AttendanceRecordItem(
          id: 40000 + lid,
          childId: st.id,
          dateLabel: _dm(l.date),
          timeLabel: l.startTime,
          subject: g.course,
          status: e.status.apiValue,
          lateMin: e.lateMin,
          grade: e.grade,
          maxGrade: g.gradeScale,
          tag: e.tags,
        ));
        if (e.grade != null && grades.length < 3) {
          grades.add(StudentGradeItem(
            subject: g.name,
            topic: l.topic,
            dateLabel: _dm(l.date),
            grade: e.grade!,
            maxGrade: g.gradeScale,
            tag: e.tags,
          ));
        }
      }
      final pct = lessonIds.isEmpty ? 100 : attended * 100 ~/ lessonIds.length;
      children.add(ParentChildSummary(
        id: st.id,
        name: st.name,
        groupName: g.name,
        branchName: g.branch,
        coins: st.coin,
        attendancePct: pct,
        lessonsLeft: 3 + g.id % 5,
        lastStatus: records.isEmpty
            ? ''
            : 'Занятие ${records.first.dateLabel}: ${records.first.status}',
        age: age,
        recentGrades: grades,
      ));
      attendance[st.id] = records;

      // Расписание на 3 недели вперёд.
      final events = <ScheduleEventItem>[];
      final topics = seedCatalog[spec.subject]!;
      var n = 0;
      for (var d = 0; d < 21; d++) {
        final day = today.add(Duration(days: d));
        final wd = (day.weekday + 6) % 7;
        if (!g.days.contains(wd)) continue;
        events.add(ScheduleEventItem(
          id: ++eventId,
          dateLabel: d == 0
              ? 'Сегодня'
              : d == 1
                  ? 'Завтра'
                  : _dm(seedYmd(day)),
          weekdayShort: _wd[wd],
          timeRange: '${g.startTime}–${g.endTime}',
          subject: g.course,
          groupName: g.name,
          branchName: g.branch,
          teacherName: 'Бахтиёр Саидов',
          room: 'Каб. ${2 + g.id % 6}',
          topic: topics[(lessonIds.length + n) % topics.length].title,
          homework: topics[(lessonIds.length + n) % topics.length].task,
          isToday: d == 0,
        ));
        n++;
      }
      schedules[st.id] = events;

      // Счета: оплаченный за прошлый месяц, текущий и (у второго ребёнка) просроченный.
      final price = spec.terms.type == 'perhead' ? 18 * spec.terms.rateDirams : 42000;
      String due(int days) => seedYmd(today.add(Duration(days: days)));
      invoices.add(ParentInvoice(
        id: ++invoiceId,
        childId: st.id,
        childName: st.name,
        title: 'Начисление · ${g.name} · прошлый месяц',
        amountDirams: price,
        dueDate: due(-25),
        paid: true,
        paidAt: now.subtract(const Duration(days: 27)),
        paymentMethod: 'acquiring_card',
      ));
      invoices.add(ParentInvoice(
        id: ++invoiceId,
        childId: st.id,
        childName: st.name,
        title: 'Начисление · ${g.name} · текущий месяц',
        amountDirams: price,
        dueDate: due(4 + idx * 3),
        paid: false,
      ));
      if (idx == 1) {
        invoices.add(ParentInvoice(
          id: ++invoiceId,
          childId: st.id,
          childName: st.name,
          title: 'Дополнительно · турнирный взнос',
          amountDirams: 15000,
          dueDate: due(-3),
          paid: false,
          overdue: true,
        ));
      }
    }
    _notifications(now, groups);
    _pointHistory(now);
  }

  final List<ParentChildSummary> children = [];
  final Map<int, List<AttendanceRecordItem>> attendance = {};
  final Map<int, List<ScheduleEventItem>> schedules = {};
  final List<ParentInvoice> invoices = [];
  final Map<String, List<AppNotification>> notifications = {};

  /// Дополнительная история баллов демо-ученика (старше базовых записей).
  final List<PointHistoryItem> studentPointHistory = [];

  void _notifications(DateTime now, Map<int, List<TeacherGroup>> groups) {
    var id = 100;
    AppNotification n(
      String role,
      String kind,
      String title,
      String body,
      Duration ago, {
      bool read = true,
      String? targetKind,
      int? targetId,
      String? targetDate,
      int? centerId,
    }) {
      final item = AppNotification(
        id: ++id,
        title: title,
        body: body,
        kind: kind,
        createdAt: now.subtract(ago),
        read: read,
        targetKind: targetKind,
        targetId: targetId,
        targetDate: targetDate,
        centerId: centerId,
      );
      notifications.putIfAbsent(role, () => []).add(item);
      return item;
    }

    // Преподаватель: занятия, оценки, выплаты, объявления с прямыми переходами.
    n('teacher', 'lesson', 'Завтра занятие в 15:30', 'Шахматы: начальный уровень · Филиал Сино (82 мкр).', const Duration(hours: 6), read: false, targetKind: 'schedule', centerId: 1);
    n('teacher', 'lesson', 'Занятие в Худжанде', 'Подготовка к поступлению: физмат · Сино Академия · Худжанд, 17:00.', const Duration(hours: 9), read: false, targetKind: 'schedule', centerId: 1);
    n('teacher', 'grade', 'Сданы новые работы', 'Python Junior A2: 6 заданий ждут проверки.', const Duration(hours: 12), read: false, targetKind: 'review_queue', targetId: 10, centerId: 1);
    n('teacher', 'grade', 'Работа сдана после срока', 'Математика 8 класс (Куляб): 3 работы сданы с опозданием.', const Duration(days: 1), targetKind: 'review_queue', centerId: 2);
    n('teacher', 'salary', 'Выплата за прошлый месяц', 'Проведено 38 занятий в 3 центрах: выплата сформирована.', const Duration(days: 3), targetKind: 'salary', centerId: 1);
    n('teacher', 'payment', 'Оплата за месяц', 'В группе English Kids A1 оплатили месяц 14 из 18 учеников.', const Duration(days: 2), targetKind: 'group', targetId: 20, centerId: 2);
    n('teacher', 'announcement', 'Собрание преподавателей', 'Пятница, 18:00, Сино Академия: итоги месяца и план на декабрь.', const Duration(days: 4), targetKind: 'schedule', centerId: 1);
    n('teacher', 'announcement', 'Новые методические материалы', 'В каталоге центра появились конспекты по подготовке к НЦТ.', const Duration(days: 6), targetKind: 'materials', centerId: 1);
    n('teacher', 'lesson', 'Замена преподавателя', 'Русский язык: подготовка к тесту (Худжанд) — замена в четверг, 16:00.', const Duration(days: 5), targetKind: 'schedule', centerId: 1);
    n('teacher', 'points', 'Бюджет баллов почти исчерпан', 'Python Junior A2: проверьте остаток недельного лимита группы.', const Duration(days: 7), targetKind: 'group', targetId: 10, centerId: 1);
    n('teacher', 'test', 'Тест ждёт ручной проверки', 'Python: 4 ответа с эссе требуют вашей оценки.', const Duration(days: 8), targetKind: 'review_queue', centerId: 1);
    n('teacher', 'grade', 'Оценки выставлены', 'Алгебра 9-класс Профи — пробный тест № 1 проверен.', const Duration(days: 10), targetKind: 'group', targetId: 11, centerId: 1);

    // Ученик: занятия, оценки, баллы, объявления.
    n('student', 'grade', 'Оценка за домашнее: 5', 'Python Junior A2 · «Циклы for и while». Хорошая работа!', const Duration(hours: 5), read: false);
    n('student', 'lesson', 'Завтра занятие в 14:00', 'Python Junior A2 · Филиал Центр (Рудаки).', const Duration(hours: 18), read: false);
    n('student', 'points', 'Вы получили +30 баллов', 'Отличная работа на уроке «Функции».', const Duration(days: 2));
    n('student', 'test', 'Новый тест', '«Python: переменные, циклы и функции» — доступен до пятницы.', const Duration(days: 3));
    n('student', 'announcement', 'Каникулы', 'Зимние каникулы: занятия возобновятся 9 января.', const Duration(days: 5));
    n('student', 'grade', 'Работа ждёт доработки', 'Преподаватель оставил комментарий к заданию «Списки и срезы».', const Duration(days: 6));
    n('student', 'points', 'Баллы скоро сгорят', '120 баллов действуют до конца месяца.', const Duration(days: 8));
    n('student', 'lesson', 'Занятие перенесено', 'Урок в субботу начнётся в 11:30.', const Duration(days: 9));

    // Родитель: занятия, оценки, оплата, объявления.
    n('parent', 'lesson', 'Занятие завтра', 'English Kids A1 · Умед Плюс · Бохтар, 16:00.', const Duration(hours: 8), read: false);
    n('parent', 'grade', 'Новая оценка', 'Шахматы юниоры: оценка 5 за занятие.', const Duration(days: 1), read: false);
    n('parent', 'payment', 'Счёт на оплату', 'Начисление за месяц по группе English Kids A1: срок оплаты через 4 дня.', const Duration(days: 2), read: false);
    n('parent', 'payment', 'Просрочен счёт', 'Турнирный взнос — срок оплаты истёк 3 дня назад.', const Duration(days: 3));
    n('parent', 'lesson', 'Пропуск занятия', 'Ребёнок не пришёл на занятие по шахматам: сообщите причину.', const Duration(days: 4));
    n('parent', 'announcement', 'Родительское собрание', 'Суббота, 12:00, филиал Бохтар: итоги четверти.', const Duration(days: 6));
    n('parent', 'announcement', 'Режим работы в праздники', 'Центр не работает 8 марта; занятия переносятся.', const Duration(days: 11));
    n('parent', 'points', 'Баллы за успехи', 'Ребёнку начислено +20 баллов за участие в турнире.', const Duration(days: 12));

    // Администратор центра.
    n('center_admin', 'lesson', 'Пропуск без предупреждения', 'Бохтар: 3 ученика не пришли на English Kids A1.', const Duration(hours: 7), read: false);
    n('center_admin', 'payment', 'Просроченные платежи', 'В центре 9 просроченных счетов на сумму 1 260 с.', const Duration(days: 1), read: false);
    n('center_admin', 'announcement', 'Заявка на пробное занятие', 'Худжанд: новая заявка на «Подготовку к поступлению».', const Duration(days: 2));
    n('center_admin', 'test', 'Низкий результат теста', 'Математика 8 класс (Куляб): средний балл 48%.', const Duration(days: 3));
    n('center_admin', 'grade', 'Жалоба в оценке качества', 'Родитель поставил 2 из 5 за занятие по русскому.', const Duration(days: 5));
    n('center_admin', 'salary', 'Зарплатная ведомость', 'Ведомость за прошлый месяц готова к подтверждению.', const Duration(days: 6));
  }

  void _pointHistory(DateTime now) {
    const items = [
      ('Работа на уроке', 'Решил задачу у доски', 20),
      ('Домашнее задание', 'ДЗ сдано вовремя', 15),
      ('Мини-тест', 'Результат выше 90%', 40),
      ('Помощь однокласснику', 'Объяснил тему', 10),
      ('Обмен на награду', 'Блокнот «Линия»', -120),
      ('Проект', 'Защита мини-проекта', 60),
      ('Посещаемость', 'Месяц без пропусков', 50),
      ('Олимпиада', 'Участие в олимпиаде центра', 80),
      ('Обмен на награду', 'Скидка 10% на оплату месяца', -200),
      ('Работа на уроке', 'Лучший ответ дня', 25),
    ];
    for (var i = 0; i < 20; i++) {
      final it = items[i % items.length];
      final d = now.subtract(Duration(days: 12 + i * 3));
      studentPointHistory.add(PointHistoryItem(
        id: 1000 + i,
        title: it.$1,
        reason: it.$2,
        delta: it.$3,
        dateLabel:
            '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}',
        expiresLabel: it.$3 > 0 ? 'до ${d.add(const Duration(days: 180)).day.toString().padLeft(2, '0')}.${d.add(const Duration(days: 180)).month.toString().padLeft(2, '0')}' : null,
      ));
    }
  }
}

/// Карточки ставок для курсов, которых нет в базовых данных (по одной на пару «центр — курс»).
/// Группы с иными условиями получают переопределение по идентификатору группы.
Map<int, List<RateCard>> buildSeedRateCards(Map<int, List<RateCard>> existing) {
  final out = <int, List<RateCard>>{};
  var id = 100;
  for (final spec in seedGroupSpecs) {
    final known = [...(existing[spec.centerId] ?? const <RateCard>[]), ...(out[spec.centerId] ?? const <RateCard>[])];
    final idx = known.indexWhere((c) => c.course == spec.course);
    if (idx < 0) {
      out.putIfAbsent(spec.centerId, () => []).add(RateCard(
            id: ++id,
            centerId: spec.centerId,
            course: spec.course,
            terms: spec.terms,
          ));
    }
  }
  return out;
}
