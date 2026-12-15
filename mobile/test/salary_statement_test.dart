import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/notifications/teacher_notification_prefs.dart';
import 'package:liniya_mobile/core/salary/payout_mask.dart';
import 'package:liniya_mobile/core/salary/payout_status.dart';
import 'package:liniya_mobile/core/salary/salary_calc.dart';
import 'package:liniya_mobile/core/salary/salary_statement.dart';
import 'package:liniya_mobile/core/salary/scheme_entries.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

SalaryAccrual acc(
  int id,
  int amount,
  String type,
  String group, {
  int day = 10,
  int month = 12,
  bool substitution = false,
  String course = 'Курс',
}) =>
    SalaryAccrual(
      id: id,
      teacherId: 1,
      lessonId: id,
      amountDirams: amount,
      schemeType: type,
      detail: '$group · $course',
      at: DateTime(2026, month, day, 18),
      course: course,
      substitution: substitution,
    );

SalaryAdjustment adj(int id, AdjustmentKind k, int amount, {int month = 12}) =>
    SalaryAdjustment(
      id: id,
      kind: k,
      amountDirams: amount,
      reason: 'причина',
      date: DateTime(2026, month, 12),
    );

SalaryPayout payout(int amount, {String period = 'Декабрь 2026'}) =>
    SalaryPayout(
      id: amount,
      periodLabel: period,
      amountDirams: amount,
      channel: PayoutChannel.card,
      requisites: '•• 4417',
      paidAt: DateTime(2027, 1, 5),
    );

void main() {
  group('statementNet', () {
    test('начислено + премии − аванс − штрафы', () {
      expect(
          statementNet(
              accrued: 133600, bonuses: 10000, advances: 30000, penalties: 0),
          113600);
      expect(
          statementNet(accrued: 100, bonuses: 0, advances: 40, penalties: 70),
          -10);
    });
  });

  group('buildSalaryStatement', () {
    final accruals = [
      acc(1, 9600, 'fixed', 'Алгебра'),
      acc(2, 9600, 'fixed', 'Алгебра', day: 11),
      acc(3, 1500, 'perhead', 'Python', day: 12),
      acc(4, 4500, 'perhead', 'Python', day: 13),
      acc(5, 1900, 'revshare', 'Web', substitution: true),
      acc(6, 9999, 'fixed', 'Алгебра', month: 11), // другой месяц
    ];
    final terms = <String, RateTerms>{
      'perhead': const RateTerms(type: 'perhead', rateDirams: 1500),
      'revshare': const RateTerms(
          type: 'revshare', percent: 35, lessonPriceDirams: 5000),
    };

    test('итог, блоки и целые дирамы', () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: accruals,
        adjustments: [
          adj(1, AdjustmentKind.bonus, 10000),
          adj(2, AdjustmentKind.advance, 30000),
          adj(3, AdjustmentKind.penalty, 2000),
          adj(4, AdjustmentKind.bonus, 99999, month: 11), // другой месяц
        ],
        payouts: const [],
        termsOf: (a) => terms[a.schemeType],
      );
      expect(st.accruedDirams, 9600 + 9600 + 1500 + 4500 + 1900);
      expect(st.bonusDirams, 10000);
      expect(st.advanceDirams, 30000);
      expect(st.penaltyDirams, 2000);
      expect(st.netDirams, 27100 + 10000 - 30000 - 2000);
      expect(st.payableDirams, st.netDirams);
      expect(st.lessons, 5);
      expect(st.adjustments.map((a) => a.id), [1, 2, 3]);
      // Все значения — int.
      expect(st.netDirams, isA<int>());
    });

    test('строки по схемам: порядок, расчёт и замена', () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: accruals,
        adjustments: const [],
        payouts: const [],
        termsOf: (a) => terms[a.schemeType],
      );
      expect(
          st.lines.map((l) => l.schemeType), ['fixed', 'perhead', 'revshare']);
      final fixed = st.lines[0];
      expect(fixed.groupName, 'Алгебра');
      expect(fixed.lessons, 2);
      expect(fixed.unitDirams, 9600);
      final perhead = st.lines[1];
      expect(perhead.visits, 4); // (1500 + 4500) / 1500
      expect(perhead.unitDirams, 1500);
      final rev = st.lines[2];
      expect(rev.percent, 35);
      expect(rev.substitutions, 1);
    });

    test('ставка другого типа игнорируется, неравные суммы — без единой ставки',
        () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: [
          acc(1, 9600, 'fixed', 'A'),
          acc(2, 7000, 'fixed', 'A', day: 11),
          acc(3, 3000, 'perhead', 'B'),
        ],
        adjustments: const [],
        payouts: const [],
        termsOf: (_) => const RateTerms(type: 'revshare', percent: 10),
      );
      expect(st.lines[0].unitDirams, isNull);
      expect(st.lines[1].visits, isNull);
      expect(st.lines[1].percent, isNull);
    });

    test('статус по выплатам: ожидает / частично / выплачено', () {
      SalaryStatement build(List<SalaryPayout> p) => buildSalaryStatement(
            year: 2026,
            month: 12,
            accruals: [acc(1, 100000, 'fixed', 'A')],
            adjustments: [adj(1, AdjustmentKind.advance, 30000)],
            payouts: p,
          );
      expect(build(const []).payout.state, PayoutState.awaiting);
      expect(build([payout(20000)]).payout.state, PayoutState.partial);
      expect(build([payout(20000)]).payout.remaining, 50000);
      expect(build([payout(70000)]).payout.state, PayoutState.paid);
      // Выплата за другой месяц статус не меняет.
      expect(build([payout(70000, period: 'Ноябрь 2026')]).payout.state,
          PayoutState.awaiting);
    });

    test('пустой месяц: нет начислений и записей', () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: const [],
        adjustments: const [],
        payouts: const [],
      );
      expect(st.isEmpty, isTrue);
      expect(st.netDirams, 0);
      expect(st.payout.state, PayoutState.none);
    });

    test('аванс больше начисленного: итог отрицателен, к выплате 0', () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: [acc(1, 10000, 'fixed', 'A')],
        adjustments: [adj(1, AdjustmentKind.advance, 25000)],
        payouts: const [],
      );
      expect(st.netDirams, -15000);
      expect(st.payableDirams, 0);
      expect(st.overdrawnDirams, 15000);
      expect(st.payout.state, PayoutState.none);
      // Статус осмысленный: удержано больше начисленного, а не «Начислений нет».
      expect(st.state, StatementState.overdrawn);
    });

    test('состояние месяца: «пусто» только без начислений и без записей', () {
      SalaryStatement build(
              List<SalaryAccrual> a, List<SalaryAdjustment> adjs) =>
          buildSalaryStatement(
              year: 2026,
              month: 12,
              accruals: a,
              adjustments: adjs,
              payouts: const []);
      expect(build(const [], const []).state, StatementState.empty);
      // Только премия: записи есть, начислений нет — не «пусто».
      expect(build(const [], [adj(1, AdjustmentKind.bonus, 5000)]).state,
          StatementState.awaiting);
      // Только начисления.
      expect(build([acc(1, 100, 'fixed', 'A')], const []).state,
          StatementState.awaiting);
      // Итог ровно ноль при наличии записей.
      expect(
          build([acc(1, 100, 'fixed', 'A')],
              [adj(1, AdjustmentKind.advance, 100)]).state,
          StatementState.settled);
      // Аванс больше начисленного.
      expect(
          build([
            acc(1, 14500, 'fixed', 'A')
          ], [
            adj(1, AdjustmentKind.bonus, 10000),
            adj(2, AdjustmentKind.advance, 30000),
          ]).state,
          StatementState.overdrawn);
    });

    test('факт выплаты важнее расчёта: выплачено / частично', () {
      final st = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: [acc(1, 100000, 'fixed', 'A')],
        adjustments: const [],
        payouts: [payout(100000)],
      );
      expect(st.state, StatementState.paid);
      final part = buildSalaryStatement(
        year: 2026,
        month: 12,
        accruals: [acc(1, 100000, 'fixed', 'A')],
        adjustments: const [],
        payouts: [payout(40000)],
      );
      expect(part.state, StatementState.partial);
    });
  });

  group('маска реквизитов', () {
    test('остаются только последние четыре цифры', () {
      expect(maskRequisites('4400 1234 5678 4417'), '•• 4417');
      expect(maskRequisites('•••• 4821'), '•• 4821');
      expect(maskRequisites('12'), '');
      expect(maskedCardField('4400123456784417'), '•••• •••• •••• 4417');
      expect(maskedCardField('4400123456784417').contains('4400'), isFalse);
    });
    test('валидация нового номера и признак «не менялось»', () {
      expect(isValidNewRequisites('4400 1234 5678 4417', card: true), isTrue);
      expect(isValidNewRequisites('4400 1234', card: true), isFalse);
      expect(isValidNewRequisites('123456', card: false), isTrue);
      expect(isUnchangedMask('•••• •••• •••• 4417', '•••• •••• •••• 4417'),
          isTrue);
      expect(isUnchangedMask('4400', '•••• •••• •••• 4417'), isFalse);
      expect(isUnchangedMask('', ''), isFalse);
    });
  });

  group('история выплат', () {
    test('разбор периода и группировка по месяцам', () {
      expect(parsePayoutPeriod('Ноябрь 2026'), (year: 2026, month: 11));
      expect(parsePayoutPeriod('что-то'), isNull);
      final list = groupPayoutsByMonth([
        payout(100, period: 'Октябрь 2026'),
        payout(200, period: 'Ноябрь 2026'),
        payout(50, period: 'Ноябрь 2026'),
      ]);
      expect(list.map((e) => e.month), [11, 10]);
      expect(list.first.amountDirams, 250);
      expect(list.first.count, 2);
    });
  });

  group('схемы выплат', () {
    test('группа важнее филиала, филиал важнее курса', () {
      const fixed = RateTerms(type: 'fixed', rateDirams: 9600);
      const per = RateTerms(type: 'perhead', rateDirams: 1500);
      final entries = buildSchemeEntries(
        [
          RateCard(
            id: 1,
            centerId: 1,
            course: 'Курс',
            terms: fixed,
            branchOverrides: const {'Филиал': per},
            groupOverrides: const {7: per},
          ),
        ],
        {7: 'Группа 7'},
      );
      expect(entries.map((e) => e.scope),
          [SchemeScope.group, SchemeScope.branch, SchemeScope.course]);
      expect(entries.first.name, 'Группа 7');
      expect(buildSchemeEntries(const [], const {}), isEmpty);
    });
  });

  group('настройки уведомлений', () {
    test('значения по умолчанию и JSON', () {
      const p = TeacherNotificationPrefs();
      expect(p.isOn(TeacherNotifTopic.lessonStart), isTrue);
      expect(p.isOn(TeacherNotifTopic.payroll), isFalse);
      final q = p.withTopic(TeacherNotifTopic.payroll, true);
      final back = TeacherNotificationPrefs.fromJson(q.toJson());
      expect(back.isOn(TeacherNotifTopic.payroll), isTrue);
      expect(back.isOn(TeacherNotifTopic.invitations), isTrue);
    });
  });

  group('репозиторий: ручные записи', () {
    test('mock детерминирован, целые дирамы, у каждой записи есть причина',
        () async {
      final repo = MockEduRepository();
      final now = DateTime.now();
      final prev = DateTime(now.year, now.month - 1, 1);
      Future<List<SalaryAdjustment>> load(int c, DateTime m) =>
          repo.listSalaryAdjustments(
              centerId: c,
              teacherId: 1,
              year: m.year,
              month: m.month,
              token: 't');
      final a = await load(1, prev);
      final b = await load(1, prev);
      expect(a.map((x) => x.id), b.map((x) => x.id));
      expect(a, isNotEmpty);
      expect(a.every((x) => x.reason.isNotEmpty && x.amountDirams > 0), isTrue);
      expect(await load(2, prev), isEmpty);
    });

    test(
        'демо-данные: итог каждого месяца положителен, аванс не больше начисленного',
        () async {
      final repo = MockEduRepository();
      final now = DateTime.now();
      for (var back = 0; back <= 2; back++) {
        final m = DateTime(now.year, now.month - back, 1);
        final accruals = await repo.listSalaryAccruals(
            centerId: 1,
            teacherId: 1,
            fromDate: '${m.year}-${m.month.toString().padLeft(2, '0')}-01',
            toDate:
                '${m.year}-${m.month.toString().padLeft(2, '0')}-${DateTime(m.year, m.month + 1, 0).day}',
            token: 't');
        final adjs = await repo.listSalaryAdjustments(
            centerId: 1,
            teacherId: 1,
            year: m.year,
            month: m.month,
            token: 't');
        final st = buildSalaryStatement(
            year: m.year,
            month: m.month,
            accruals: accruals,
            adjustments: adjs,
            payouts: const []);
        expect(st.advanceDirams, lessThanOrEqualTo(st.accruedDirams),
            reason: 'месяц -$back: аванс не больше начисленного');
        expect(st.netDirams, greaterThanOrEqualTo(0),
            reason: 'месяц -$back: итог не отрицателен');
        // Целые сомони: суммы записей кратны 100 дирамам.
        expect(adjs.every((x) => x.amountDirams % 100 == 0), isTrue);
        // Не больше одной записи каждого вида в месяц.
        for (final k in AdjustmentKind.values) {
          expect(adjs.where((x) => x.kind == k).length, lessThanOrEqualTo(1));
        }
      }
    });

    test('HTTP: notAvailable', () async {
      final repo = HttpEduRepository(baseUrl: 'http://api.test/');
      await expectLater(
        repo.listSalaryAdjustments(
            centerId: 1, teacherId: 1, year: 2026, month: 12, token: 't'),
        throwsA(isA<ApiException>()
            .having((e) => e.isNotAvailable, 'isNotAvailable', isTrue)),
      );
      repo.close();
    });
  });
}
