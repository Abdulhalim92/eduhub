import '../core/error/api_error.dart';
import '../core/salary/salary_calc.dart';
import '../core/salary/salary_statement.dart';
import '../data/models/salary_models.dart';
import '../data/models/salary_statement_models.dart';
import 'app_state.dart';

/// Ведомость за месяц вместе с признаками «в режиме API данных нет».
class SalaryStatementData {
  const SalaryStatementData({
    required this.statement,
    required this.payouts,
    this.adjustmentsUnavailable = false,
    this.payoutsUnavailable = false,
  });

  final SalaryStatement statement;

  /// Выплаты центра за этот месяц (последняя первой).
  final List<SalaryPayout> payouts;

  /// Сервер не отдаёт ручные записи центра (режим API).
  final bool adjustmentsUnavailable;

  /// Сервер не отдаёт выплаты (режим API): статус остаётся «ожидает».
  final bool payoutsUnavailable;
}

bool _isNA(Object e) => e is ApiException && e.isNotAvailable;

/// Загружает ведомость текущего центра за [year]-[month].
/// Начисления обязательны (ошибка пробрасывается); ручные записи, выплаты и
/// ставки — дополнения: их отсутствие не ломает экран.
Future<SalaryStatementData> loadSalaryStatement(
  AppState app, {
  required int year,
  required int month,
  int? centerId,
}) async {
  final accruals =
      await app.listSalaryAccrualsForMonth(year, month, centerId: centerId);

  var adjUnavailable = false;
  var adjustments = const <SalaryAdjustment>[];
  try {
    adjustments =
        await app.listSalaryAdjustments(year, month, centerId: centerId);
  } catch (e) {
    if (!_isNA(e)) rethrow;
    adjUnavailable = true;
  }

  var payoutsUnavailable = false;
  var payouts = const <SalaryPayout>[];
  try {
    payouts = await app.listTeacherPayouts(centerId: centerId);
  } catch (e) {
    if (!_isNA(e)) rethrow;
    payoutsUnavailable = true;
  }

  RateTerms? Function(SalaryAccrual) termsOf = (_) => null;
  final termsCenter = centerId ?? app.session?.tenantId;
  if (termsCenter != null) {
    try {
      final cards = await app.teaching.rateCardsOf(termsCenter);
      final groups = await app.teaching.groupsOf(termsCenter);
      final idByName = {for (final g in groups) g.name: g.id};
      termsOf = (a) => resolveRate(
            cards,
            centerId: termsCenter,
            course: a.course,
            branch: a.branch,
            groupId: idByName[accrualGroupName(a)],
          );
    } catch (_) {
      // Ставки — подсказка для подписи «N × ставка»; без них показываем число занятий.
    }
  }

  final statement = buildSalaryStatement(
    year: year,
    month: month,
    accruals: accruals,
    adjustments: adjustments,
    payouts: payouts,
    termsOf: termsOf,
  );
  return SalaryStatementData(
    statement: statement,
    payouts: statement.payout.payouts,
    adjustmentsUnavailable: adjUnavailable,
    payoutsUnavailable: payoutsUnavailable,
  );
}
