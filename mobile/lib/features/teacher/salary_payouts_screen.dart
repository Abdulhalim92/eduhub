import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/income_filter.dart';
import '../../core/salary/payout_history.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../../state/income_loader.dart';
import 'income_choice_sheet.dart';
import 'payout_history_tile.dart';
import 'payout_method_screen.dart';
import 'salary_statement_blocks.dart';

export 'payout_method_text.dart';

/// «История выплат»: по строке на месяц (и центр) с «начислено → к выплате →
/// выплачено», способом получения и статусом; строка раскрывается в разбивку
/// месяца по схемам и кнопку «Открыть ведомость месяца». Фильтры: год, центр
/// (если их несколько), схема. Выплата за месяц — одна сумма: схема фильтрует
/// только начисления. Записи не удаляются и не правятся.
class SalaryPayoutsScreen extends StatefulWidget {
  const SalaryPayoutsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryPayoutsScreen> createState() => _SalaryPayoutsScreenState();
}

class _SalaryPayoutsScreenState extends State<SalaryPayoutsScreen> {
  late int _year = DateTime.now().year;
  late Set<int> _centers = {widget.appState.session?.tenantId ?? 0};
  IncomeScheme? _scheme;

  IncomeData? _data;
  Object? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_request;
    final now = DateTime.now();
    final lastMonth =
        _year < now.year ? 12 : (_year == now.year ? now.month : 0);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await loadIncomeData(
        widget.appState,
        IncomeLoadRequest(
          centerIds: _centers.toList(),
          periodMonths: [
            for (var m = 1; m <= lastMonth; m++) YearMonth(_year, m),
          ],
        ),
      );
      if (!mounted || ticket != _request) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  List<PayoutHistoryRow> _rows() {
    final d = _data;
    if (d == null) return const [];
    return buildPayoutHistory(
      year: _year,
      now: DateTime.now(),
      entries: d.entries,
      adjustments: d.adjustments,
      payoutsByCenter: d.payoutsByCenter,
      centerIds: _centers,
      scheme: _scheme,
      payoutsKnown: !d.payoutsUnavailable,
      termsByCenter: d.termsByCenter,
    );
  }

  Future<void> _pickYear(AppStrings s) async {
    final years = historyYearOptions(DateTime.now(), [
      for (final l in (_data?.payoutsByCenter.values ??
          const Iterable<List<SalaryPayout>>.empty()))
        ...l,
    ]);
    final picked = await showIncomeChoiceSheet<int>(
      context,
      title: s.incomePeriodKindName(IncomePeriodKind.year),
      selected: _year,
      equals: (a, b) => a == b,
      options: [
        for (final y in years)
          IncomeChoiceOption<int>(y, '$y', key: 'historyOption-year-$y'),
      ],
    );
    if (picked != null && picked.value != _year) {
      setState(() => _year = picked.value);
      _load();
    }
  }

  Future<void> _pickCenter(AppStrings s) async {
    final centers = widget.appState.centersForRole('teacher');
    final all = {for (final m in centers) m.tenantId};
    final picked = await showIncomeChoiceSheet<Set<int>>(
      context,
      title: s.incomeFilterCenterTitle,
      selected: _centers,
      equals: (a, b) => a.length == b.length && a.containsAll(b),
      options: [
        IncomeChoiceOption(all, s.allCentersLabel,
            key: 'historyOption-center-all'),
        for (final m in centers)
          IncomeChoiceOption({m.tenantId}, m.tenantName,
              key: 'historyOption-center-${m.tenantId}'),
      ],
    );
    if (picked != null) {
      setState(() => _centers = picked.value);
      _load();
    }
  }

  Future<void> _pickScheme(AppStrings s) async {
    final picked = await showIncomeChoiceSheet<IncomeScheme?>(
      context,
      title: s.incomeFilterSchemeTitle,
      selected: _scheme,
      equals: (a, b) => a == b,
      options: [
        IncomeChoiceOption<IncomeScheme?>(null, s.allSchemesLabel,
            key: 'historyOption-scheme-all'),
        for (final k in kIncomeFilterSchemes)
          IncomeChoiceOption<IncomeScheme?>(k, s.incomeSchemeFilterName(k),
              key: 'historyOption-scheme-${k.name}'),
      ],
    );
    if (picked != null) setState(() => _scheme = picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.salaryHistoryTitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _body(s)),
        ],
      ),
    );
  }

  Widget _filters(AppStrings s) {
    final centers = widget.appState.centersForRole('teacher');
    final allSelected = centers.length > 1 &&
        centers.every((m) => _centers.contains(m.tenantId));
    final centerLabel = allSelected
        ? s.allCentersLabel
        : centers
            .where((m) => _centers.contains(m.tenantId))
            .map((m) => m.tenantName)
            .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Одна строка без прокрутки: год держит ширину, центр и схема сжимаются.
        IncomeChipsRow(slots: [
          IncomeChipSlot(KeyedSubtree(
            key: const Key('historyChipYear'),
            child: LiniyaPillChip(
              label: '$_year',
              icon: Icons.calendar_month_outlined,
              selected: _year != DateTime.now().year,
              onTap: () => _pickYear(s),
            ),
          )),
          if (centers.length > 1)
            IncomeChipSlot(
              KeyedSubtree(
                key: const Key('historyChipCenter'),
                child: LiniyaPillChip(
                  label: centerLabel,
                  selected: !(_centers.length == 1 &&
                      _centers.contains(widget.appState.session?.tenantId)),
                  onTap: () => _pickCenter(s),
                ),
              ),
              weight: centerLabel.length,
            ),
          IncomeChipSlot(
            KeyedSubtree(
              key: const Key('historyChipScheme'),
              child: LiniyaPillChip(
                label: _scheme == null
                    ? s.allSchemesLabel
                    : s.incomeSchemeFilterName(_scheme!),
                selected: _scheme != null,
                onTap: () => _pickScheme(s),
              ),
            ),
            weight: (_scheme == null
                    ? s.allSchemesLabel
                    : s.incomeSchemeFilterName(_scheme!))
                .length,
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(s.historySchemeNote,
              key: const Key('historySchemeNote'),
              style: TextStyle(
                  fontSize: 12, height: 1.35, color: context.inkSubtle)),
        ),
      ],
    );
  }

  Widget _body(AppStrings s) {
    final data = _data;
    if (_loading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('payoutsError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error ?? '', s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    final rows = _rows();
    final multi = _centers.length > 1;
    final names = {
      for (final m in widget.appState.centersForRole('teacher'))
        m.tenantId: m.tenantName,
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _filters(s),
          const SizedBox(height: 8),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          StatementSectionHeading(title: s.centerPayouts),
          const SizedBox(height: 10),
          if (data.payoutsUnavailable)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiniyaRowCard(
                key: const Key('payoutsUnavailable'),
                title: s.payoutsUnavailable,
                leading: LiniyaIconBox(
                  icon: Icons.cloud_off_outlined,
                  background: context.altSurface,
                  foreground: context.inkSubtle,
                ),
              ),
            ),
          if (rows.isEmpty && !data.payoutsUnavailable)
            EmptyState(
              key: const Key('payoutsEmpty'),
              card: false,
              scene: EmptyScene.notebook,
              title: s.payoutsEmptyTitle,
              hint: s.payoutsEmptyHint,
            )
          else
            PaginatedSection<PayoutHistoryRow>(
              items: rows,
              resetKey: '$_year|$_scheme|${_centers.toList()..sort()}',
              itemBuilder: (context, row, _) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PayoutHistoryTile(
                  row: row,
                  appState: widget.appState,
                  centerName: multi ? names[row.centerId] : null,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(s.payoutsFootnote,
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: context.inkSubtle)),
          const SizedBox(height: 6),
          Text(s.statementImmutable,
              key: const Key('payoutsImmutable'),
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: context.inkSubtle)),
          const SizedBox(height: 12),
          LiniyaButton.secondary(
            key: const Key('payoutsOpenMethod'),
            label: s.payoutMethodsLink,
            expanded: true,
            onPressed: () => pushInTab<void>(
                context, (_) => PayoutMethodScreen(appState: widget.appState)),
          ),
        ],
      ),
    );
  }
}
