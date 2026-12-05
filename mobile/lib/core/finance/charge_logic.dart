import '../../data/models/billing_models.dart';

/// Чистая логика помесячных начислений (CTR-FIN-050, BR-028, BR-029). Без UI и без данных.

/// Минимальный платёж: 1 сомони.
const int kMinPaymentDirams = 100;

/// Разумный верхний предел одного платежа: 100 000 сомони.
const int kMaxPaymentDirams = 10000000;

/// Статус начисления: оплачен, просрочен (непогашенный остаток с 1-го числа следующего
/// месяца), частично оплачен или не оплачен. Просрочка важнее «частично»: часть уже внесена,
/// но остаток просрочен, и родителю важно именно это.
ChargeStatus chargeStatusOf({
  required int dueDirams,
  required int settledDirams,
  required bool overdue,
}) {
  final remaining = dueDirams - settledDirams;
  if (remaining <= 0) return ChargeStatus.paid;
  if (overdue) return ChargeStatus.overdue;
  if (settledDirams > 0) return ChargeStatus.partial;
  return ChargeStatus.unpaid;
}

/// Просрочен ли остаток за месяц [period] (`YYYY-MM`) на момент [now]:
/// с 1-го числа следующего месяца 00:00 (BR-029). Нечитаемый период не просрочен.
bool isPeriodOverdue(String period, int remainingDirams, DateTime now) {
  if (remainingDirams <= 0) return false;
  final parts = period.split('-');
  if (parts.length != 2) return false;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (y == null || m == null || m < 1 || m > 12) return false;
  final firstOfNext = DateTime(y, m + 1, 1);
  return !now.isBefore(firstOfNext);
}

/// Период `YYYY-MM` для даты.
String periodOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// Сдвиг периода на [delta] месяцев.
String shiftPeriod(String period, int delta) {
  final parts = period.split('-');
  final y = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  return periodOf(DateTime(y, m + delta, 1));
}

/// Лишний остаток по начислению: внесено больше суммы к оплате (BR-029).
int overpaymentOf({required int dueDirams, required int settledDirams}) =>
    settledDirams > dueDirams ? settledDirams - dueDirams : 0;

/// Самый большой платёж баллами: не больше остатка баланса и не больше долга (CTR-FIN-030).
int maxPointsFor({
  required int remainingDirams,
  required int coins,
  required int diramsPerPoint,
}) {
  if (diramsPerPoint <= 0 || remainingDirams <= 0 || coins <= 0) return 0;
  final byDebt = remainingDirams ~/ diramsPerPoint;
  return byDebt < coins ? byDebt : coins;
}

/// Причина, по которой сумму платежа нельзя принять, либо `null`.
enum AmountProblem { tooSmall, tooLarge }

AmountProblem? validateMoneyAmount(int dirams) {
  if (dirams < kMinPaymentDirams) return AmountProblem.tooSmall;
  if (dirams > kMaxPaymentDirams) return AmountProblem.tooLarge;
  return null;
}

/// Лишнее сверх остатка начисления для денежной части платежа (баллы долг не превышают).
int overpaymentForPayment({
  required int remainingDirams,
  required int pointsDirams,
  required int moneyDirams,
}) {
  final over = pointsDirams + moneyDirams - remainingDirams;
  return over > 0 ? over : 0;
}

/// Разбор суммы из поля ввода в дирамы без float: «120», «120,5», «120.50».
/// Возвращает `null` для пустого, нечислового ввода и более чем двух знаков после запятой.
int? parseMoneyInput(String raw) {
  final t = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final somoni = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return somoni * 100 + int.parse(frac.isEmpty ? '0' : frac);
}

/// Подпись месяца: «Декабрь 2026» на выбранном языке.
const _monthsRu = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
  'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
];
const _monthsTg = [
  'Январ', 'Феврал', 'Март', 'Апрел', 'Май', 'Июн',
  'Июл', 'Август', 'Сентябр', 'Октябр', 'Ноябр', 'Декабр',
];
const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String monthLabel(String period, String localeCode) {
  final parts = period.split('-');
  if (parts.length != 2) return period;
  final m = int.tryParse(parts[1]);
  if (m == null || m < 1 || m > 12) return period;
  final table = localeCode == 'tg'
      ? _monthsTg
      : localeCode == 'en'
          ? _monthsEn
          : _monthsRu;
  return '${table[m - 1]} ${parts[0]}';
}

/// Демонстрационный код кассира для начисления: родитель называет его в кассе, кассир
/// находит платёж. В режиме API код выдаёт сервер.
String demoCashCode(int chargeId) =>
    'K-${(chargeId * 7919 + 100003) % 900000 + 100000}';
