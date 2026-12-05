import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/finance/charge_logic.dart';
import 'package:liniya_mobile/core/finance/luhn.dart';
import 'package:liniya_mobile/data/models/billing_models.dart';

MonthlyCharge charge({
  int base = 30000,
  int discount = 0,
  int money = 0,
  int points = 0,
  bool overdue = false,
}) =>
    MonthlyCharge(
      id: 1,
      childId: 1,
      childName: 'Алишер',
      groupId: 1,
      groupName: 'Python',
      period: '2026-12',
      baseDirams: base,
      discountDirams: discount,
      paidMoneyDirams: money,
      paidPointsDirams: points,
      overdue: overdue,
    );

void main() {
  group('CTR-FIN-020 / BR-029: статус и остаток помесячного начисления', () {
    test('не оплачен, частично, оплачен', () {
      expect(charge().status, ChargeStatus.unpaid);
      final partial = charge(money: 10000);
      expect(partial.status, ChargeStatus.partial);
      expect(partial.remainingDirams, 20000, reason: '300 − 100 = 200 сомони');
      expect(charge(money: 30000).status, ChargeStatus.paid);
    });

    test('баллы закрывают долг отдельной строкой, деньги не смешиваются', () {
      final c = charge(money: 20000, points: 10000);
      expect(c.status, ChargeStatus.paid);
      expect(c.paidMoneyDirams, 20000);
      expect(c.paidPointsDirams, 10000);
    });

    test('скидка уменьшает сумму к оплате, база сохраняется (CTR-FIN-100)', () {
      final c = charge(base: 30000, discount: 3000);
      expect(c.baseDirams, 30000);
      expect(c.dueDirams, 27000);
      expect(charge(base: 30000, discount: 3000, money: 27000).status,
          ChargeStatus.paid);
    });

    test('просрочка с 1-го числа следующего месяца 00:00', () {
      expect(isPeriodOverdue('2026-03', 20000, DateTime(2026, 3, 31, 23, 59)), isFalse);
      expect(isPeriodOverdue('2026-03', 20000, DateTime(2026, 4, 1)), isTrue);
      expect(isPeriodOverdue('2026-03', 0, DateTime(2026, 4, 1)), isFalse,
          reason: 'нет остатка — нет просрочки');
      expect(isPeriodOverdue('2026-12', 100, DateTime(2027, 1, 1)), isTrue,
          reason: 'переход через год');
      expect(isPeriodOverdue('мусор', 100, DateTime(2027, 1, 1)), isFalse);
    });

    test('просрочка важнее «частично»', () {
      expect(charge(money: 10000, overdue: true).status, ChargeStatus.overdue);
      expect(charge(money: 30000, overdue: true).status, ChargeStatus.paid);
    });

    test('переплата — отдельный остаток, остаток долга не уходит ниже нуля', () {
      final c = charge(money: 35000);
      expect(c.remainingDirams, 0);
      expect(overpaymentOf(dueDirams: 30000, settledDirams: 35000), 5000,
          reason: 'критерий 2: 350 при начислении 300 → 50 лишних');
      expect(overpaymentOf(dueDirams: 30000, settledDirams: 30000), 0);
    });

    test('две группы одного ученика — отдельные начисления с отдельными долгами', () {
      final a = charge(money: 30000);
      final b = MonthlyCharge(
        id: 2,
        childId: 1,
        childName: 'Алишер',
        groupId: 2,
        groupName: 'Английский',
        period: '2026-12',
        baseDirams: 20000,
      );
      expect(a.status, ChargeStatus.paid);
      expect(b.status, ChargeStatus.unpaid);
      expect(a.groupId == b.groupId, isFalse);
    });
  });

  group('сумма и баллы', () {
    test('минимум 1 сомони и верхний предел', () {
      expect(validateMoneyAmount(99), AmountProblem.tooSmall);
      expect(validateMoneyAmount(100), isNull);
      expect(validateMoneyAmount(kMaxPaymentDirams), isNull);
      expect(validateMoneyAmount(kMaxPaymentDirams + 1), AmountProblem.tooLarge);
    });

    test('разбор ввода суммы без float', () {
      expect(parseMoneyInput('120'), 12000);
      expect(parseMoneyInput('120,5'), 12050);
      expect(parseMoneyInput('120.50'), 12050);
      expect(parseMoneyInput(' 1 200 '), 120000);
      expect(parseMoneyInput('12,345'), isNull);
      expect(parseMoneyInput('abc'), isNull);
      expect(parseMoneyInput(''), isNull);
    });

    test('баллы не больше остатка баланса и долга (CTR-FIN-030)', () {
      expect(maxPointsFor(remainingDirams: 30000, coins: 1000, diramsPerPoint: 50), 600);
      expect(maxPointsFor(remainingDirams: 30000, coins: 100, diramsPerPoint: 50), 100);
      expect(maxPointsFor(remainingDirams: 0, coins: 100, diramsPerPoint: 50), 0);
    });

    test('переплата платежа считается от остатка', () {
      expect(
          overpaymentForPayment(
              remainingDirams: 20000, pointsDirams: 0, moneyDirams: 25000),
          5000);
      expect(
          overpaymentForPayment(
              remainingDirams: 20000, pointsDirams: 5000, moneyDirams: 15000),
          0);
    });

    test('подпись месяца на трёх языках', () {
      expect(monthLabel('2026-12', 'ru'), 'Декабрь 2026');
      expect(monthLabel('2026-03', 'en'), 'March 2026');
      expect(monthLabel('2026-05', 'tg'), 'Май 2026');
      expect(shiftPeriod('2026-01', -1), '2025-12');
    });
  });

  group('алгоритм Луна и данные карты', () {
    test('тестовые карты проходят проверку', () {
      expect(luhnValid(kTestCardSuccess), isTrue);
      expect(luhnValid(kTestCardDeclined), isTrue);
      expect(luhnValid(kTestCard3ds), isTrue);
    });

    test('ошибка в одной цифре и неверная длина отклоняются', () {
      expect(luhnValid('4242 4242 4242 4243'), isFalse);
      expect(luhnValid('4242'), isFalse);
      expect(luhnValid(''), isFalse);
      expect(luhnValid('4242 4242 4242 42ab'), isFalse);
    });

    test('срок действия до конца указанного месяца', () {
      final now = DateTime(2026, 12, 15);
      expect(expiryValid('12/26', now), isTrue);
      expect(expiryValid('11/26', now), isFalse);
      expect(expiryValid('13/30', now), isFalse);
      expect(expiryValid('1226', now), isFalse);
    });

    test('CVC и форматирование номера', () {
      expect(cvcValid('123'), isTrue);
      expect(cvcValid('12'), isFalse);
      expect(formatCardNumber('4242424242424242'), '4242 4242 4242 4242');
    });

    test('CardCheckout не раскрывает номер в toString', () {
      const c = CardCheckout(
          number: '4242 4242 4242 4242', expiry: '12/30', cvc: '123', holder: 'A');
      expect(c.toString().contains('4242 4242'), isFalse);
      expect(c.toString(), contains('4242'));
      expect(c.toString().contains('123'), isFalse);
    });
  });
}
