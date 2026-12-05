import '../../core/error/api_error.dart';
import '../../core/finance/charge_logic.dart';
import '../../core/finance/luhn.dart';
import '../models/billing_models.dart';
import '../models/role_models.dart';

/// Связь хранилища платежей с остальным mock-репозиторием (баллы детей, уведомления).
abstract class MockPaymentHost {
  int coinsOf(int childId);
  void spendCoins(int childId, int points);
  void notifyRole(String role, {required String title, required String body});
}

class _ChargeRec {
  _ChargeRec({
    required this.id,
    required this.centerId,
    required this.childId,
    required this.childName,
    required this.groupId,
    required this.groupName,
    required this.period,
    required this.baseDirams,
    this.discountDirams = 0,
    this.discountNote = '',
  });

  final int id;
  final int centerId;
  final int childId;
  final String childName;
  final int groupId;
  final String groupName;
  final String period;
  final int baseDirams;
  final int discountDirams;
  final String discountNote;
  int paidMoney = 0;
  int paidPoints = 0;
}

/// Состояние приёма оплаты для mock-режима: начисления по месяцам, платежи, квитанции,
/// настройки способов приёма центра. Платформа деньги не принимает (BR-026): здесь
/// только фиксация факта оплаты и учёт долга.
///
/// Правила, которые сервер должен будет держать сам:
/// * идемпотентность по `Idempotency-Key`: повтор возвращает прежний платёж;
/// * номер транзакции p2p уникален в центре (BR-033);
/// * номер квитанции уникален в центре и растёт по порядку;
/// * проведённый платёж не правится: только сторно с причиной (BR-031);
/// * лишний остаток по месяцу на другие месяцы не распределяется (BR-029).
class MockPaymentStore {
  MockPaymentStore({required this.host, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final MockPaymentHost host;
  final DateTime Function() _clock;

  final List<_ChargeRec> _charges = [];
  final List<ChargePayment> _payments = [];
  final List<PaymentReceipt> _receipts = [];
  final Map<String, int> _paymentByKey = {};
  final Map<int, int> _receiptSeq = {};
  final Map<int, CenterPaymentSettings> _settingsOverride = {};
  int _nextChargeId = 5000;
  int _nextPaymentId = 9000;
  int _nextReceiptId = 9500;
  bool _seeded = false;

  /// Код «самосверки» актора по умолчанию для демонстрации.
  static const String adminActor = 'center_admin';

  static const Map<int, String> centerNames = {
    1: 'Сино Академия',
    2: 'Умед Плюс',
    3: 'Ориён Лингва',
  };

  // --- Настройки центра ---

  CenterPaymentSettings settingsFor(int centerId) {
    final override = _settingsOverride[centerId];
    if (override != null) return override;
    final name = centerNames[centerId] ?? 'Центр $centerId';
    // Центр 3 принимает только кассу и перевод; остальные включили все способы.
    final enabled = centerId == 3
        ? {PayMethod.cash, PayMethod.p2p}
        : {PayMethod.card, PayMethod.p2p, PayMethod.cash};
    return CenterPaymentSettings(
      centerName: name,
      enabledMethods: enabled,
      requisites: TransferRequisites(
        recipient: 'Рахимов Фаррух Н.',
        account: '+992 90 555 01 0$centerId',
        bankName: 'Душанбе Сити Банк',
      ),
      cashDesk: const CashDesk(
        branchName: 'Касса, главный филиал',
        address: 'пр. Рудаки, 82, Душанбе, 1 этаж',
        hours: 'Пн–Сб 09:00–18:00',
      ),
    );
  }

  /// Центр меняет набор включённых способов (CTR-FIN-060).
  void updateSettings(int centerId, CenterPaymentSettings settings) =>
      _settingsOverride[centerId] = settings;

  // --- Начисления ---

  /// Сеет начисления по детям один раз: несколько месяцев на ребёнка и группу
  /// (оплачен, частично, просрочен, текущий), ученик в двух группах получает отдельные счета.
  void ensureSeeded(List<ParentChildSummary> children,
      {required int Function(ParentChildSummary) centerOf}) {
    if (_seeded) return;
    _seeded = true;
    final now = _clock();
    final cur = periodOf(now);
    var idx = 0;
    for (final c in children) {
      final centerId = centerOf(c);
      final base = 30000 + (idx % 3) * 6000 + (c.id % 2) * 6000;
      _ChargeRec add(String period, int amount,
          {int groupId = 0,
          String? group,
          int discount = 0,
          String note = ''}) {
        final rec = _ChargeRec(
          id: _nextChargeId++,
          centerId: centerId,
          childId: c.id,
          childName: c.name,
          groupId: groupId == 0 ? c.id * 10 : groupId,
          groupName: group ?? c.groupName,
          period: period,
          baseDirams: amount,
          discountDirams: discount,
          discountNote: note,
        );
        _charges.add(rec);
        return rec;
      }

      void seedPaid(_ChargeRec r, int money, int pointsDirams, PayMethod m, int monthsAgo,
          {PaymentStatus status = PaymentStatus.reconciled}) {
        var at = DateTime(now.year, now.month - monthsAgo, 5, 12, 30);
        if (at.isAfter(now)) at = now;
        _seedPayment(r, money, pointsDirams, m, at, status);
      }

      switch (c.id) {
        case 101: // Алишер: закрытые месяцы, частичная оплата с просрочкой, текущий месяц.
          seedPaid(add(shiftPeriod(cur, -3), 48000), 48000, 0, PayMethod.card, 3);
          seedPaid(add(shiftPeriod(cur, -2), 48000), 48000, 0, PayMethod.cash, 2);
          seedPaid(add(shiftPeriod(cur, -1), 48000), 20000, 0, PayMethod.p2p, 1);
          add(cur, 48000);
        case 106: // Мадина: две группы, скидка, баллы, просрочка.
          seedPaid(add(shiftPeriod(cur, -3), 36000), 36000, 0, PayMethod.cash, 3);
          seedPaid(
              add(shiftPeriod(cur, -2), 36000,
                  discount: 3600, note: 'Семья от двух учеников, 10%'),
              32400,
              0,
              PayMethod.card,
              2);
          add(shiftPeriod(cur, -1), 36000);
          seedPaid(add(cur, 36000), 10000, 2000, PayMethod.p2p, 0);
          seedPaid(
              add(shiftPeriod(cur, -1), 30000,
                  groupId: 1061, group: 'Английский A2'),
              30000,
              0,
              PayMethod.card,
              1);
          add(cur, 30000, groupId: 1061, group: 'Английский A2');
        default:
          // Дети из групп центров: прошлый месяц закрыт, у второго с переплатой, текущий открыт.
          final overpay = idx % 2 == 1;
          seedPaid(add(shiftPeriod(cur, -2), base), overpay ? base + 5000 : base, 0,
              PayMethod.cash, 2);
          seedPaid(add(shiftPeriod(cur, -1), base), base, 0, PayMethod.card, 1);
          if (idx % 2 == 1) add(shiftPeriod(cur, -1), 15000, group: 'Турнирный взнос');
          add(cur, base);
      }
      idx++;
    }
  }

  void _seedPayment(_ChargeRec r, int money, int pointsDirams, PayMethod m,
      DateTime at, PaymentStatus status) {
    r.paidMoney += money;
    r.paidPoints += pointsDirams;
    final p = ChargePayment(
      id: _nextPaymentId++,
      centerId: r.centerId,
      chargeId: r.id,
      childId: r.childId,
      childName: r.childName,
      groupName: r.groupName,
      period: r.period,
      method: m,
      status: status,
      moneyDirams: money,
      pointsUsed: pointsDirams ~/ 50,
      pointsDirams: pointsDirams,
      createdAt: at,
      txNo: m == PayMethod.p2p ? 'SEED-${r.id}' : '',
      cardLast4: m == PayMethod.p2p ? '4417' : '',
      transferDate: m == PayMethod.p2p ? at : null,
      cashierName: m == PayMethod.cash ? 'Нигина Хасанова' : '',
      shiftLabel: m == PayMethod.cash ? 'Смена ${at.day}.${at.month}, утро' : '',
      recordedBy: m == PayMethod.cash ? 'cashier' : 'seed',
      reconciledAt: at,
      reconciledBy: 'seed',
    );
    final rec = _issueReceipt(p, at, status);
    _payments.add(p.copyWith(receiptId: rec.id, receiptNumber: rec.receiptNumber));
  }

  List<MonthlyCharge> listCharges({int? childId}) {
    return [
      for (final r in _charges)
        if (childId == null || r.childId == childId) _build(r),
    ]..sort((a, b) {
        final byPeriod = b.period.compareTo(a.period);
        return byPeriod != 0 ? byPeriod : a.id.compareTo(b.id);
      });
  }

  MonthlyCharge? chargeById(int id) {
    for (final r in _charges) {
      if (r.id == id) return _build(r);
    }
    return null;
  }

  _ChargeRec _rec(int chargeId) {
    for (final r in _charges) {
      if (r.id == chargeId) return r;
    }
    throw const ApiException(
        code: 'NOT_FOUND', message: 'Начисление не найдено', statusCode: 404);
  }

  MonthlyCharge _build(_ChargeRec r) {
    final now = _clock();
    final due = r.baseDirams > r.discountDirams ? r.baseDirams - r.discountDirams : 0;
    final settled = r.paidMoney + r.paidPoints;
    final remaining = due > settled ? due - settled : 0;
    var pending = 0;
    for (final p in _payments) {
      if (p.chargeId == r.id && p.status.isPending) pending += p.totalDirams;
    }
    return MonthlyCharge(
      id: r.id,
      centerId: r.centerId,
      childId: r.childId,
      childName: r.childName,
      groupId: r.groupId,
      groupName: r.groupName,
      period: r.period,
      baseDirams: r.baseDirams,
      discountDirams: r.discountDirams,
      discountNote: r.discountNote,
      paidMoneyDirams: r.paidMoney,
      paidPointsDirams: r.paidPoints,
      pendingDirams: pending,
      overpaymentDirams: overpaymentOf(dueDirams: due, settledDirams: settled),
      overdue: isPeriodOverdue(r.period, remaining, now),
    );
  }

  // --- Создание платежей ---

  ChargePayment? _byKey(String key) {
    if (key.isEmpty) return null;
    final id = _paymentByKey[key];
    if (id == null) return null;
    return _payments.firstWhere((p) => p.id == id);
  }

  void _requireMethod(int centerId, PayMethod m) {
    if (!settingsFor(centerId).isEnabled(m)) {
      throw const ApiException(
        code: 'METHOD_DISABLED',
        message: 'Этот способ оплаты отключён в центре',
      );
    }
  }

  /// Проверка суммы и баллов; возвращает баллы в дирамах.
  int _validate(_ChargeRec r, int moneyDirams, int points, {required bool moneyRequired}) {
    if (moneyRequired) {
      final problem = validateMoneyAmount(moneyDirams);
      if (problem != null) {
        throw ApiException(
          code: 'AMOUNT_RANGE',
          message: 'Сумма платежа вне допустимых пределов',
          fields: {'amount': problem.name},
        );
      }
    } else if (moneyDirams != 0) {
      throw const ApiException(
          code: 'VALIDATION', message: 'Оплата баллами не принимает деньги');
    }
    if (points < 0) {
      throw const ApiException(code: 'VALIDATION', message: 'Баллы не могут быть отрицательными');
    }
    final rate = settingsFor(r.centerId).diramsPerPoint;
    final pointsDirams = points * rate;
    final remaining = _build(r).remainingDirams;
    if (points > host.coinsOf(r.childId)) {
      throw const ApiException(
        code: 'INSUFFICIENT_POINTS',
        message: 'Недостаточно баллов',
        fields: {'points': 'insufficient'},
      );
    }
    if (pointsDirams > remaining) {
      throw const ApiException(
        code: 'POINTS_EXCEED_DEBT',
        message: 'Баллами нельзя оплатить больше долга по месяцу',
        fields: {'points': 'exceeds_debt'},
      );
    }
    if (!moneyRequired && points <= 0) {
      throw const ApiException(code: 'VALIDATION', message: 'Укажите число баллов');
    }
    return pointsDirams;
  }

  ChargePayment _create({
    required _ChargeRec r,
    required PayMethod method,
    required PaymentStatus status,
    required int money,
    required int points,
    required int pointsDirams,
    required String key,
    String txNo = '',
    String cardLast4 = '',
    DateTime? transferDate,
    bool hasScreenshot = false,
    String cashCode = '',
    String recordedBy = '',
  }) {
    final p = ChargePayment(
      id: _nextPaymentId++,
      centerId: r.centerId,
      chargeId: r.id,
      childId: r.childId,
      childName: r.childName,
      groupName: r.groupName,
      period: r.period,
      method: method,
      status: status,
      moneyDirams: money,
      pointsUsed: points,
      pointsDirams: pointsDirams,
      createdAt: _clock(),
      idempotencyKey: key,
      txNo: txNo,
      cardLast4: cardLast4,
      transferDate: transferDate,
      hasScreenshot: hasScreenshot,
      cashCode: cashCode,
      recordedBy: recordedBy,
    );
    _payments.add(p);
    if (key.isNotEmpty) _paymentByKey[key] = p.id;
    return p;
  }

  /// Эквайринг центра (имитация вебхука): карта проверяется по Луну; тестовые номера дают
  /// успех, отказ или шаг 3-D Secure. Номер, срок и CVC не сохраняются и не логируются.
  CardPayResult payByCard({
    required int chargeId,
    required int amountDirams,
    required int pointsToUse,
    required String idempotencyKey,
    required CardCheckout card,
    String? threeDsCode,
  }) {
    final existing = _byKey(idempotencyKey);
    if (existing != null) {
      return CardPayResult(outcome: CardOutcome.success, payment: existing);
    }
    final r = _rec(chargeId);
    _requireMethod(r.centerId, PayMethod.card);
    final pointsDirams = _validate(r, amountDirams, pointsToUse, moneyRequired: true);
    if (!luhnValid(card.digits) || !expiryValid(card.expiry, _clock()) || !cvcValid(card.cvc)) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Проверьте данные карты',
        fields: {'card': 'invalid'},
      );
    }
    final digits = card.digits;
    if (digits == kTestCardDeclined.replaceAll(' ', '')) {
      return const CardPayResult(
          outcome: CardOutcome.declined, reason: 'Банк отклонил операцию');
    }
    if (digits == kTestCard3ds.replaceAll(' ', '')) {
      if (threeDsCode == null) {
        return const CardPayResult(outcome: CardOutcome.threeDsRequired);
      }
      if (threeDsCode != kTestThreeDsCode) {
        return const CardPayResult(
            outcome: CardOutcome.declined, reason: 'Неверный код 3-D Secure');
      }
    }
    final p = _create(
      r: r,
      method: PayMethod.card,
      status: PaymentStatus.accepted,
      money: amountDirams,
      points: pointsToUse,
      pointsDirams: pointsDirams,
      key: idempotencyKey,
      cardLast4: card.last4,
      recordedBy: 'acquiring',
    );
    final done = _apply(p);
    host.notifyRole('parent',
        title: 'Платёж принят',
        body:
            '${r.childName}, ${r.groupName}, ${monthLabel(r.period, 'ru')}: ${_fmt(p.moneyDirams)}. Квитанция ${done.receiptNumber}.');
    return CardPayResult(outcome: CardOutcome.success, payment: done);
  }

  /// Перевод p2p: платёж ждёт подтверждения центра. Номер транзакции уникален в центре (BR-033).
  ChargePayment submitTransfer({
    required int chargeId,
    required int amountDirams,
    required int pointsToUse,
    required String idempotencyKey,
    required String txNo,
    required String cardLast4,
    required DateTime transferDate,
    bool hasScreenshot = false,
  }) {
    final existing = _byKey(idempotencyKey);
    if (existing != null) return existing;
    final r = _rec(chargeId);
    _requireMethod(r.centerId, PayMethod.p2p);
    final pointsDirams = _validate(r, amountDirams, pointsToUse, moneyRequired: true);
    final tx = normalizeTxNo(txNo);
    final fields = <String, String>{};
    if (tx.length < 4) fields['txNo'] = 'invalid';
    if (!RegExp(r'^\d{4}$').hasMatch(cardLast4.trim())) fields['cardLast4'] = 'invalid';
    final today = _clock();
    if (transferDate.isAfter(DateTime(today.year, today.month, today.day, 23, 59, 59))) {
      fields['date'] = 'future';
    }
    if (fields.isNotEmpty) {
      throw ApiException(
          code: 'VALIDATION', message: 'Проверьте реквизиты перевода', fields: fields);
    }
    if (isTxNoUsed(r.centerId, tx)) {
      throw const ApiException(
        code: 'DUPLICATE_TX',
        message: 'Номер транзакции уже использован в этом центре',
        fields: {'txNo': 'duplicate'},
      );
    }
    final p = _create(
      r: r,
      method: PayMethod.p2p,
      status: PaymentStatus.awaitingCenter,
      money: amountDirams,
      points: pointsToUse,
      pointsDirams: pointsDirams,
      key: idempotencyKey,
      txNo: tx,
      cardLast4: cardLast4.trim(),
      transferDate: transferDate,
      hasScreenshot: hasScreenshot,
      recordedBy: 'parent:${r.childId}',
    );
    return p;
  }

  /// Номер транзакции без пробелов и регистра: «ab 12» и «AB12» совпадают.
  static String normalizeTxNo(String raw) =>
      raw.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// Использован ли номер транзакции в центре (отклонённые платежи номер не занимают).
  bool isTxNoUsed(int centerId, String normalizedTx) => _payments.any((p) =>
      p.centerId == centerId &&
      p.method == PayMethod.p2p &&
      p.status != PaymentStatus.rejected &&
      p.txNo == normalizedTx);

  /// Код кассира для начисления: родитель называет его в кассе, кассир находит платёж.
  static String cashCodeFor(int chargeId) => demoCashCode(chargeId);

  /// Заявка на оплату наличными: ждёт внесения в кассу.
  ChargePayment requestCash({
    required int chargeId,
    required int amountDirams,
    required int pointsToUse,
    required String idempotencyKey,
  }) {
    final existing = _byKey(idempotencyKey);
    if (existing != null) return existing;
    final r = _rec(chargeId);
    _requireMethod(r.centerId, PayMethod.cash);
    final pointsDirams = _validate(r, amountDirams, pointsToUse, moneyRequired: true);
    return _create(
      r: r,
      method: PayMethod.cash,
      status: PaymentStatus.awaitingCash,
      money: amountDirams,
      points: pointsToUse,
      pointsDirams: pointsDirams,
      key: idempotencyKey,
      cashCode: demoCashCode(r.id),
      recordedBy: 'parent:${r.childId}',
    );
  }

  /// Оплата месяца только баллами (CTR-FIN-030): без участия кассы, засчитывается сразу.
  ChargePayment payWithPoints({
    required int chargeId,
    required int pointsToUse,
    required String idempotencyKey,
  }) {
    final existing = _byKey(idempotencyKey);
    if (existing != null) return existing;
    final r = _rec(chargeId);
    final pointsDirams = _validate(r, 0, pointsToUse, moneyRequired: false);
    final p = _create(
      r: r,
      method: PayMethod.points,
      status: PaymentStatus.accepted,
      money: 0,
      points: pointsToUse,
      pointsDirams: pointsDirams,
      key: idempotencyKey,
      recordedBy: 'points',
    );
    return _apply(p);
  }

  // --- Чтение ---

  List<ChargePayment> listPayments({int? childId, int? chargeId, int? centerId}) {
    final list = [
      for (final p in _payments)
        if ((childId == null || p.childId == childId) &&
            (chargeId == null || p.chargeId == chargeId) &&
            (centerId == null || p.centerId == centerId))
          p,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  ChargePayment paymentById(int id) {
    for (final p in _payments) {
      if (p.id == id) return p;
    }
    throw const ApiException(
        code: 'NOT_FOUND', message: 'Платёж не найден', statusCode: 404);
  }

  List<PaymentReceipt> listReceipts() =>
      List<PaymentReceipt>.from(_receipts.reversed);

  // --- Операции центра: приём в кассу, сверка, отказ, сторно ---

  /// Кассир вносит заявку на наличные: появляется квитанция, платёж «Принят».
  ChargePayment recordCash(int paymentId,
      {required String cashierName, required String shiftLabel, String actor = adminActor}) {
    final p = paymentById(paymentId);
    if (p.method != PayMethod.cash || p.status != PaymentStatus.awaitingCash) {
      throw const ApiException(
          code: 'INVALID_STATE', message: 'Платёж нельзя внести в кассу');
    }
    final accepted = p.copyWith(
      status: PaymentStatus.accepted,
      cashierName: cashierName,
      shiftLabel: shiftLabel,
      recordedBy: actor,
    );
    _replace(accepted);
    final done = _apply(accepted);
    host.notifyRole('parent',
        title: 'Наличные приняты в кассе',
        body:
            '${p.childName}: ${_fmt(p.moneyDirams)}, квитанция ${done.receiptNumber}. Кассир ${done.cashierName}.');
    return done;
  }

  /// Сверка (CTR-FIN-070): «Принят» или p2p «Ожидает» → «Сверен». Собственный платёж
  /// сверяется только с явным подтверждением (самосверка).
  ChargePayment reconcile(int paymentId,
      {String actor = adminActor, bool selfConfirm = false}) {
    final p = paymentById(paymentId);
    if (p.status == PaymentStatus.reconciled) return p;
    if (p.status == PaymentStatus.reversed || p.status == PaymentStatus.rejected) {
      throw const ApiException(
          code: 'INVALID_STATE', message: 'Платёж в этом статусе сверить нельзя');
    }
    if (p.status == PaymentStatus.awaitingCash) {
      throw const ApiException(
          code: 'INVALID_STATE', message: 'Сначала внесите наличные в кассу');
    }
    final self = p.recordedBy == actor;
    if (self && !selfConfirm) {
      throw const ApiException(
        code: 'SELF_RECONCILE_CONFIRM_REQUIRED',
        message: 'Платёж внесли вы: подтвердите «я проверил поступление»',
      );
    }
    var current = p;
    if (current.status.isPending) {
      current = _apply(current.copyWith(status: PaymentStatus.accepted));
    }
    final done = current.copyWith(
      status: PaymentStatus.reconciled,
      reconciledAt: _clock(),
      reconciledBy: actor,
      selfReconciled: self,
    );
    _replace(done);
    _setReceiptStatus(done.receiptId, PaymentStatus.reconciled);
    host.notifyRole('parent',
        title: 'Платёж сверен',
        body: '${p.childName}, ${monthLabel(p.period, 'ru')}: ${_fmt(p.moneyDirams)}. Квитанция ${done.receiptNumber}.');
    return done;
  }

  /// Отказ по ожидающему платежу; причина обязательна. Начисление не меняется.
  ChargePayment reject(int paymentId, {required String reason, String actor = adminActor}) {
    final p = paymentById(paymentId);
    final text = reason.trim();
    if (text.isEmpty) {
      throw const ApiException(
        code: 'REASON_REQUIRED',
        message: 'Укажите причину',
        fields: {'reason': 'required'},
      );
    }
    if (p.status == PaymentStatus.rejected) return p;
    if (!p.status.isPending) {
      throw const ApiException(
          code: 'INVALID_STATE', message: 'Отклонить можно только ожидающий платёж');
    }
    final done = p.copyWith(
      status: PaymentStatus.rejected,
      rejectReason: text,
      reconciledAt: _clock(),
      reconciledBy: actor,
    );
    _replace(done);
    host.notifyRole('parent',
        title: 'Платёж отклонён',
        body: '${p.childName}, ${monthLabel(p.period, 'ru')}: $text');
    return done;
  }

  /// Сторно с причиной (BR-031, CTR-FIN-090): долг пересчитан, квитанция «Сторнирована».
  /// Баллы не возвращаются (CTR-FIN-090).
  ChargePayment reverse(int paymentId, {required String reason, String actor = adminActor}) {
    final p = paymentById(paymentId);
    final text = reason.trim();
    if (text.isEmpty) {
      throw const ApiException(
        code: 'REASON_REQUIRED',
        message: 'Укажите причину',
        fields: {'reason': 'required'},
      );
    }
    if (p.status == PaymentStatus.reversed) return p;
    if (!p.status.isApplied) {
      throw const ApiException(
          code: 'INVALID_STATE', message: 'Сторнировать можно принятый или сверенный платёж');
    }
    final r = _rec(p.chargeId);
    r.paidMoney = r.paidMoney > p.moneyDirams ? r.paidMoney - p.moneyDirams : 0;
    final done = p.copyWith(status: PaymentStatus.reversed, reverseReason: text);
    _replace(done);
    _setReceiptStatus(done.receiptId, PaymentStatus.reversed);
    host.notifyRole('parent',
        title: 'Платёж сторнирован',
        body: '${p.childName}, ${monthLabel(p.period, 'ru')}: $text');
    return done;
  }

  /// Демо одним нажатием (только mock): наличные вносятся в кассу, затем сверка.
  ChargePayment emulateCenterConfirmation(int paymentId) {
    var p = paymentById(paymentId);
    if (p.status == PaymentStatus.awaitingCash) {
      p = recordCash(paymentId,
          cashierName: 'Нигина Хасанова', shiftLabel: 'Смена ${_clock().day}.${_clock().month}, день', actor: 'demo_cashier');
    }
    return reconcile(paymentId, actor: 'demo_admin');
  }

  // --- Внутреннее ---

  void _replace(ChargePayment next) {
    final i = _payments.indexWhere((p) => p.id == next.id);
    _payments[i] = next;
  }

  /// Засчитывает платёж в начисление, списывает баллы, выпускает квитанцию.
  ChargePayment _apply(ChargePayment p) {
    final r = _rec(p.chargeId);
    final remainingBefore = _build(r).remainingDirams;
    r.paidMoney += p.moneyDirams;
    r.paidPoints += p.pointsDirams;
    if (p.pointsUsed > 0) host.spendCoins(p.childId, p.pointsUsed);
    final over = overpaymentForPayment(
      remainingDirams: remainingBefore,
      pointsDirams: p.pointsDirams,
      moneyDirams: p.moneyDirams,
    );
    final at = _clock();
    final status = p.status.isApplied ? p.status : PaymentStatus.accepted;
    final rec = _issueReceipt(p, at, status);
    final done = p.copyWith(
      status: status,
      receiptId: rec.id,
      receiptNumber: rec.receiptNumber,
      overpaymentDirams: over,
    );
    _replace(done);
    return done;
  }

  PaymentReceipt _issueReceipt(ChargePayment p, DateTime at, PaymentStatus status) {
    final seq = (_receiptSeq[p.centerId] ?? 0) + 1;
    _receiptSeq[p.centerId] = seq;
    final number = 'R-${p.centerId}-${at.year}-${seq.toString().padLeft(6, '0')}';
    final rec = PaymentReceipt(
      id: _nextReceiptId++,
      receiptNumber: number,
      centerName: centerNames[p.centerId] ?? 'Центр ${p.centerId}',
      childName: p.childName,
      title: '${p.groupName} · ${p.period}',
      originalAmountDirams: p.moneyDirams + p.pointsDirams,
      pointsDiscountDirams: p.pointsDirams,
      paidAmountDirams: p.moneyDirams,
      methodLabel: methodRu(p.method),
      paidAt: at,
      qrCodeToken: 'LINIYA-$number',
      status: status,
      method: p.method,
      groupName: p.groupName,
      period: p.period,
      cashierName: p.cashierName,
      shiftLabel: p.shiftLabel,
      paymentId: p.id,
    );
    _receipts.add(rec);
    return rec;
  }

  void _setReceiptStatus(int? id, PaymentStatus status) {
    if (id == null) return;
    final i = _receipts.indexWhere((r) => r.id == id);
    if (i >= 0) _receipts[i] = _receipts[i].copyWith(status: status);
  }

  static String methodRu(PayMethod m) => switch (m) {
        PayMethod.card => 'Банковская карта (эквайринг центра)',
        PayMethod.p2p => 'Перевод на кошелёк или карту сотрудника',
        PayMethod.cash => 'Наличные в кассе',
        PayMethod.points => 'Баллы',
      };

  static String _fmt(int dirams) {
    final s = dirams ~/ 100;
    final rem = dirams % 100;
    return rem == 0 ? '$s с.' : '$s,${rem.toString().padLeft(2, '0')} с.';
  }
}
