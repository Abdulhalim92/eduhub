import 'package:flutter/foundation.dart';

import '../core/error/api_error.dart';
import '../data/models/billing_models.dart';
import '../data/models/role_models.dart';
import '../data/repositories/edu_repository.dart';

/// Помесячные начисления, платежи и квитанции текущей роли (родитель или ученик) и операции
/// центра по сверке. Подставляет центр и токен сессии; состояние обновляется после каждой
/// операции. Методы без эндпоинта на сервере бросают `ApiException.notAvailable`.
class PaymentsService extends ChangeNotifier {
  PaymentsService({
    required EduRepository Function() repo,
    required String Function() token,
    required int Function() centerId,
    required String Function() role,
    required bool Function() isMock,
  })  : _repo = repo,
        _token = token,
        _centerId = centerId,
        _role = role,
        _isMock = isMock;

  final EduRepository Function() _repo;
  final String Function() _token;
  final int Function() _centerId;
  final String Function() _role;
  final bool Function() _isMock;

  /// Вызывается после успешной операции: экран может обновить баланс баллов и сводки роли.
  Future<void> Function()? afterPayment;

  Future<void> _after() async {
    await refresh();
    final hook = afterPayment;
    if (hook != null) {
      try {
        await hook();
      } catch (_) {
        // Сводка роли обновится при следующем открытии: платёж уже проведён.
      }
    }
  }

  List<MonthlyCharge> _charges = const [];
  List<ChargePayment> _payments = const [];
  List<PaymentReceipt> _receipts = const [];
  bool _loading = false;
  Object? _error;
  bool _loaded = false;

  List<MonthlyCharge> get charges => _charges;
  List<ChargePayment> get payments => _payments;
  List<PaymentReceipt> get receipts => _receipts;
  bool get loading => _loading;
  bool get loaded => _loaded;
  Object? get error => _error;

  /// Кнопка демонстрации «Эмулировать подтверждение центром» — только в mock-режиме.
  bool get canEmulateCenter => _isMock();

  /// Лишний остаток ученика по всем начислениям (BR-029).
  int get overpaymentTotal =>
      _charges.fold<int>(0, (sum, c) => sum + c.overpaymentDirams);

  /// Долг по открытым начислениям.
  int get remainingTotal =>
      _charges.fold<int>(0, (sum, c) => sum + c.remainingDirams);

  Future<void>? _inflight;

  /// Обновляет начисления, платежи и квитанции. Одновременные вызовы делят один запрос.
  /// Первое уведомление откладывается на микрозадачу: метод вызывают из `initState`,
  /// где синхронный `notifyListeners` ломает сборку виджетов.
  Future<void> refresh() => _inflight ??= _load().whenComplete(() => _inflight = null);

  Future<void> _load() async {
    _loading = true;
    _error = null;
    await null;
    notifyListeners();
    try {
      final role = _role();
      final results = await Future.wait([
        _repo().listMonthlyCharges(
            centerId: _centerId(), role: role, token: _token()),
        _repo().listMyPayments(centerId: _centerId(), role: role, token: _token()),
        // Чеки родителя: GET /me/children/:sid/finance; у ученика отдельного списка нет.
        if (role == 'parent')
          _repo().listParentReceipts(centerId: _centerId(), token: _token())
        else
          Future<List<PaymentReceipt>>.value(const []),
      ]);
      _charges = results[0] as List<MonthlyCharge>;
      _payments = results[1] as List<ChargePayment>;
      final receipts = List<PaymentReceipt>.from(results[2] as List<PaymentReceipt>)
        ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
      _receipts = receipts;
      _loaded = true;
    } catch (e) {
      _error = e;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  ChargePayment? paymentById(int id) {
    for (final p in _payments) {
      if (p.id == id) return p;
    }
    return null;
  }

  MonthlyCharge? chargeById(int id) {
    for (final c in _charges) {
      if (c.id == id) return c;
    }
    return null;
  }

  PaymentReceipt? receiptForPayment(ChargePayment p) {
    for (final r in _receipts) {
      if (r.paymentId == p.id || (p.receiptId != null && r.id == p.receiptId)) {
        return r;
      }
    }
    return null;
  }

  List<ChargePayment> paymentsForCharge(int chargeId) =>
      [for (final p in _payments) if (p.chargeId == chargeId) p];

  /// Настройки центра, которому принадлежит начисление.
  Future<CenterPaymentSettings> settingsFor(MonthlyCharge charge) =>
      _repo().loadPaymentSettings(
          centerId: charge.centerId == 0 ? _centerId() : charge.centerId,
          token: _token());

  int _center(MonthlyCharge c) => c.centerId == 0 ? _centerId() : c.centerId;

  Future<CardPayResult> payByCard(
    MonthlyCharge charge, {
    required int amountDirams,
    required int points,
    required String idempotencyKey,
    required CardCheckout card,
    String? threeDsCode,
  }) async {
    final r = await _repo().payByCard(
      centerId: _center(charge),
      chargeId: charge.id,
      amountDirams: amountDirams,
      pointsToUse: points,
      idempotencyKey: idempotencyKey,
      card: card,
      threeDsCode: threeDsCode,
      token: _token(),
    );
    if (r.outcome == CardOutcome.success) await _after();
    return r;
  }

  Future<ChargePayment> submitTransfer(
    MonthlyCharge charge, {
    required int amountDirams,
    required int points,
    required String idempotencyKey,
    required String txNo,
    required String cardLast4,
    required DateTime transferDate,
    bool hasScreenshot = false,
  }) async {
    final p = await _repo().submitTransferPayment(
      centerId: _center(charge),
      chargeId: charge.id,
      amountDirams: amountDirams,
      pointsToUse: points,
      idempotencyKey: idempotencyKey,
      txNo: txNo,
      cardLast4: cardLast4,
      transferDate: transferDate,
      hasScreenshot: hasScreenshot,
      token: _token(),
    );
    await _after();
    return p;
  }

  Future<ChargePayment> requestCash(
    MonthlyCharge charge, {
    required int amountDirams,
    required int points,
    required String idempotencyKey,
  }) async {
    final p = await _repo().requestCashPayment(
      centerId: _center(charge),
      chargeId: charge.id,
      amountDirams: amountDirams,
      pointsToUse: points,
      idempotencyKey: idempotencyKey,
      token: _token(),
    );
    await _after();
    return p;
  }

  Future<ChargePayment> payWithPoints(
    MonthlyCharge charge, {
    required int points,
    required String idempotencyKey,
  }) async {
    final p = await _repo().payChargeWithPoints(
      centerId: _center(charge),
      chargeId: charge.id,
      pointsToUse: points,
      idempotencyKey: idempotencyKey,
      role: _role(),
      token: _token(),
    );
    await _after();
    return p;
  }

  /// Демо: имитирует подтверждение платежа центром и обновляет данные.
  Future<ChargePayment> emulateCenterConfirmation(ChargePayment p) async {
    if (!_isMock()) throw ApiException.notAvailable('демо-подтверждение');
    final done = await _repo().emulateCenterConfirmation(
        centerId: p.centerId, paymentId: p.id, token: _token());
    await _after();
    return done;
  }

  // --- Центр: сверка ---

  Future<List<ChargePayment>> centerPayments({PaymentStatus? status}) =>
      _repo().listCenterPayments(
          centerId: _centerId(), status: status, token: _token());

  Future<ChargePayment> recordCash(int paymentId,
          {required String cashier, required String shift}) =>
      _repo().recordCashPayment(
          centerId: _centerId(),
          paymentId: paymentId,
          cashierName: cashier,
          shiftLabel: shift,
          token: _token());

  Future<ChargePayment> reconcile(int paymentId, {bool selfConfirm = false}) =>
      _repo().reconcileCenterPayment(
          centerId: _centerId(),
          paymentId: paymentId,
          selfConfirm: selfConfirm,
          token: _token());

  Future<ChargePayment> reject(int paymentId, String reason) =>
      _repo().rejectCenterPayment(
          centerId: _centerId(),
          paymentId: paymentId,
          reason: reason,
          token: _token());

  Future<ChargePayment> reverse(int paymentId, String reason) =>
      _repo().reverseCenterPayment(
          centerId: _centerId(),
          paymentId: paymentId,
          reason: reason,
          token: _token());
}
