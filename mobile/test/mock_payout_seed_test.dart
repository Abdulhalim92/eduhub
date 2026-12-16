import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/payout_mask.dart';
import 'package:liniya_mobile/core/salary/payout_status.dart';
import 'package:liniya_mobile/core/salary/salary_statement.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

/// Ведомость месяца по данным mock-репозитория (начисления, записи, выплаты).
Future<SalaryStatement> statementOf(
    MockEduRepository repo, int centerId, int year, int month) async {
  final accruals = await repo.listSalaryAccruals(
      centerId: centerId, teacherId: 1, token: 't');
  final adjustments = await repo.listSalaryAdjustments(
      centerId: centerId, teacherId: 1, year: year, month: month, token: 't');
  final payouts = await repo.listTeacherPayouts(
      centerId: centerId, teacherId: 1, token: 't');
  return buildSalaryStatement(
    year: year,
    month: month,
    accruals: accruals,
    adjustments: adjustments,
    payouts: payouts,
  );
}

void main() {
  final now = DateTime.now();
  final centers = [1, 2, 3];

  /// Прошлые месяцы окна демо-данных (начисления засеяны на 6 месяцев).
  List<DateTime> pastMonths() => [
        for (var back = 1; back <= 5; back++)
          DateTime(now.year, now.month - back, 1)
      ];

  group('демо-выплаты согласованы с ведомостями', () {
    test(
        'прошлые месяцы: выплата равна «к выплате», статус «Выплачено» (кроме одного)',
        () async {
      final repo = MockEduRepository();
      var partial = 0;
      var paid = 0;
      for (final c in centers) {
        for (final m in pastMonths()) {
          final st = await statementOf(repo, c, m.year, m.month);
          if (st.payableDirams == 0) continue;
          final p = st.payout;
          if (p.state == PayoutState.partial) {
            partial++;
            expect(c, 1, reason: 'частично — только центр 1');
            expect(m, DateTime(now.year, now.month - 1, 1),
                reason: 'частично — только прошлый месяц');
            expect(p.paid, lessThan(st.payableDirams));
            expect(p.paid, greaterThan(0));
            expect(p.paid % 100, 0, reason: 'целые сомони');
            expect(st.state, StatementState.partial);
          } else {
            paid++;
            expect(p.state, PayoutState.paid, reason: 'центр $c, $m');
            expect(p.paid, st.payableDirams,
                reason: 'выплата = к выплате, центр $c, $m');
            expect(st.state, StatementState.paid);
          }
        }
      }
      expect(partial, 1, reason: '«Частично» ровно в одном месяце');
      expect(paid, greaterThan(10));
    });

    test('текущий месяц: выплат нет, статус «Ожидает выплаты»', () async {
      final repo = MockEduRepository();
      for (final c in centers) {
        final st = await statementOf(repo, c, now.year, now.month);
        expect(st.payout.payouts, isEmpty, reason: 'центр $c');
        if (st.payableDirams > 0) {
          expect(st.state, StatementState.awaiting, reason: 'центр $c');
        }
      }
      final c1 = await statementOf(repo, 1, now.year, now.month);
      expect(c1.state, StatementState.awaiting);
    });

    test('у каждой выплаты дата не в будущем и способ с реквизитами по правилу',
        () async {
      final repo = MockEduRepository();
      final today = DateTime(now.year, now.month, now.day);
      for (final c in centers) {
        final list = await repo.listTeacherPayouts(
            centerId: c, teacherId: 1, token: 't');
        expect(list, isNotEmpty);
        for (final p in list) {
          expect(p.centerId, c);
          expect(p.paidAt.isAfter(today), isFalse);
          expect(p.amountDirams, greaterThan(0));
          if (p.channel == PayoutChannel.card) {
            expect(maskRequisites(p.requisites), isNotEmpty);
            expect(p.requisites.replaceAll(RegExp(r'\d{5,}'), ''), p.requisites,
                reason: 'полный номер не хранится');
          } else {
            expect(p.requisites, isEmpty);
          }
        }
      }
    });

    test('способ чередуется: карта «•• 4417» и наличными в центре', () async {
      final repo = MockEduRepository();
      final list =
          await repo.listTeacherPayouts(centerId: 1, teacherId: 1, token: 't');
      final byMonth = {
        for (final p in list) parsePayoutPeriod(p.periodLabel)!.month: p
      };
      final channels = [
        for (var back = 5; back >= 1; back--)
          byMonth[DateTime(now.year, now.month - back, 1).month]!.channel
      ];
      for (var i = 1; i < channels.length; i++) {
        expect(channels[i], isNot(channels[i - 1]),
            reason: 'соседние месяцы чередуются');
      }
      expect(channels.toSet(), {PayoutChannel.card, PayoutChannel.cashCenter});
      expect(
          list
              .where((p) => p.channel == PayoutChannel.card)
              .every((p) => maskRequisites(p.requisites) == '•• 4417'),
          isTrue);
    });

    test('сентябрь, август и более ранние — «Выплачено» с датой и способом',
        () async {
      final repo = MockEduRepository();
      for (final c in centers) {
        final list = await repo.listTeacherPayouts(
            centerId: c, teacherId: 1, token: 't');
        for (var back = 2; back <= 5; back++) {
          final m = DateTime(now.year, now.month - back, 1);
          final st = await statementOf(repo, c, m.year, m.month);
          if (st.payableDirams == 0) continue;
          expect(st.state, StatementState.paid, reason: 'центр $c, $m');
          final p = list.firstWhere(
              (p) => p.periodLabel == payoutPeriodLabel(m.year, m.month));
          expect(p.paidAt.year, m.month == 12 ? m.year + 1 : m.year);
          expect(p.paidAt.month, m.month == 12 ? 1 : m.month + 1);
        }
      }
    });

    test('детерминировано: два репозитория дают одинаковые выплаты', () async {
      final a = MockEduRepository();
      final b = MockEduRepository();
      for (final c in centers) {
        final la =
            await a.listTeacherPayouts(centerId: c, teacherId: 1, token: 't');
        final lb =
            await b.listTeacherPayouts(centerId: c, teacherId: 1, token: 't');
        expect([
          for (final p in la)
            '${p.periodLabel}|${p.amountDirams}|${p.channel}|${p.requisites}|${p.paidAt}'
        ], [
          for (final p in lb)
            '${p.periodLabel}|${p.amountDirams}|${p.channel}|${p.requisites}|${p.paidAt}'
        ]);
      }
    });
  });
}
