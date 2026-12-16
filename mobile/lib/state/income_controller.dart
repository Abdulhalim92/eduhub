import 'package:flutter/foundation.dart';

import '../core/salary/income_chart_data.dart';
import '../core/salary/income_filter.dart';
import '../data/models/auth_models.dart';
import 'app_state.dart';
import 'income_loader.dart';

/// Состояние вкладки «Доходы»: фильтр, загруженные данные, загрузка и ошибка.
///
/// Группа и схема применяются на клиенте к уже загруженным начислениям; запрос
/// уходит только при смене периода или центров. Ответы устаревших запросов
/// отбрасываются счётчиком; после [dispose] состояние не меняется.
class IncomeController extends ChangeNotifier {
  IncomeController(this.app, {DateTime Function()? clock, this.maxParallel = 4})
      : _clock = clock ?? DateTime.now {
    _filter = defaultFilter;
    _lastTenant = app.session?.tenantId;
    _lastAccruals = app.accruals.length;
    app.addListener(_onAppChanged);
  }

  final AppState app;
  final int maxParallel;
  final DateTime Function() _clock;

  late IncomeFilter _filter;
  IncomeData? _data;
  Object? _error;
  bool _loading = false;
  int _ticket = 0;
  bool _disposed = false;
  String? _dataSignature;
  int? _lastTenant;
  int _lastAccruals = 0;

  IncomeFilter get filter => _filter;
  IncomeData? get data => _data;
  Object? get error => _error;
  bool get loading => _loading;

  DateTime get now => _clock();

  /// Центры, где аккаунт работает преподавателем.
  List<Membership> get centers => app.centersForRole('teacher');

  bool get hasMultipleCenters => centers.length > 1;

  int get currentCenterId => app.session?.tenantId ?? 0;

  /// Умолчание: текущий месяц, текущий центр.
  IncomeFilter get defaultFilter => IncomeFilter.initial(now, currentCenterId);

  bool get isDefault => _filter == defaultFilter;

  /// Выбраны все центры преподавателя (и их больше одного).
  bool get allCentersSelected =>
      hasMultipleCenters &&
      centers.every((c) => _filter.centerIds.contains(c.tenantId));

  /// Загруженные данные относятся не к текущему периоду и центрам.
  bool get isStale => _data == null || _dataSignature != _signature(_filter);

  /// Группы выбранных центров для фильтра «Группа».
  List<IncomeGroupOption> get groupOptions => [
        for (final g in _data?.groups ?? const <IncomeGroupOption>[])
          if (_filter.centerIds.contains(g.centerId)) g,
      ];

  IncomeLoadRequest requestFor(IncomeFilter f) {
    final cur = YearMonth.of(now);
    final period = [
      for (final m in f.period.months)
        if (!(m > cur)) m,
    ];
    final end = chartWindowEnd(f.period, now);
    final window = [
      for (var i = 0; i < kIncomeMonthWindow; i++) end.plus(-i),
    ];
    final ids = f.centerIds.toList()..sort();
    return IncomeLoadRequest(
      centerIds: ids,
      periodMonths: period,
      extraMonths: [
        for (final m in window)
          if (!period.contains(m)) m,
      ],
    );
  }

  String _signature(IncomeFilter f) {
    final r = requestFor(f);
    return '${r.centerIds}|${r.periodMonths}|${r.extraMonths}';
  }

  /// Применяет новый фильтр; данные перезагружаются только при смене периода
  /// или центров.
  void apply(IncomeFilter next) {
    var f = next;
    if (f.groupId != null) {
      final stillThere = (_data?.groups ?? const <IncomeGroupOption>[])
          .any((g) => g.id == f.groupId && f.centerIds.contains(g.centerId));
      if (!stillThere) f = f.copyWith(clearGroup: true);
    }
    final reload = _signature(f) != _signature(_filter);
    _filter = f;
    if (reload) {
      load();
    } else {
      _notify();
    }
  }

  /// «Сбросить фильтры»: текущий месяц, текущий центр, все группы и схемы.
  void reset() => apply(defaultFilter);

  /// Загружает данные по текущему фильтру.
  Future<void> load() async {
    final ticket = ++_ticket;
    final f = _filter;
    _loading = true;
    _error = null;
    _notify();
    try {
      final data =
          await loadIncomeData(app, requestFor(f), maxParallel: maxParallel);
      if (_disposed || ticket != _ticket) return;
      _data = data;
      _dataSignature = _signature(f);
      // Группа могла пропасть из списка после перезагрузки.
      if (f.groupId != null && !data.groups.any((g) => g.id == f.groupId)) {
        _filter = _filter.copyWith(clearGroup: true);
      }
    } catch (e) {
      if (_disposed || ticket != _ticket) return;
      _error = e;
    } finally {
      if (!_disposed && ticket == _ticket) {
        _loading = false;
        _notify();
      }
    }
  }

  void _onAppChanged() {
    final tenant = app.session?.tenantId;
    final accruals = app.accruals.length;
    if (tenant == _lastTenant && accruals == _lastAccruals) return;
    final tenantChanged = tenant != _lastTenant;
    final old = _lastTenant;
    _lastTenant = tenant;
    _lastAccruals = accruals;
    if (tenantChanged && tenant != null) {
      // Выбран был «текущий центр»: следуем за переключением центра.
      if (_filter.centerIds.length == 1 && _filter.centerIds.contains(old)) {
        _filter = _filter.copyWith(centerIds: {tenant}, clearGroup: true);
      }
    }
    Future.microtask(() {
      if (!_disposed) load();
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    app.removeListener(_onAppChanged);
    super.dispose();
  }
}
