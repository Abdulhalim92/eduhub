import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/finance/luhn.dart';
import 'package:liniya_mobile/data/models/billing_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/data/repositories/mock_payment_store.dart';

class _Host implements MockPaymentHost {
  final Map<int, int> coins = {101: 180, 106: 100, 1001: 0, 1002: 0};
  final List<String> notes = [];

  @override
  int coinsOf(int childId) => coins[childId] ?? 0;

  @override
  void spendCoins(int childId, int points) =>
      coins[childId] = (coins[childId] ?? 0) - points;

  @override
  void notifyRole(String role, {required String title, required String body}) =>
      notes.add('$role|$title');
}

ParentChildSummary child(int id, String name, String group) => ParentChildSummary(
      id: id,
      name: name,
      groupName: group,
      branchName: '',
      coins: 0,
      attendancePct: 90,
      lessonsLeft: 0,
      lastStatus: '',
      recentGrades: const [],
    );

final _now = DateTime(2026, 12, 15, 12);
const _card = CardCheckout(
    number: kTestCardSuccess, expiry: '12/30', cvc: '123', holder: 'TEST');

MockPaymentStore seeded({_Host? host}) {
  final store = MockPaymentStore(host: host ?? _Host(), clock: () => _now);
  store.ensureSeeded([
    child(101, 'Алишер Рахимов', 'Python Junior A2'),
    child(106, 'Мадина Рахимова', 'Алгебра'),
    child(1001, 'Дилшод', 'English Kids A1'),
    child(1002, 'Зарина', 'Шахматы'),
  ], centerOf: (c) => c.id >= 1000 ? 2 : 1);
  return store;
}

MonthlyCharge current(MockPaymentStore s, int childId, {String? group}) =>
    s.listCharges(childId: childId).firstWhere(
        (c) => c.period == '2026-12' && (group == null || c.groupName == group));

void main() {
  group('начисления в mock: несколько месяцев, статусы, две группы', () {
    test('у ребёнка есть оплаченные, частичные, просроченные и текущие месяцы', () {
      final s = seeded();
      final list = s.listCharges(childId: 101);
      final statuses = list.map((c) => c.status).toSet();
      expect(statuses, containsAll([ChargeStatus.paid, ChargeStatus.overdue, ChargeStatus.unpaid]));
      // Ноябрь: внесено 200 из 480 → остаток просрочен с 1 декабря, но видна и оплаченная часть.
      final nov = list.firstWhere((c) => c.period == '2026-11');
      expect(nov.paidMoneyDirams, 20000);
      expect(nov.remainingDirams, 28000);
      expect(nov.status, ChargeStatus.overdue);
    });

    test('ученик в двух группах получает отдельные начисления за месяц (BR-028)', () {
      final s = seeded();
      final dec = s.listCharges(childId: 106).where((c) => c.period == '2026-12').toList();
      expect(dec.length, 2);
      expect(dec.map((c) => c.groupName).toSet().length, 2);
      expect(dec.map((c) => c.id).toSet().length, 2);
      final algebra = current(s, 106, group: 'Алгебра');
      final english = current(s, 106, group: 'Английский A2');
      expect(algebra.status, ChargeStatus.partial,
          reason: 'деньги и баллы покрыли часть');
      expect(algebra.paidPointsDirams, 2000);
      expect(english.status, ChargeStatus.unpaid, reason: 'долг по группам раздельный');
    });

    test('скидка видна отдельной строкой', () {
      final s = seeded();
      final withDiscount =
          s.listCharges(childId: 106).firstWhere((c) => c.discountDirams > 0);
      expect(withDiscount.baseDirams - withDiscount.discountDirams,
          withDiscount.dueDirams);
      expect(withDiscount.discountNote, isNotEmpty);
    });

    test('есть лишний остаток по месяцу и он не уменьшает другие месяцы', () {
      final s = seeded();
      final over = s.listCharges().where((c) => c.overpaymentDirams > 0).toList();
      expect(over, isNotEmpty);
      for (final c in over) {
        expect(c.remainingDirams, 0);
      }
    });
  });

  group('CTR-FIN-020: платёж картой, идемпотентность', () {
    test('успех создаёт платёж «Принят» и сразу уменьшает долг', () {
      final host = _Host();
      final s = seeded(host: host);
      final c = current(s, 101);
      final r = s.payByCard(
          chargeId: c.id,
          amountDirams: 10000,
          pointsToUse: 0,
          idempotencyKey: 'k1',
          card: _card);
      expect(r.outcome, CardOutcome.success);
      expect(r.payment!.status, PaymentStatus.accepted);
      expect(r.payment!.cardLast4, '4242');
      expect(r.payment!.receiptNumber, isNotEmpty);
      final after = current(s, 101);
      expect(after.remainingDirams, c.remainingDirams - 10000);
      expect(after.status, ChargeStatus.partial);
      expect(host.notes.any((n) => n.contains('Платёж принят')), isTrue,
          reason: 'родитель получает уведомление');
    });

    test('тот же ключ идемпотентности не создаёт второй платёж', () {
      final s = seeded();
      final c = current(s, 101);
      final a = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'same', card: _card);
      final b = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'same', card: _card);
      expect(b.payment!.id, a.payment!.id);
      expect(s.listPayments(chargeId: c.id).where((p) => p.idempotencyKey == 'same').length, 1);
      expect(current(s, 101).paidMoneyDirams, c.paidMoneyDirams + 5000,
          reason: 'деньги засчитаны один раз');
    });

    test('идемпотентность действует для p2p, наличных и баллов', () {
      final s = seeded();
      final c = current(s, 106, group: 'Английский A2');
      final p1 = s.submitTransfer(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'a',
          txNo: 'TX1234', cardLast4: '1111', transferDate: DateTime(2026, 12, 10));
      final p2 = s.submitTransfer(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'a',
          txNo: 'TX1234', cardLast4: '1111', transferDate: DateTime(2026, 12, 10));
      expect(p2.id, p1.id, reason: 'повтор с тем же ключом возвращает тот же платёж, не DUPLICATE_TX');
      final c1 = s.requestCash(chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'b');
      final c2 = s.requestCash(chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'b');
      expect(c2.id, c1.id);
    });

    test('отказ банка не создаёт платёж, 3-D Secure требует код', () {
      final s = seeded();
      final c = current(s, 101);
      CardCheckout card(String n) =>
          CardCheckout(number: n, expiry: '12/30', cvc: '123', holder: 'T');
      final declined = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'd', card: card(kTestCardDeclined));
      expect(declined.outcome, CardOutcome.declined);
      expect(declined.payment, isNull);
      expect(s.listPayments(chargeId: c.id).where((p) => p.idempotencyKey == 'd'), isEmpty);

      final need = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'e', card: card(kTestCard3ds));
      expect(need.outcome, CardOutcome.threeDsRequired);
      final wrong = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'e', card: card(kTestCard3ds), threeDsCode: '000000');
      expect(wrong.outcome, CardOutcome.declined);
      final ok = s.payByCard(
          chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'e', card: card(kTestCard3ds), threeDsCode: kTestThreeDsCode);
      expect(ok.outcome, CardOutcome.success);
    });

    test('карта с ошибкой Луна и недопустимая сумма отклоняются', () {
      final s = seeded();
      final c = current(s, 101);
      expect(
          () => s.payByCard(chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'x',
              card: const CardCheckout(number: '4242 4242 4242 4243', expiry: '12/30', cvc: '123', holder: 'T')),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')));
      expect(
          () => s.payByCard(chargeId: c.id, amountDirams: 50, pointsToUse: 0, idempotencyKey: 'y', card: _card),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'AMOUNT_RANGE')));
    });

    test('переплата сохраняется отдельным остатком и не гасит другие месяцы (BR-029)', () {
      final s = seeded();
      final dec = current(s, 101);
      final nov = s.listCharges(childId: 101).firstWhere((c) => c.period == '2026-11');
      final r = s.payByCard(
          chargeId: dec.id, amountDirams: dec.remainingDirams + 7000, pointsToUse: 0, idempotencyKey: 'o', card: _card);
      expect(r.payment!.overpaymentDirams, 7000);
      final after = current(s, 101);
      expect(after.remainingDirams, 0);
      expect(after.overpaymentDirams, 7000);
      final novAfter = s.listCharges(childId: 101).firstWhere((c) => c.period == '2026-11');
      expect(novAfter.remainingDirams, nov.remainingDirams,
          reason: 'ноябрь не изменился: излишек сам не распределяется');
    });

    test('способ, отключённый центром, недоступен (CTR-FIN-060)', () {
      final s = seeded();
      final c = current(s, 101);
      s.updateSettings(
          c.centerId,
          const CenterPaymentSettings(centerName: 'Центр', enabledMethods: {PayMethod.cash}));
      expect(
          () => s.payByCard(chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'z', card: _card),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'METHOD_DISABLED')));
      expect(s.requestCash(chargeId: c.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'c').status,
          PaymentStatus.awaitingCash);
    });
  });

  group('BR-033: p2p, номер транзакции уникален в центре', () {
    test('дубль отклоняется, в другом центре тот же номер допустим', () {
      final s = seeded();
      final a = current(s, 101); // центр 1
      final b = current(s, 1001); // центр 2
      s.submitTransfer(
          chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: '1',
          txNo: 'AB 12 34', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      expect(
          () => s.submitTransfer(
              chargeId: current(s, 106, group: 'Алгебра').id, amountDirams: 5000, pointsToUse: 0,
              idempotencyKey: '2', txNo: 'ab1234', cardLast4: '4417', transferDate: DateTime(2026, 12, 14)),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'DUPLICATE_TX')),
          reason: 'регистр и пробелы не различают номер');
      final other = s.submitTransfer(
          chargeId: b.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: '3',
          txNo: 'AB1234', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      expect(other.status, PaymentStatus.awaitingCenter);
    });

    test('отклонённый платёж освобождает номер', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.submitTransfer(
          chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: '1',
          txNo: 'REUSE1', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      s.reject(p.id, reason: 'Перевод не найден');
      final again = s.submitTransfer(
          chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: '2',
          txNo: 'REUSE1', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      expect(again.status, PaymentStatus.awaitingCenter);
    });

    test('проверка реквизитов: 4 цифры, будущая дата, короткий номер', () {
      final s = seeded();
      final a = current(s, 101);
      ApiException? err;
      try {
        s.submitTransfer(
            chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'v',
            txNo: 'A', cardLast4: '12', transferDate: DateTime(2027, 1, 20));
      } on ApiException catch (e) {
        err = e;
      }
      expect(err?.fields.keys, containsAll(['txNo', 'cardLast4', 'date']));
    });

    test('платёж p2p не меняет долг до подтверждения центром', () {
      final s = seeded();
      final a = current(s, 101);
      s.submitTransfer(
          chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: '1',
          txNo: 'WAIT1', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      final after = current(s, 101);
      expect(after.remainingDirams, a.remainingDirams);
      expect(after.pendingDirams, 5000);
    });
  });

  group('CTR-FIN-070: переходы статусов, сверка, отказ, сторно', () {
    test('p2p: «Ожидает» → «Сверен» создаёт квитанцию и обновляет начисление', () {
      final host = _Host();
      final s = seeded(host: host);
      final a = current(s, 101);
      final p = s.submitTransfer(
          chargeId: a.id, amountDirams: 8000, pointsToUse: 0, idempotencyKey: '1',
          txNo: 'CONF01', cardLast4: '4417', transferDate: DateTime(2026, 12, 14));
      expect(p.receiptNumber, isEmpty, reason: 'квитанции нет до подтверждения');
      final done = s.reconcile(p.id, actor: 'admin_other');
      expect(done.status, PaymentStatus.reconciled);
      expect(done.receiptNumber, isNotEmpty);
      expect(done.selfReconciled, isFalse);
      expect(current(s, 101).remainingDirams, a.remainingDirams - 8000);
      expect(s.listReceipts().first.status, PaymentStatus.reconciled);
      expect(host.notes.any((n) => n.contains('Платёж сверен')), isTrue);
    });

    test('карта: «Принят» → «Сверен» меняет статус квитанции', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.payByCard(
              chargeId: a.id, amountDirams: 5000, pointsToUse: 0, idempotencyKey: 'c', card: _card)
          .payment!;
      expect(s.listReceipts().first.status, PaymentStatus.accepted);
      s.reconcile(p.id, actor: 'admin_other');
      expect(s.listReceipts().first.status, PaymentStatus.reconciled);
      // повтор в конечном статусе безопасен
      expect(s.reconcile(p.id, actor: 'admin_other').status, PaymentStatus.reconciled);
    });

    test('наличные: заявка → в кассу (Принят, квитанция с кассиром и сменой) → сверка', () {
      final s = seeded();
      final a = current(s, 101);
      final req = s.requestCash(chargeId: a.id, amountDirams: 6000, pointsToUse: 0, idempotencyKey: 'cash');
      expect(req.status, PaymentStatus.awaitingCash);
      expect(req.cashCode, startsWith('K-'));
      expect(() => s.reconcile(req.id, actor: 'x'), throwsA(isA<ApiException>()),
          reason: 'сначала внесение в кассу');
      final rec = s.recordCash(req.id, cashierName: 'Нигина', shiftLabel: 'Смена 15.12', actor: 'cashier_1');
      expect(rec.status, PaymentStatus.accepted);
      expect(rec.cashierName, 'Нигина');
      final receipt = s.listReceipts().first;
      expect(receipt.cashierName, 'Нигина');
      expect(receipt.shiftLabel, 'Смена 15.12');
      expect(s.reconcile(req.id, actor: 'admin_1').status, PaymentStatus.reconciled);
    });

    test('отказ требует причину, начисление не меняется', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.requestCash(chargeId: a.id, amountDirams: 6000, pointsToUse: 0, idempotencyKey: 'r');
      expect(() => s.reject(p.id, reason: '  '),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'REASON_REQUIRED')));
      final rej = s.reject(p.id, reason: 'Деньги не поступили');
      expect(rej.status, PaymentStatus.rejected);
      expect(rej.rejectReason, 'Деньги не поступили');
      expect(current(s, 101).remainingDirams, a.remainingDirams);
      expect(() => s.reconcile(p.id, actor: 'a'), throwsA(isA<ApiException>()),
          reason: 'критерий 4: отклонённый не сверить');
    });

    test('сторно возвращает долг, помечает квитанцию и требует причину (BR-031)', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.payByCard(
              chargeId: a.id, amountDirams: a.remainingDirams, pointsToUse: 0, idempotencyKey: 'rev', card: _card)
          .payment!;
      expect(current(s, 101).status, ChargeStatus.paid);
      expect(() => s.reverse(p.id, reason: ''), throwsA(isA<ApiException>()));
      final rev = s.reverse(p.id, reason: 'Возврат по заявлению');
      expect(rev.status, PaymentStatus.reversed);
      expect(rev.reverseReason, 'Возврат по заявлению');
      expect(current(s, 101).remainingDirams, a.remainingDirams);
      expect(s.listReceipts().first.status, PaymentStatus.reversed);
      expect(() => s.reconcile(p.id, actor: 'a'), throwsA(isA<ApiException>()),
          reason: 'сторнированный сверить нельзя');
      expect(s.reverse(p.id, reason: 'ещё раз').status, PaymentStatus.reversed,
          reason: 'повтор в конечном статусе не действие');
    });

    test('сторно возможно и после сверки, но не для ожидающего платежа', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.requestCash(chargeId: a.id, amountDirams: 6000, pointsToUse: 0, idempotencyKey: 'w');
      expect(() => s.reverse(p.id, reason: 'x'), throwsA(isA<ApiException>()));
      s.recordCash(p.id, cashierName: 'К', shiftLabel: 'С', actor: 'cashier');
      s.reconcile(p.id, actor: 'admin');
      expect(s.reverse(p.id, reason: 'ошибка кассира').status, PaymentStatus.reversed);
    });

    test('самосверка: без подтверждения отклонена, с подтверждением помечена', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.requestCash(chargeId: a.id, amountDirams: 6000, pointsToUse: 0, idempotencyKey: 'self');
      s.recordCash(p.id, cashierName: 'Я', shiftLabel: 'С', actor: 'me');
      expect(() => s.reconcile(p.id, actor: 'me'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'SELF_RECONCILE_CONFIRM_REQUIRED')));
      final done = s.reconcile(p.id, actor: 'me', selfConfirm: true);
      expect(done.status, PaymentStatus.reconciled);
      expect(done.selfReconciled, isTrue);
    });
  });

  group('SYS-DOC-010: номера квитанций уникальны в центре', () {
    test('номера растут по порядку в центре и не пересекаются между центрами', () {
      final s = seeded();
      final c1 = current(s, 101); // центр 1
      final c2 = current(s, 1001); // центр 2
      final numbers = <String>[];
      for (var i = 0; i < 3; i++) {
        numbers.add(s
            .payByCard(
                chargeId: c1.id, amountDirams: 1000, pointsToUse: 0, idempotencyKey: 'n1$i', card: _card)
            .payment!
            .receiptNumber);
      }
      final other = s
          .payByCard(chargeId: c2.id, amountDirams: 1000, pointsToUse: 0, idempotencyKey: 'n2', card: _card)
          .payment!
          .receiptNumber;
      expect(numbers.toSet().length, 3);
      for (final n in numbers) {
        expect(n, startsWith('R-1-2026-'));
      }
      expect(other, startsWith('R-2-2026-'));
      final all = s.listReceipts().map((r) => r.receiptNumber).toList();
      expect(all.toSet().length, all.length, reason: 'все номера уникальны');
      final nums = numbers.map((n) => int.parse(n.split('-').last)).toList();
      expect(nums[1], nums[0] + 1);
      expect(nums[2], nums[1] + 1);
    });

    test('квитанция не фискальная: у модели есть код проверки без персональных данных', () {
      final s = seeded();
      final r = s.listReceipts().first;
      expect(r.referenceCode, startsWith('LINIYA-'));
      expect(r.referenceCode.contains(r.childName), isFalse);
    });
  });

  group('CTR-FIN-030: баллы', () {
    test('баллами нельзя больше долга и больше баланса', () {
      final s = seeded();
      final c = current(s, 101); // 480 с., у ребёнка 180 б. по 50 дирам = 90 с.
      expect(
          () => s.payWithPoints(chargeId: c.id, pointsToUse: 181, idempotencyKey: 'p1'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'INSUFFICIENT_POINTS')));
      final small = s.listCharges(childId: 106).firstWhere((x) => x.groupName == 'Английский A2' && x.period == '2026-12');
      expect(
          () => s.payWithPoints(chargeId: small.id, pointsToUse: 100, idempotencyKey: 'p2'),
          returnsNormally);
    });

    test('оплата баллами списывает баланс и показывается отдельной строкой', () {
      final host = _Host();
      final s = seeded(host: host);
      final c = current(s, 101);
      final p = s.payWithPoints(chargeId: c.id, pointsToUse: 100, idempotencyKey: 'pp');
      expect(p.method, PayMethod.points);
      expect(p.moneyDirams, 0);
      expect(host.coins[101], 80);
      final after = current(s, 101);
      expect(after.paidPointsDirams, 5000);
      expect(after.paidMoneyDirams, c.paidMoneyDirams, reason: 'деньги не затронуты');
      // повтор с тем же ключом не списывает дважды
      s.payWithPoints(chargeId: c.id, pointsToUse: 100, idempotencyKey: 'pp');
      expect(host.coins[101], 80);
    });

    test('смешанный платёж: деньги + баллы в одной квитанции', () {
      final host = _Host();
      final s = seeded(host: host);
      final c = current(s, 101);
      final p = s
          .payByCard(chargeId: c.id, amountDirams: 20000, pointsToUse: 40, idempotencyKey: 'mix', card: _card)
          .payment!;
      expect(p.pointsDirams, 2000);
      final receipt = s.listReceipts().first;
      expect(receipt.paidAmountDirams, 20000);
      expect(receipt.pointsDiscountDirams, 2000);
      expect(receipt.originalAmountDirams, 22000);
    });
  });

  group('демо-подтверждение центром', () {
    test('одной операцией проводит наличные через кассу и сверку', () {
      final s = seeded();
      final a = current(s, 101);
      final p = s.requestCash(chargeId: a.id, amountDirams: 6000, pointsToUse: 0, idempotencyKey: 'demo');
      final done = s.emulateCenterConfirmation(p.id);
      expect(done.status, PaymentStatus.reconciled);
      expect(done.cashierName, isNotEmpty);
      expect(done.receiptNumber, isNotEmpty);
    });
  });
}
