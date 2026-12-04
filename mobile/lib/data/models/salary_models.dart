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
      rateDirams: (json['rate'] as num? ?? 0).toInt(),
      percent: (json['percent'] as num? ?? 0).toInt(),
      lessonPriceDirams: (json['lessonPrice'] as num? ?? 0).toInt(),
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
  final int amountDirams;
  final String schemeType;
  final String detail;
  final DateTime at;

  factory SalaryAccrual.fromJson(Map<String, dynamic> json) {
    return SalaryAccrual(
      id: (json['id'] as num).toInt(),
      teacherId: (json['teacherId'] as num).toInt(),
      lessonId: (json['lessonId'] as num).toInt(),
      amountDirams: (json['amount'] as num? ?? 0).toInt(),
      schemeType: (json['schemeType'] ?? '').toString(),
      detail: (json['detail'] ?? '').toString(),
      at: DateTime.parse(json['at'].toString()),
      course: (json['course'] ?? '').toString(),
      branch: (json['branch'] ?? '').toString(),
      status: (json['status'] ?? accruedStatus).toString(),
    );
  }
}
