import '../models/billing_models.dart';
import '../models/journal_models.dart';
import '../models/role_models.dart';

/// Преобразование DTO Go-бэкенда (backend/internal/modules/{student,parent,notify}/dto.go)
/// в модели приложения. Бэкенд — источник истины: чего в ответе нет, остаётся пустым.
///
/// Деньги: бэкенд отдаёт целые сомони (money.Diram.MarshalJSON), приложение хранит дирамы.

const int kDiramPerSomoni = 100;

/// Сомони из JSON → дирамы (целое, без float).
int somoniToDirams(Object? somoni) =>
    ((somoni as num?) ?? 0).toInt() * kDiramPerSomoni;

const _weekdayShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

String _two(int v) => v.toString().padLeft(2, '0');

String formatApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

List<Map<String, dynamic>> asMapList(Object? data) {
  final list = data is List
      ? data
      : (data is Map<String, dynamic> ? (data['items'] as List? ?? const []) : const []);
  return list.whereType<Map<String, dynamic>>().toList();
}

String _endTime(String start, int durationMin) {
  final parts = start.split(':');
  if (parts.length < 2 || durationMin <= 0) return start;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return start;
  final total = h * 60 + m + durationMin;
  return '${_two((total ~/ 60) % 24)}:${_two(total % 60)}';
}

String _timeRange(String start, int durationMin) {
  if (start.isEmpty) return '';
  final hhmm = start.length >= 5 ? start.substring(0, 5) : start;
  return durationMin > 0 ? '$hhmm–${_endTime(hhmm, durationMin)}' : hhmm;
}

/// Расписание ученика / ребёнка: GET /me/schedule, GET /me/children/:sid/schedule.
List<ScheduleEventItem> mapSchedule(Map<String, dynamic> json, {DateTime? now}) {
  final today = formatApiDate(now ?? DateTime.now());
  final group = json['group'] is Map<String, dynamic>
      ? json['group'] as Map<String, dynamic>
      : const <String, dynamic>{};
  final lessons = json['lessons'] is Map<String, dynamic>
      ? json['lessons'] as Map<String, dynamic>
      : const <String, dynamic>{};
  final duration = (group['durationMin'] as num? ?? 0).toInt();
  final groupStart = (group['startTime'] ?? '').toString();
  final out = <ScheduleEventItem>[];
  for (final slot in asMapList(lessons['slots'])) {
    final date = (slot['date'] ?? '').toString();
    final parsed = DateTime.tryParse(date);
    if (parsed == null) continue;
    final start = (slot['startTime'] ?? groupStart).toString();
    out.add(ScheduleEventItem(
      id: (slot['lessonId'] as num?)?.toInt() ??
          int.parse('${parsed.year}${_two(parsed.month)}${_two(parsed.day)}'),
      dateLabel: '${_two(parsed.day)}.${_two(parsed.month)}',
      weekdayShort: _weekdayShort[parsed.weekday - 1],
      timeRange: _timeRange(start, duration),
      subject: (group['course'] ?? '').toString(),
      groupName: (group['name'] ?? '').toString(),
      branchName: (group['branch'] ?? '').toString(),
      teacherName: (group['teacher'] ?? '').toString(),
      room: '',
      status: (slot['status'] ?? 'planned').toString(),
      isToday: date == today,
    ));
  }
  return out;
}

/// Подпись ближайшего занятия для сводки ученика (из того же ответа расписания).
String nextLessonLabel(Map<String, dynamic> schedule, {DateTime? now}) {
  final today = formatApiDate(now ?? DateTime.now());
  final group = schedule['group'] is Map<String, dynamic>
      ? schedule['group'] as Map<String, dynamic>
      : const <String, dynamic>{};
  final lessons = schedule['lessons'] is Map<String, dynamic>
      ? schedule['lessons'] as Map<String, dynamic>
      : const <String, dynamic>{};
  final duration = (group['durationMin'] as num? ?? 0).toInt();
  final slots = asMapList(lessons['slots']).where((s) =>
      (s['status'] ?? 'planned') == 'planned' &&
      (s['date'] ?? '').toString().compareTo(today) >= 0);
  if (slots.isEmpty) return '';
  final sorted = slots.toList()
    ..sort((a, b) => '${a['date']}${a['startTime']}'.compareTo('${b['date']}${b['startTime']}'));
  final slot = sorted.first;
  final date = (slot['date'] ?? '').toString();
  final parsed = DateTime.tryParse(date);
  if (parsed == null) return '';
  final day = date == today
      ? 'Сегодня'
      : '${_weekdayShort[parsed.weekday - 1]}, ${_two(parsed.day)}.${_two(parsed.month)}';
  final range = _timeRange((slot['startTime'] ?? group['startTime'] ?? '').toString(), duration);
  return range.isEmpty ? day : '$day · $range';
}

/// Сводка ученика из /me/points, /me/schedule и /me/charges.
/// Игровые поля (XP, уровень, серия) на сервере отсутствуют — остаются нулевыми.
StudentDashboard mapStudentDashboard({
  required Map<String, dynamic> points,
  required Map<String, dynamic> schedule,
  required List<Map<String, dynamic>> charges,
  DateTime? now,
}) {
  final group = schedule['group'] is Map<String, dynamic>
      ? schedule['group'] as Map<String, dynamic>
      : const <String, dynamic>{};
  var debt = 0;
  for (final c in charges) {
    debt += somoniToDirams(c['outstanding']);
  }
  return StudentDashboard(
    studentName: '',
    groupName: (group['name'] ?? '').toString(),
    courseName: (group['course'] ?? '').toString(),
    branchName: (group['branch'] ?? '').toString(),
    coins: (points['balance'] as num? ?? 0).toInt(),
    streakDays: 0,
    attendancePct: kUnknownPct,
    nextLessonTime: nextLessonLabel(schedule, now: now),
    recentGrades: const [],
    xp: 0,
    level: 1,
    levelTitle: '',
    age: 0,
    monthlyDebtDirams: debt,
  );
}

/// История баллов: GET /me/points → achievements[].
List<PointHistoryItem> mapPointHistory(Map<String, dynamic> json) {
  final items = asMapList(json['achievements']);
  final out = <PointHistoryItem>[];
  for (var i = 0; i < items.length; i++) {
    final a = items[i];
    final at = DateTime.tryParse((a['at'] ?? '').toString())?.toLocal();
    final reason = (a['reason'] ?? '').toString();
    out.add(PointHistoryItem(
      id: i + 1,
      title: reason,
      reason: reason,
      delta: (a['amount'] as num? ?? 0).toInt(),
      dateLabel: at == null ? '' : '${_two(at.day)}.${_two(at.month)}.${at.year}',
    ));
  }
  return out;
}

/// Программа курса: GET /me/materials → program.modules[].lessons[].materials[].
List<LessonMaterial> mapMaterials(Map<String, dynamic> json) {
  final program = json['program'];
  if (program is! Map<String, dynamic>) return const [];
  final out = <LessonMaterial>[];
  for (final module in asMapList(program['modules'])) {
    final moduleTitle = (module['title'] ?? '').toString();
    for (final lesson in asMapList(module['lessons'])) {
      final lessonTitle = (lesson['title'] ?? '').toString();
      for (final m in asMapList(lesson['materials'])) {
        out.add(LessonMaterial(
          id: (m['id'] as num? ?? 0).toInt(),
          groupId: 0,
          lessonId: (lesson['id'] as num?)?.toInt(),
          title: (m['name'] ?? '').toString(),
          kind: (m['type'] ?? 'plan').toString(),
          urlOrSize: (m['size'] ?? '').toString(),
          summary: '$moduleTitle · $lessonTitle',
        ));
      }
    }
  }
  return out;
}

/// Тест для прохождения: список /me/tests + деталь /me/tests/:tid (без правильных ответов).
TeacherTest mapStudentTest(
  Map<String, dynamic> listItem,
  Map<String, dynamic>? detail,
) {
  final questions = detail == null
      ? const <TestQuestion>[]
      : asMapList(detail['questions'])
          .map((q) => TestQuestion(
                text: (q['text'] ?? '').toString(),
                options: (q['options'] as List? ?? const [])
                    .map((e) => e.toString())
                    .toList(),
                // Сервер не раскрывает правильный ответ ученику.
                correct: -1,
              ))
          .toList();
  return TeacherTest(
    id: (listItem['id'] as num).toInt(),
    title: (listItem['title'] ?? '').toString(),
    questions: questions,
    myScorePct: (listItem['scorePct'] as num?)?.toInt(),
    mySubmittedAt:
        DateTime.tryParse((listItem['submittedAt'] ?? '').toString())?.toLocal(),
  );
}

/// Ребёнок родителя: GET /me/children (+ finance для остатка уроков и баллов).
ParentChildSummary mapChild(
  Map<String, dynamic> child, {
  Map<String, dynamic>? finance,
}) {
  final group = child['group'] is Map<String, dynamic>
      ? child['group'] as Map<String, dynamic>
      : const <String, dynamic>{};
  return ParentChildSummary(
    id: (child['studentId'] as num? ?? 0).toInt(),
    name: (child['name'] ?? '').toString(),
    groupName: (group['name'] ?? '').toString(),
    branchName: '',
    coins: (finance?['coin'] as num? ?? 0).toInt(),
    attendancePct: kUnknownPct,
    lessonsLeft: (finance?['lessonsPaid'] as num? ?? 0).toInt(),
    lastStatus: '',
    recentGrades: const [],
    age: 0,
  );
}

/// Начисление → счёт родителю: GET /me/children/:sid/charges.
ParentInvoice mapCharge(
  Map<String, dynamic> c, {
  required int childId,
  required String childName,
  String groupName = '',
}) {
  final period = (c['period'] ?? '').toString();
  final outstanding = somoniToDirams(c['outstanding']);
  final paid = outstanding == 0;
  return ParentInvoice(
    id: (c['id'] as num? ?? 0).toInt(),
    childName: childName,
    title: groupName.isEmpty ? period : '$groupName · $period',
    amountDirams: paid ? somoniToDirams(c['total']) : outstanding,
    // Срока оплаты на сервере нет: показываем расчётный период начисления.
    dueDate: period,
    paid: paid,
    childId: childId,
    overdue: c['overdue'] == true,
  );
}

/// Начисление → помесячная модель: GET /me/children/:sid/charges, GET /me/charges.
/// Только поля сервера: оплата баллами отдельной строкой и лишний остаток не приходят,
/// поэтому остаются нулевыми, а базовая сумма берётся из `base` (или `total`, если её нет).
MonthlyCharge mapMonthlyCharge(
  Map<String, dynamic> c, {
  required int childId,
  required String childName,
  String groupName = '',
  int centerId = 0,
}) {
  final total = somoniToDirams(c['total']);
  var base = somoniToDirams(c['base']);
  final discount = somoniToDirams(c['discount']);
  if (base == 0) base = total + discount;
  return MonthlyCharge(
    id: (c['id'] as num? ?? 0).toInt(),
    centerId: centerId,
    childId: childId,
    childName: childName,
    groupId: (c['groupId'] as num? ?? 0).toInt(),
    groupName: groupName,
    period: (c['period'] ?? '').toString(),
    baseDirams: base,
    discountDirams: discount,
    paidMoneyDirams: somoniToDirams(c['paid']),
    overdue: c['overdue'] == true,
  );
}

/// Платёж центра: GET /centers/:id/payments (PaymentDTO). Статус сервера `paid` / `refunded`;
/// «Сверен» определяется по `reconciledAt`.
ChargePayment mapCenterPayment(Map<String, dynamic> p, {int centerId = 0}) {
  DateTime? dt(Object? v) =>
      v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
  final refunded = p['status'] == 'refunded';
  final reconciled = p['reconciledAt'] != null;
  return ChargePayment(
    id: (p['id'] as num? ?? 0).toInt(),
    centerId: centerId,
    chargeId: 0,
    childId: (p['studentId'] as num? ?? 0).toInt(),
    childName: '',
    groupName: '',
    period: '',
    method: PayMethod.fromApi((p['method'] ?? '').toString()) ?? PayMethod.cash,
    status: refunded
        ? PaymentStatus.reversed
        : (reconciled ? PaymentStatus.reconciled : PaymentStatus.accepted),
    moneyDirams: somoniToDirams(p['final']),
    pointsUsed: (p['discountCoin'] as num? ?? 0).toInt(),
    pointsDirams: somoniToDirams(p['discount']),
    createdAt: dt(p['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    txNo: (p['txNo'] ?? '').toString(),
    cardLast4: (p['cardLast4'] ?? '').toString(),
    transferDate: dt(p['paidAt']),
    cashierName: (p['cashierName'] ?? '').toString(),
    receiptNumber: (p['receiptNo'] ?? '').toString(),
    reconciledAt: dt(p['reconciledAt']),
    selfReconciled: p['selfReconciled'] == true,
    reverseReason: (p['refundReason'] ?? '').toString(),
    overpaymentDirams: somoniToDirams(p['overpay']),
  );
}

/// Чек: GET /me/children/:sid/finance → receipts[].
PaymentReceipt mapReceipt(
  Map<String, dynamic> r, {
  required String centerName,
  required String childName,
}) {
  return PaymentReceipt(
    id: (r['id'] as num? ?? 0).toInt(),
    receiptNumber: (r['receiptNo'] ?? '').toString(),
    centerName: centerName,
    childName: childName,
    title: (r['purpose'] ?? '').toString(),
    originalAmountDirams: somoniToDirams(r['amount']),
    pointsDiscountDirams: somoniToDirams(r['discount']),
    paidAmountDirams: somoniToDirams(r['final']),
    methodLabel: (r['method'] ?? '').toString(),
    paidAt: DateTime.tryParse((r['createdAt'] ?? '').toString())?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
    status: r['status'] == 'refunded'
        ? PaymentStatus.reversed
        : (r['reconciledAt'] != null
            ? PaymentStatus.reconciled
            : PaymentStatus.accepted),
    method: PayMethod.fromApi((r['method'] ?? '').toString()),
    cashierName: (r['cashierName'] ?? '').toString(),
    paymentId: (r['id'] as num?)?.toInt(),
  );
}

const _notificationTitles = {
  'payment.accepted': ('Платёж принят', 'Пардохт қабул шуд', 'payment'),
  'charge.overdue': ('Просрочен платёж', 'Пардохт гузашт', 'payment'),
  'security.alert': ('Сигнал безопасности', 'Огоҳии амният', 'lead'),
};

/// Уведомление: GET /me/notifications. Заголовок и тип выводятся из ключа шаблона;
/// признака «прочитано» на сервере нет.
AppNotification mapNotification(Map<String, dynamic> n) {
  final template = (n['template'] ?? '').toString();
  final known = _notificationTitles[template];
  final lang = (n['lang'] ?? 'ru').toString();
  return AppNotification(
    id: (n['id'] as num? ?? 0).toInt(),
    title: known == null ? template : (lang == 'tg' ? known.$2 : known.$1),
    body: (n['body'] ?? '').toString(),
    kind: known?.$3 ?? 'lead',
    createdAt: DateTime.tryParse((n['createdAt'] ?? '').toString())?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}
