import '../../core/money/somoni_json.dart';

/// Схема расчёта зарплаты преподавателя (SchemeDTO в cashier/dto.go, CTR-PAY-010).
class SalaryScheme {
  const SalaryScheme({
    required this.id,
    required this.teacherId,
    this.groupId,
    this.groupName,
    required this.type,
    required this.rateDirams,
    required this.percent,
    required this.lessonPriceDirams,
  });

  final int id;
  final int teacherId;
  final int? groupId;
  final String? groupName;
  final String type; // fixed | perhead | revshare
  final int rateDirams;
  final int percent;
  final int lessonPriceDirams;

  factory SalaryScheme.fromJson(Map<String, dynamic> json) {
    return SalaryScheme(
      id: (json['id'] as num).toInt(),
      teacherId: (json['teacherId'] as num).toInt(),
      groupId: (json['groupId'] as num?)?.toInt(),
      type: (json['type'] ?? 'fixed').toString(),
      rateDirams: somoniToDirams(json['rate']),
      percent: (json['percent'] as num? ?? 0).toInt(),
      lessonPriceDirams: somoniToDirams(json['lessonPrice']),
    );
  }
}

/// Начисление зарплаты за проведённое занятие (AccrualDTO в cashier/dto.go).
class SalaryAccrual {
  const SalaryAccrual({
    required this.id,
    required this.teacherId,
    required this.lessonId,
    required this.amountDirams,
    required this.schemeType,
    required this.detail,
    required this.at,
    this.course = '',
    this.branch = '',
    this.status = accruedStatus,
    this.substitution = false,
  });

  static const accruedStatus = 'accrued'; // начислено
  static const postedStatus = 'posted'; // проведено (включено в выплату)
  static const pendingStatus = 'pending'; // ожидает подтверждения

  final int id;
  final int teacherId;
  final int lessonId;

  /// accrued | posted | pending. Бэкенд статус пока не отдаёт: по умолчанию `accrued`.
  final String status;

  /// Курс и филиал занятия для сводки «месяц → центр → курс → филиал».
  /// Бэкенд пока отдаёт только detail; пустая строка — «не указано».
  final String course;
  final String branch;

  /// Занятие проведено на замене: оплата по схеме заменяющего (CTR-PAY-020).
  final bool substitution;
  final int amountDirams;
  final String schemeType;
  final String detail;
  final DateTime at;

  factory SalaryAccrual.fromJson(Map<String, dynamic> json) {
    return SalaryAccrual(
      id: (json['id'] as num).toInt(),
      teacherId: (json['teacherId'] as num).toInt(),
      lessonId: (json['lessonId'] as num).toInt(),
      amountDirams: somoniToDirams(json['amount']),
      schemeType: (json['schemeType'] ?? '').toString(),
      detail: (json['detail'] ?? '').toString(),
      at: DateTime.parse(json['at'].toString()),
      course: (json['course'] ?? '').toString(),
      branch: (json['branch'] ?? '').toString(),
      status: (json['status'] ?? accruedStatus).toString(),
      substitution: json['substitution'] == true,
    );
  }
}

/// Канал выплаты зарплаты преподавателю.
enum PayoutChannel {
  card('card'),
  cashCenter('cash_center'),
  bankTransfer('bank_transfer');

  const PayoutChannel(this.apiValue);
  final String apiValue;

  static PayoutChannel fromApi(String raw) => PayoutChannel.values.firstWhere(
        (c) => c.apiValue == raw,
        orElse: () => PayoutChannel.cashCenter,
      );
}

/// Способ получения зарплаты, который задаёт сам преподаватель (локально, mock).
/// Центр по этим реквизитам выплачивает начисленное.
class TeacherPayoutMethod {
  const TeacherPayoutMethod({
    this.channel = PayoutChannel.cashCenter,
    this.requisites = '',
  });

  final PayoutChannel channel;

  /// Реквизиты канала: номер карты / счёт; для наличных в центре — пусто.
  final String requisites;

  bool get isSet =>
      channel != PayoutChannel.cashCenter || requisites.trim().isNotEmpty;

  /// Для card/bankTransfer реквизиты обязательны.
  bool get needsRequisites => channel != PayoutChannel.cashCenter;

  TeacherPayoutMethod copyWith({PayoutChannel? channel, String? requisites}) =>
      TeacherPayoutMethod(
        channel: channel ?? this.channel,
        requisites: requisites ?? this.requisites,
      );

  Map<String, dynamic> toJson() => {
        'channel': channel.apiValue,
        'requisites': requisites,
      };

  factory TeacherPayoutMethod.fromJson(Map<String, dynamic> json) =>
      TeacherPayoutMethod(
        channel: PayoutChannel.fromApi((json['channel'] ?? '').toString()),
        requisites: (json['requisites'] ?? '').toString(),
      );
}

/// Факт выплаты зарплаты за период (историю отдаёт центр; в моке — сид + демо).
class SalaryPayout {
  const SalaryPayout({
    required this.id,
    required this.periodLabel,
    required this.amountDirams,
    required this.channel,
    required this.requisites,
    required this.paidAt,
    this.centerId = 0,
  });

  final int id;

  /// Центр, который выплатил зарплату; 0 — неизвестен (старые данные).
  final int centerId;
  final String periodLabel;
  final int amountDirams;
  final PayoutChannel channel;
  final String requisites;
  final DateTime paidAt;

  factory SalaryPayout.fromJson(Map<String, dynamic> json) => SalaryPayout(
        id: (json['id'] as num).toInt(),
        periodLabel: (json['period'] ?? '').toString(),
        amountDirams: somoniToDirams(json['amount']),
        channel: PayoutChannel.fromApi((json['channel'] ?? '').toString()),
        requisites: (json['requisites'] ?? '').toString(),
        paidAt: DateTime.parse(json['paidAt'].toString()),
        centerId: (json['centerId'] as num? ?? 0).toInt(),
      );
}
