import '../../core/net/network_error.dart';
import '../../data/models/billing_models.dart';

/// Черновик платежа между шагами мастера оплаты. Один ключ идемпотентности на попытку:
/// повторное нажатие или повтор запроса не создают второй платёж (CTR-FIN-020).
class PaymentDraft {
  PaymentDraft({
    required this.charge,
    required this.settings,
    required this.moneyDirams,
    required this.points,
  }) : _key = generateUuid();

  final MonthlyCharge charge;
  final CenterPaymentSettings settings;

  /// Денежная часть платежа (может быть больше остатка: переплата, BR-029).
  final int moneyDirams;
  final int points;
  String _key;

  String get idempotencyKey => _key;

  /// Новая попытка (после отказа банка): прежний ключ закрыт.
  void renewKey() => _key = generateUuid();

  int get pointsDirams => points * settings.diramsPerPoint;
  int get totalDirams => moneyDirams + pointsDirams;
}
