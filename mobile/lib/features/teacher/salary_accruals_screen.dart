import 'package:flutter/material.dart';

import '../../app/design/paginator.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/accrual_query.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'salary_accrual_filters_sheet.dart';
import 'salary_payslip_sheet.dart';

/// «Начисления за уроки»: фильтры, постраничная навигация (по 10, [Paginator]), итоги по всему
/// набору в закреплённой шапке, чипы активных фильтров, pull-to-refresh, пустое и ошибочное состояния.
/// Данные: [TeachingOverviewService.accrualsPage] (1 запрос на центр, страницы из кеша).
class SalaryAccrualsScreen extends StatefulWidget {
  const SalaryAccrualsScreen({
    super.key,
    required this.appState,
    this.pageSize = kPageSize,
    this.initialFilters = AccrualFilters.empty,
  });

  final AppState appState;
  final int pageSize;
  final AccrualFilters initialFilters;

  @override
  State<SalaryAccrualsScreen> createState() => _SalaryAccrualsScreenState();
}

class _SalaryAccrualsScreenState extends State<SalaryAccrualsScreen> {
  final _scroll = ScrollController();
  late AccrualFilters _filters = widget.initialFilters;
  final List<CenterAccrual> _items = [];
  int _total = 0;
  int _totalDirams = 0;
  int _page = 1;
  List<String> _courses = const [];
  List<String> _branches = const [];
  Map<int, Object> _failed = const {};
  bool _loading = true;
  bool _pageLoading = false;
  Object? _error;
  bool _pageFailed = false;
  int _wanted = 1;

  /// Номер запроса: ответ устаревшего запроса (после смены фильтра) отбрасывается.
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _loadPage(1);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Загружает страницу [page] по текущим фильтрам. Прежняя страница остаётся на экране,
  /// пока идёт запрос; при ошибке она же остаётся, а у пагинатора появляется «Повторить».
  Future<void> _loadPage(int page, {bool force = false}) async {
    final gen = ++_gen;
    _wanted = page;
    setState(() {
      _loading = _items.isEmpty;
      _pageLoading = _items.isNotEmpty;
      _error = null;
      _pageFailed = false;
    });
    try {
      var res = await widget.appState.teaching.accrualsPage(_filters,
          page: page, pageSize: widget.pageSize, force: force);
      if (!mounted || gen != _gen) return;
      final last = pageCount(res.total, widget.pageSize);
      if (res.items.isEmpty && res.total > 0 && page > last) {
        // Набор сократился (обновление данных): показываем последнюю страницу.
        res = await widget.appState.teaching
            .accrualsPage(_filters, page: last, pageSize: widget.pageSize);
        if (!mounted || gen != _gen) return;
      }
      setState(() {
        _items
          ..clear()
          ..addAll(res.items);
        _total = res.total;
        _totalDirams = res.totalDirams;
        _page = clampPage(page, pageCount(res.total, widget.pageSize));
        _courses = res.courses;
        _branches = res.branches;
        _failed = res.failedCenters;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          if (_items.isEmpty) {
            _error = e;
          } else {
            _pageFailed = true;
          }
        });
      }
    } finally {
      if (mounted && gen == _gen) {
        setState(() {
          _loading = false;
          _pageLoading = false;
        });
      }
    }
  }

  void _setFilters(AccrualFilters f) {
    _filters = f;
    _items.clear(); // новый набор: страница 1, без показа чужих строк
    _loadPage(1);
  }

  Future<void> _openFilters() async {
    final centers = widget.appState.teaching.teacherMemberships();
    final f = await showAccrualFiltersSheet(
      context,
      current: _filters,
      centers: centers,
      courses: _courses,
      branches: _branches,
    );
    if (f != null && f.key != _filters.key) _setFilters(f);
  }

  String _centerName(int id) {
    for (final m in widget.appState.teaching.teacherMemberships()) {
      if (m.tenantId == id) return m.tenantName;
    }
    return '#$id';
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    String money(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.accrualsTitle),
        actions: [
          IconButton(
            tooltip: s.filtersTitle,
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: _filters.activeCount > 0,
              label: Text('${_filters.activeCount}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _header(s, money),
          PageLoadingBar(active: _pageLoading),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadPage(_page, force: true),
              child: _body(s, money),
            ),
          ),
        ],
      ),
    );
  }

  /// Закреплённая шапка: итоги по всему отфильтрованному набору и чипы фильтров.
  Widget _header(AppStrings s, String Function(int) money) {
    final chips = <Widget>[
      if (_filters.hasPeriod)
        _chip(accrualPeriodLabel(s, _filters),
            () => _setFilters(_filters.copyWith(clearPeriod: true))),
      if (_filters.centerId != null)
        _chip(_centerName(_filters.centerId!),
            () => _setFilters(_filters.copyWith(clearCenter: true))),
      if (_filters.course != null)
        _chip(_filters.course!,
            () => _setFilters(_filters.copyWith(clearCourse: true))),
      if (_filters.branch != null)
        _chip(_filters.branch!,
            () => _setFilters(_filters.copyWith(clearBranch: true))),
      if (_filters.status != null)
        _chip(s.accStatusLabel(_filters.status!),
            () => _setFilters(_filters.copyWith(clearStatus: true))),
      if (_filters.scheme != null)
        _chip(s.accSchemeLabel(_filters.scheme!),
            () => _setFilters(_filters.copyWith(clearScheme: true))),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(bottom: BorderSide(color: context.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.accrualsTotalLabel,
                          style: TextStyle(
                              fontSize: 12, color: context.inkSubtle)),
                      Text(
                        _error != null && _items.isEmpty
                            ? '—'
                            : money(_totalDirams),
                        key: const Key('accrualsTotalDirams'),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                Text(
                  _error != null && _items.isEmpty
                      ? ''
                      : s.lessonsCount(_total),
                  key: const Key('accrualsTotalCount'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final c in chips)
                            Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: c),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _setFilters(AccrualFilters.empty),
                    child: Text(s.resetFilters),
                  ),
                ],
              ),
            ],
            if (_failed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  s.historyCentersFailed(_failed.length),
                  style:
                      TextStyle(fontSize: 12, color: context.dangerFg),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, VoidCallback onDelete) => InputChip(
        label: Text(label),
        onDeleted: onDelete,
        visualDensity: VisualDensity.compact,
      );

  Widget _body(AppStrings s, String Function(int) money) {
    // ListView даже в пустых состояниях: иначе pull-to-refresh не сработает.
    if (_loading && _items.isEmpty) {
      return ListView(children: const [
        Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ]);
    }
    if (_error != null && _items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(formatUserError(_error!, s),
              key: const Key('accrualsError'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.dangerFg)),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
                onPressed: () => _loadPage(_page, force: true),
                child: Text(s.retry)),
          ),
        ],
      );
    }
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          EmptyStateIllustration(
            title: s.accrualsEmpty,
            subtitle: s.accrualsEmptyHint,
          ),
          if (_filters.isActive)
            Center(
              child: TextButton(
                onPressed: () => _setFilters(AccrualFilters.empty),
                child: Text(s.resetFilters),
              ),
            ),
        ],
      );
    }
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _items.length + 1,
      itemBuilder: (context, i) {
        if (i == _items.length) return _paginator();
        return _tile(s, money, _items[i]);
      },
    );
  }

  Widget _paginator() => Paginator(
        page: _page,
        total: _total,
        pageSize: widget.pageSize,
        loading: _pageLoading,
        failed: _pageFailed,
        onRetry: () => _loadPage(_wanted),
        onPageChanged: _loadPage,
      );

  Widget _tile(AppStrings s, String Function(int) money, CenterAccrual row) {
    final a = row.accrual;
    final d = a.at;
    final date =
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
    final place = [
      // Название филиала уже может начинаться с названия центра: не дублируем.
      if (_multiCenter && !a.branch.startsWith(row.centerName)) row.centerName,
      if (a.branch.isNotEmpty) a.branch,
    ].join(' · ');
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Card(
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            title: Text(a.detail.isEmpty ? a.course : a.detail,
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '$date${place.isEmpty ? '' : ' · $place'}\n'
              '${s.accStatusLabel(a.status)} · ${s.accSchemeLabel(a.schemeType)}',
            ),
            isThreeLine: true,
            onTap: () => showPayslipSheet(context, a, s),
            trailing: Text(money(a.amountDirams),
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: context.accent,
                    fontFeatures: LiniyaType.tabular)),
          ),
        ));
  }

  bool get _multiCenter =>
      widget.appState.teaching.teacherMemberships().length > 1;
}
