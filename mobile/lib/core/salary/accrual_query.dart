import '../../data/models/salary_models.dart';

/// Начисление с центром: сервер не возвращает центр в строке, он известен из запроса.
class CenterAccrual {
  const CenterAccrual({
    required this.centerId,
    required this.centerName,
    required this.accrual,
  });

  final int centerId;
  final String centerName;
  final SalaryAccrual accrual;
}

/// Фильтры списка начислений. `null` — «без ограничения».
class AccrualFilters {
  const AccrualFilters({
    this.from,
    this.to,
    this.centerId,
    this.course,
    this.branch,
    this.status,
    this.scheme,
  });

  /// Период включительно (учитывается дата без времени).
  final DateTime? from;
  final DateTime? to;
  final int? centerId;
  final String? course;
  final String? branch;

  /// accrued | posted | pending.
  final String? status;

  /// fixed | perhead | revshare.
  final String? scheme;

  static const empty = AccrualFilters();

  bool get hasPeriod => from != null || to != null;

  /// Число включённых фильтров (период считается за один).
  int get activeCount =>
      (hasPeriod ? 1 : 0) +
      [centerId, course, branch, status, scheme].where((e) => e != null).length;

  bool get isActive => activeCount > 0;

  /// [clear*] нужны, потому что `null` в аргументе означает «не менять».
  AccrualFilters copyWith({
    DateTime? from,
    DateTime? to,
    bool clearPeriod = false,
    int? centerId,
    bool clearCenter = false,
    String? course,
    bool clearCourse = false,
    String? branch,
    bool clearBranch = false,
    String? status,
    bool clearStatus = false,
    String? scheme,
    bool clearScheme = false,
  }) =>
      AccrualFilters(
        from: clearPeriod ? null : (from ?? this.from),
        to: clearPeriod ? null : (to ?? this.to),
        centerId: clearCenter ? null : (centerId ?? this.centerId),
        course: clearCourse ? null : (course ?? this.course),
        branch: clearBranch ? null : (branch ?? this.branch),
        status: clearStatus ? null : (status ?? this.status),
        scheme: clearScheme ? null : (scheme ?? this.scheme),
      );

  /// Ключ для кеша и сравнения.
  String get key =>
      '${_d(from)}|${_d(to)}|$centerId|$course|$branch|$status|$scheme';

  static String _d(DateTime? d) => d == null
      ? ''
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool matches(CenterAccrual row) {
    final a = row.accrual;
    if (centerId != null && row.centerId != centerId) return false;
    if (course != null && a.course != course) return false;
    if (branch != null && a.branch != branch) return false;
    if (status != null && a.status != status) return false;
    if (scheme != null && a.schemeType != scheme) return false;
    final day = DateTime(a.at.year, a.at.month, a.at.day);
    if (from != null &&
        day.isBefore(DateTime(from!.year, from!.month, from!.day))) {
      return false;
    }
    if (to != null && day.isAfter(DateTime(to!.year, to!.month, to!.day))) {
      return false;
    }
    return true;
  }
}

/// Страница начислений. [total] и [totalDirams] — по ВСЕМУ отфильтрованному набору,
/// а не по странице: шапка со суммой не «прыгает» при подгрузке.
class AccrualPage {
  const AccrualPage({
    required this.items,
    required this.total,
    required this.totalDirams,
    required this.page,
    required this.pageSize,
    this.courses = const [],
    this.branches = const [],
    this.failedCenters = const {},
  });

  final List<CenterAccrual> items;
  final int total;
  final int totalDirams;
  final int page;
  final int pageSize;

  /// Курсы и филиалы набора до применения фильтров курса/филиала (для выбора в фильтре).
  final List<String> courses;
  final List<String> branches;

  /// Центры, которые не удалось загрузить (итоги неполные).
  final Map<int, Object> failedCenters;

  bool get hasMore => page * pageSize < total;

  AccrualPage withFailed(Map<int, Object> failed) => AccrualPage(
        items: items,
        total: total,
        totalDirams: totalDirams,
        page: page,
        pageSize: pageSize,
        courses: courses,
        branches: branches,
        failedCenters: failed,
      );
}

/// Фильтрует, сортирует (новые первыми, затем по id) и режет на страницы (с 1).
/// Все суммы — целые дирамы. [rows] не изменяется.
AccrualPage queryAccruals(
  List<CenterAccrual> rows,
  AccrualFilters filters, {
  int page = 1,
  int pageSize = 15,
}) {
  assert(page >= 1 && pageSize >= 1);
  final p = page < 1 ? 1 : page;
  final size = pageSize < 1 ? 1 : pageSize;

  // Варианты для выпадающих списков: набор без фильтров курса/филиала.
  final base = filters.copyWith(clearCourse: true, clearBranch: true);
  final scope = rows.where(base.matches).toList();
  final courses = <String>{
    for (final r in scope)
      if (r.accrual.course.isNotEmpty) r.accrual.course,
  }.toList()
    ..sort();
  final branches = <String>{
    for (final r in scope)
      if (r.accrual.branch.isNotEmpty) r.accrual.branch,
  }.toList()
    ..sort();

  final filtered = rows.where(filters.matches).toList()
    ..sort((a, b) {
      // Полный порядок: id начислений уникальны только внутри центра, поэтому
      // без centerId строки разных центров с одинаковыми датой и id менялись бы
      // местами между запросами и дублировались на стыке страниц.
      final c = b.accrual.at.compareTo(a.accrual.at);
      if (c != 0) return c;
      final byCenter = a.centerId.compareTo(b.centerId);
      return byCenter != 0 ? byCenter : b.accrual.id.compareTo(a.accrual.id);
    });
  var sum = 0;
  for (final r in filtered) {
    sum += r.accrual.amountDirams;
  }
  final start = (p - 1) * size;
  final items = start >= filtered.length
      ? <CenterAccrual>[]
      : filtered.sublist(
          start, start + size > filtered.length ? filtered.length : start + size);
  return AccrualPage(
    items: items,
    total: filtered.length,
    totalDirams: sum,
    page: p,
    pageSize: size,
    courses: courses,
    branches: branches,
  );
}
