/// Модель ведомости преподавателя за месяц (CTR-PAY-030).
/// Деньги — только целые дирамы.
library;

import '../../core/money/somoni_json.dart';
import '../../core/salary/payout_status.dart';

/// Вид ручной записи центра в ведомости: премия, аванс или штраф (всегда с причиной).
enum AdjustmentKind {
  bonus('bonus'),
  advance('advance'),
  penalty('penalty');

  const AdjustmentKind(this.apiValue);
  final String apiValue;

  static AdjustmentKind fromApi(String raw) => AdjustmentKind.values.firstWhere(
        (k) => k.apiValue == raw,
        orElse: () => AdjustmentKind.bonus,
      );
}

/// Ручная запись центра (премия, аванс, штраф). Сумма хранится положительной,
/// знак в ведомости определяет [kind]. Записи не удаляются и не правятся:
/// отмена возможна только сторно с причиной (money.md).
class SalaryAdjustment {
  const SalaryAdjustment({
    required this.id,
    required this.kind,
    required this.amountDirams,
    required this.reason,
    required this.date,
    this.centerId = 0,
  });

  final int id;
  final int centerId;
  final AdjustmentKind kind;

  /// Всегда неотрицательная; знак задаёт [kind].
  final int amountDirams;

  /// Обязательная причина записи.
  final String reason;
  final DateTime date;

  /// Вклад записи в итог: премия плюс, аванс и штраф минус.
  int get signedDirams =>
      kind == AdjustmentKind.bonus ? amountDirams : -amountDirams;

  factory SalaryAdjustment.fromJson(Map<String, dynamic> json) =>
      SalaryAdjustment(
        id: (json['id'] as num).toInt(),
        centerId: (json['centerId'] as num? ?? 0).toInt(),
        kind: AdjustmentKind.fromApi((json['kind'] ?? '').toString()),
        amountDirams: somoniToDirams(json['amount']).abs(),
        reason: (json['reason'] ?? '').toString(),
        date: DateTime.parse(json['date'].toString()),
      );
}

/// Строка «Начислено по схемам»: одна группа, одна схема (CTR-PAY-010).
class SchemeLine {
  const SchemeLine({
    required this.schemeType,
    required this.groupName,
    required this.course,
    required this.lessons,
    required this.amountDirams,
    this.substitutions = 0,
    this.unitDirams,
    this.visits,
    this.percent,
  });

  /// fixed | perhead | revshare (прочее — в конце списка).
  final String schemeType;
  final String groupName;
  final String course;

  /// Сколько проведённых занятий вошло в строку.
  final int lessons;
  final int amountDirams;

  /// Из них замен: оплата идёт по схеме заменяющего (CTR-PAY-020).
  final int substitutions;

  /// fixed: ставка за урок (если у всех занятий одинакова); perhead: ставка за ученика.
  final int? unitDirams;

  /// perhead: сколько посещений оплачено (сумма / ставка), если делится нацело.
  final int? visits;

  /// revshare: процент от базового прайса.
  final int? percent;
}

/// Состояние ведомости месяца для плашки статуса.
/// * [empty] — нет ни начислений, ни ручных записей;
/// * [overdrawn] — удержано (аванс, штрафы) больше начисленного: к выплате 0,
///   остаток долга перед центром;
/// * [settled] — записи есть, но итог ровно ноль: выплачивать нечего;
/// * [awaiting] / [partial] / [paid] — по фактам выплат центра.
enum StatementState { empty, overdrawn, settled, awaiting, partial, paid }

/// Ведомость за месяц: начислено по схемам, ручные записи и итог к выплате.
class SalaryStatement {
  const SalaryStatement({
    required this.year,
    required this.month,
    required this.lines,
    required this.adjustments,
    required this.accruedDirams,
    required this.bonusDirams,
    required this.advanceDirams,
    required this.penaltyDirams,
    required this.netDirams,
    required this.payout,
    required this.lessons,
  });

  final int year;
  final int month;
  final List<SchemeLine> lines;
  final List<SalaryAdjustment> adjustments;

  /// Итоги по блокам (все неотрицательные).
  final int accruedDirams;
  final int bonusDirams;
  final int advanceDirams;
  final int penaltyDirams;

  /// Начислено + премии − аванс − штрафы (может быть меньше нуля, если аванс больше начисленного).
  final int netDirams;

  /// Число проведённых занятий в ведомости.
  final int lessons;

  /// Состояние выплаты за месяц по фактам выплат центра.
  final MonthPayout payout;

  /// К выплате: итог, но не меньше нуля.
  int get payableDirams => netDirams > 0 ? netDirams : 0;

  /// Нет ни начислений, ни ручных записей.
  bool get isEmpty => lines.isEmpty && adjustments.isEmpty;

  /// На сколько удержано больше начисленного (остаток долга перед центром); иначе 0.
  int get overdrawnDirams => netDirams < 0 ? -netDirams : 0;

  /// Состояние для плашки. Факт выплаты важнее расчёта; «Начислений нет» — только
  /// когда пусты и начисления, и записи центра.
  StatementState get state {
    switch (payout.state) {
      case PayoutState.paid:
        if (payout.paid > 0) return StatementState.paid;
      case PayoutState.partial:
        return StatementState.partial;
      case PayoutState.awaiting:
      case PayoutState.none:
        break;
    }
    if (isEmpty) return StatementState.empty;
    if (netDirams < 0) return StatementState.overdrawn;
    if (netDirams == 0) return StatementState.settled;
    return StatementState.awaiting;
  }
}
