import '../../core/error/api_error.dart';
import '../models/billing_models.dart';
import '../models/role_models.dart';
import 'mock_payment_store.dart';

/// Адаптер хранилища платежей к остальному mock-репозиторию.
class CallbackPaymentHost implements MockPaymentHost {
  CallbackPaymentHost({
    required this.coins,
    required this.spend,
    required this.notify,
  });

  final int Function(int childId) coins;
  final void Function(int childId, int points) spend;
  final void Function(String role, String title, String body) notify;

  @override
  int coinsOf(int childId) => coins(childId);

  @override
  void spendCoins(int childId, int points) => spend(childId, points);

  @override
  void notifyRole(String role, {required String title, required String body}) =>
      notify(role, title, body);
}

/// Реализация методов приёма оплаты и сверки поверх [MockPaymentStore].
/// Подмешивается в `MockEduRepository`, чтобы не раздувать монолитный файл.
mixin MockPaymentApi {
  MockPaymentStore get paymentStore;
  List<ParentChildSummary> get paymentChildren;
  int centerOfChild(ParentChildSummary child);

  MockPaymentStore get _store {
    paymentStore.ensureSeeded(paymentChildren, centerOf: centerOfChild);
    return paymentStore;
  }

  /// Долг ребёнка по всем начислениям (для сводки ученика).
  int paymentDebtOfChild(int childId) => _store
      .listCharges(childId: childId)
      .fold<int>(0, (sum, c) => sum + c.remainingDirams);

  /// Квитанции приёма оплаты, новые первыми.
  List<PaymentReceipt> paymentReceipts() {
    _store;
    return paymentStore.listReceipts();
  }

  Future<List<MonthlyCharge>> listMonthlyCharges({
    required int centerId,
    required String role,
    required String token,
  }) async {
    if (role == 'student') return _store.listCharges(childId: 101);
    return _store.listCharges();
  }

  Future<CenterPaymentSettings> loadPaymentSettings({
    required int centerId,
    required String token,
  }) async =>
      _store.settingsFor(centerId);

  Future<CardPayResult> payByCard({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required CardCheckout card,
    String? threeDsCode,
    required String token,
  }) async =>
      _store.payByCard(
        chargeId: chargeId,
        amountDirams: amountDirams,
        pointsToUse: pointsToUse,
        idempotencyKey: idempotencyKey,
        card: card,
        threeDsCode: threeDsCode,
      );

  Future<ChargePayment> submitTransferPayment({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required String txNo,
    required String cardLast4,
    required DateTime transferDate,
    bool hasScreenshot = false,
    required String token,
  }) async =>
      _store.submitTransfer(
        chargeId: chargeId,
        amountDirams: amountDirams,
        pointsToUse: pointsToUse,
        idempotencyKey: idempotencyKey,
        txNo: txNo,
        cardLast4: cardLast4,
        transferDate: transferDate,
        hasScreenshot: hasScreenshot,
      );

  Future<ChargePayment> requestCashPayment({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required String token,
  }) async =>
      _store.requestCash(
        chargeId: chargeId,
        amountDirams: amountDirams,
        pointsToUse: pointsToUse,
        idempotencyKey: idempotencyKey,
      );

  Future<ChargePayment> payChargeWithPoints({
    required int centerId,
    required int chargeId,
    required int pointsToUse,
    required String idempotencyKey,
    required String role,
    required String token,
  }) async =>
      _store.payWithPoints(
        chargeId: chargeId,
        pointsToUse: pointsToUse,
        idempotencyKey: idempotencyKey,
      );

  Future<List<ChargePayment>> listMyPayments({
    required int centerId,
    required String role,
    int? chargeId,
    required String token,
  }) async =>
      _store.listPayments(
        childId: role == 'student' ? 101 : null,
        chargeId: chargeId,
      );

  Future<ChargePayment> emulateCenterConfirmation({
    required int centerId,
    required int paymentId,
    required String token,
  }) async =>
      _store.emulateCenterConfirmation(paymentId);

  Future<List<ChargePayment>> listCenterPayments({
    required int centerId,
    PaymentStatus? status,
    required String token,
  }) async {
    _store;
    return [
      for (final p in paymentStore.listPayments(centerId: centerId))
        if (status == null || p.status == status) p,
    ];
  }

  Future<ChargePayment> recordCashPayment({
    required int centerId,
    required int paymentId,
    required String cashierName,
    required String shiftLabel,
    required String token,
  }) async {
    _requireCenter(centerId, paymentId);
    return _store.recordCash(paymentId,
        cashierName: cashierName, shiftLabel: shiftLabel);
  }

  Future<ChargePayment> reconcileCenterPayment({
    required int centerId,
    required int paymentId,
    bool selfConfirm = false,
    required String token,
  }) async {
    _requireCenter(centerId, paymentId);
    return _store.reconcile(paymentId, selfConfirm: selfConfirm);
  }

  Future<ChargePayment> rejectCenterPayment({
    required int centerId,
    required int paymentId,
    required String reason,
    required String token,
  }) async {
    _requireCenter(centerId, paymentId);
    return _store.reject(paymentId, reason: reason);
  }

  Future<ChargePayment> reverseCenterPayment({
    required int centerId,
    required int paymentId,
    required String reason,
    required String token,
  }) async {
    _requireCenter(centerId, paymentId);
    return _store.reverse(paymentId, reason: reason);
  }

  /// Центр видит только свои платежи (BR-022): чужой платёж «не найден».
  void _requireCenter(int centerId, int paymentId) {
    final p = _store.paymentById(paymentId);
    if (p.centerId != centerId) {
      throw const ApiException(
          code: 'NOT_FOUND', message: 'Платёж не найден', statusCode: 404);
    }
  }
}
