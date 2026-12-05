import '../../core/finance/charge_logic.dart';

/// Модели помесячных начислений и приёма оплаты (CTR-FIN-020…070, BR-026…BR-033).
/// Деньги везде целые дирамы (BR-027), баллы целые, отдельной строкой от денег (BR-030).

/// Статус начисления за месяц (BR-029).
enum ChargeStatus { unpaid, partial, paid, overdue }

/// Начисление на связку «ученик + группа» за календарный месяц (BR-028, CTR-FIN-050).
///
/// Поля, которых нет на сервере, остаются пустыми: так [paidPointsDirams] и
/// [overpaymentDirams] в режиме API равны 0, пока бэкенд их не отдаёт.
class MonthlyCharge {
  const MonthlyCharge({
    required this.id,
    required this.childId,
    required this.childName,
    required this.groupId,
    required this.groupName,
    required this.period,
    required this.baseDirams,
    this.discountDirams = 0,
    this.discountNote = '',
    this.paidMoneyDirams = 0,
    this.paidPointsDirams = 0,
    this.pendingDirams = 0,
    this.overpaymentDirams = 0,
    this.overdue = false,
    this.centerId = 0,
  });

  final int id;
  final int centerId;
  final int childId;
  final String childName;
  final int groupId;
  final String groupName;

  /// Календарный месяц `YYYY-MM`.
  final String period;

  /// Базовая сумма (до скидки); скидка показывается отдельной строкой (CTR-FIN-100).
  final int baseDirams;
  final int discountDirams;
  final String discountNote;

  /// Принятые деньги и оплата баллами: разные строки (CTR-FIN-030).
  final int paidMoneyDirams;
  final int paidPointsDirams;

  /// Заявленные, но ещё не подтверждённые центром платежи (в долг не засчитываются).
  final int pendingDirams;

  /// Лишний остаток по этому месяцу; сам на другие месяцы не распределяется (BR-029).
  final int overpaymentDirams;

  /// Просрочка с 1-го числа следующего месяца; на сервере вычисляется (`overdue`).
  final bool overdue;

  /// Сумма к оплате: база минус скидка.
  int get dueDirams => baseDirams > discountDirams ? baseDirams - discountDirams : 0;

  int get settledDirams => paidMoneyDirams + paidPointsDirams;

  int get remainingDirams =>
      dueDirams > settledDirams ? dueDirams - settledDirams : 0;

  ChargeStatus get status => chargeStatusOf(
        dueDirams: dueDirams,
        settledDirams: settledDirams,
        overdue: overdue,
      );

  bool get isOpen => remainingDirams > 0;

  MonthlyCharge copyWith({
    int? paidMoneyDirams,
    int? paidPointsDirams,
    int? pendingDirams,
    int? overpaymentDirams,
    bool? overdue,
  }) {
    return MonthlyCharge(
      id: id,
      centerId: centerId,
      childId: childId,
      childName: childName,
      groupId: groupId,
      groupName: groupName,
      period: period,
      baseDirams: baseDirams,
      discountDirams: discountDirams,
      discountNote: discountNote,
      paidMoneyDirams: paidMoneyDirams ?? this.paidMoneyDirams,
      paidPointsDirams: paidPointsDirams ?? this.paidPointsDirams,
      pendingDirams: pendingDirams ?? this.pendingDirams,
      overpaymentDirams: overpaymentDirams ?? this.overpaymentDirams,
      overdue: overdue ?? this.overdue,
    );
  }
}

/// Способ приёма оплаты (CTR-FIN-060). Платформа денег не принимает (BR-026).
enum PayMethod {
  /// Эквайринг центра: платёж приходит подписанным вебхуком, сразу «Принят».
  card('acquiring'),

  /// Перевод на кошелёк или карту сотрудника (p2p) по номеру транзакции (BR-033).
  p2p('p2p'),

  /// Наличные в кассе центра.
  cash('cash'),

  /// Оплата месяца баллами (CTR-FIN-030).
  points('points');

  const PayMethod(this.apiValue);
  final String apiValue;

  static PayMethod? fromApi(String? v) {
    switch (v) {
      case 'acquiring':
      case 'acq':
      case 'card':
        return PayMethod.card;
      case 'p2p':
        return PayMethod.p2p;
      case 'cash':
        return PayMethod.cash;
      case 'points':
        return PayMethod.points;
    }
    return null;
  }
}

/// Статус платежа: «Ожидает» → «Принят» → «Сверен», либо «Отклонён» / «Сторнирован».
enum PaymentStatus {
  awaitingCenter,
  awaitingCash,
  accepted,
  reconciled,
  rejected,
  reversed;

  /// Платёж ждёт действия центра.
  bool get isPending =>
      this == PaymentStatus.awaitingCenter || this == PaymentStatus.awaitingCash;

  /// Деньги засчитаны в начисление.
  bool get isApplied =>
      this == PaymentStatus.accepted || this == PaymentStatus.reconciled;
}

/// Платёж по начислению (родитель/ученик сообщает, центр принимает и сверяет).
class ChargePayment {
  const ChargePayment({
    required this.id,
    required this.chargeId,
    required this.childId,
    required this.childName,
    required this.groupName,
    required this.period,
    required this.method,
    required this.status,
    required this.moneyDirams,
    required this.createdAt,
    this.centerId = 0,
    this.pointsUsed = 0,
    this.pointsDirams = 0,
    this.idempotencyKey = '',
    this.txNo = '',
    this.cardLast4 = '',
    this.transferDate,
    this.hasScreenshot = false,
    this.cashCode = '',
    this.cashierName = '',
    this.shiftLabel = '',
    this.recordedBy = '',
    this.receiptId,
    this.receiptNumber = '',
    this.reconciledAt,
    this.reconciledBy = '',
    this.selfReconciled = false,
    this.rejectReason = '',
    this.reverseReason = '',
    this.overpaymentDirams = 0,
  });

  final int id;
  final int centerId;
  final int chargeId;
  final int childId;
  final String childName;
  final String groupName;
  final String period;
  final PayMethod method;
  final PaymentStatus status;

  /// Деньги платежа (без баллов).
  final int moneyDirams;
  final int pointsUsed;
  final int pointsDirams;
  final DateTime createdAt;
  final String idempotencyKey;

  // p2p (CTR-FIN-060): номер транзакции, последние 4 цифры, дата перевода.
  final String txNo;
  final String cardLast4;
  final DateTime? transferDate;
  final bool hasScreenshot;

  // Наличные: код кассира и данные приёма.
  final String cashCode;
  final String cashierName;
  final String shiftLabel;

  /// Кто внёс платёж в учёт (для правила самосверки, CTR-FIN-070).
  final String recordedBy;

  final int? receiptId;
  final String receiptNumber;
  final DateTime? reconciledAt;
  final String reconciledBy;
  final bool selfReconciled;
  final String rejectReason;
  final String reverseReason;
  final int overpaymentDirams;

  int get totalDirams => moneyDirams + pointsDirams;

  ChargePayment copyWith({
    PaymentStatus? status,
    String? cashierName,
    String? shiftLabel,
    String? recordedBy,
    int? receiptId,
    String? receiptNumber,
    DateTime? reconciledAt,
    String? reconciledBy,
    bool? selfReconciled,
    String? rejectReason,
    String? reverseReason,
    int? overpaymentDirams,
  }) {
    return ChargePayment(
      id: id,
      centerId: centerId,
      chargeId: chargeId,
      childId: childId,
      childName: childName,
      groupName: groupName,
      period: period,
      method: method,
      status: status ?? this.status,
      moneyDirams: moneyDirams,
      createdAt: createdAt,
      pointsUsed: pointsUsed,
      pointsDirams: pointsDirams,
      idempotencyKey: idempotencyKey,
      txNo: txNo,
      cardLast4: cardLast4,
      transferDate: transferDate,
      hasScreenshot: hasScreenshot,
      cashCode: cashCode,
      cashierName: cashierName ?? this.cashierName,
      shiftLabel: shiftLabel ?? this.shiftLabel,
      recordedBy: recordedBy ?? this.recordedBy,
      receiptId: receiptId ?? this.receiptId,
      receiptNumber: receiptNumber ?? this.receiptNumber,
      reconciledAt: reconciledAt ?? this.reconciledAt,
      reconciledBy: reconciledBy ?? this.reconciledBy,
      selfReconciled: selfReconciled ?? this.selfReconciled,
      rejectReason: rejectReason ?? this.rejectReason,
      reverseReason: reverseReason ?? this.reverseReason,
      overpaymentDirams: overpaymentDirams ?? this.overpaymentDirams,
    );
  }
}

/// Реквизиты перевода p2p (кошелёк или карта сотрудника центра).
class TransferRequisites {
  const TransferRequisites({
    required this.recipient,
    required this.account,
    this.bankName = '',
  });

  final String recipient;

  /// Номер кошелька или карты получателя.
  final String account;
  final String bankName;
}

/// Касса центра: адрес и часы работы для оплаты наличными.
class CashDesk {
  const CashDesk({required this.branchName, required this.address, required this.hours});

  final String branchName;
  final String address;
  final String hours;
}

/// Какие способы приёма включил центр и их реквизиты (CTR-FIN-060, CTR-FIN-030).
class CenterPaymentSettings {
  const CenterPaymentSettings({
    required this.centerName,
    required this.enabledMethods,
    this.requisites,
    this.cashDesk,
    this.diramsPerPoint = 50,
  });

  final String centerName;
  final Set<PayMethod> enabledMethods;
  final TransferRequisites? requisites;
  final CashDesk? cashDesk;

  /// Курс обмена баллов задаёт центр (CTR-FIN-030): сколько дирамов стоит один балл.
  final int diramsPerPoint;

  bool isEnabled(PayMethod m) => enabledMethods.contains(m);
}

/// Данные карты для имитации эквайринга. Не хранятся и не логируются:
/// [toString] скрывает всё, кроме последних четырёх цифр.
class CardCheckout {
  const CardCheckout({
    required this.number,
    required this.expiry,
    required this.cvc,
    required this.holder,
  });

  final String number;
  final String expiry;
  final String cvc;
  final String holder;

  String get digits => number.replaceAll(RegExp(r'\D'), '');

  String get last4 {
    final d = digits;
    return d.length < 4 ? '' : d.substring(d.length - 4);
  }

  @override
  String toString() => 'CardCheckout(****$last4)';
}

/// Исход попытки оплаты картой.
enum CardOutcome { success, declined, threeDsRequired }

class CardPayResult {
  const CardPayResult({required this.outcome, this.payment, this.reason = ''});

  final CardOutcome outcome;
  final ChargePayment? payment;
  final String reason;
}
