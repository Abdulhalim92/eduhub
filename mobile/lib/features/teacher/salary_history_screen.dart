import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/salary_calc.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../../state/teaching_overview.dart';

/// «История»: 6 последних месяцев. Итоги по месяцам (диаграмма), выбор месяца и разбор
/// центр → курс → филиал. Данные: 1 запрос начислений на центр за весь диапазон, агрегация на клиенте.
/// Преподаватель видит только свои начисления (BR-022).
class SalaryHistoryScreen extends StatefulWidget {
  const SalaryHistoryScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryHistoryScreen> createState() => _SalaryHistoryScreenState();
}

class _SalaryHistoryScreenState extends State<SalaryHistoryScreen> {
  SalaryHistoryResult? _data;
  Object? _error;
  bool _loading = true;
  String? _selected; // MonthTotal.key

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.appState.teaching.salaryHistory(force: force);
      if (!mounted) return;
      setState(() {
        _data = r;
        _selected ??= r.months.isEmpty ? null : r.months.first.key;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final data = _data;
    return Scaffold(
      appBar: AppBar(title: Text(s.salaryHistoryTitle)),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading && data == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && data == null)
              Column(
                children: [
                  Text(formatUserError(_error!, s),
                      style: const TextStyle(color: LiniyaColors.red700)),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
              )
            else if (data != null)
              ..._content(s, data),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(AppStrings s, SalaryHistoryResult data) {
    final months = data.months;
    final chartMonths = months.reversed.toList();
    final selected = months.where((m) => m.key == _selected);
    final month = selected.isEmpty ? null : selected.first;
    return [
      if (data.failedCenters.isNotEmpty)
        Card(
          color: LiniyaColors.red50,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              s.historyCentersFailed(data.failedCenters.length),
              style: const TextStyle(color: LiniyaColors.red700),
            ),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: SalaryBarChart(
            values: [for (final m in chartMonths) m.totalDirams],
            labels: [for (final m in chartMonths) s.monthShort(m.month)],
          ),
        ),
      ),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final m in months) ...[
              ChoiceChip(
                label: Text('${s.monthShort(m.month)} ${m.year % 100}'),
                selected: _selected == m.key,
                onSelected: (_) => setState(() => _selected = m.key),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (month != null) ..._monthDetails(s, month),
    ];
  }

  List<Widget> _monthDetails(AppStrings s, MonthTotal month) {
    String money(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    return [
      Card(
        child: ListTile(
          title: Text('${s.monthLong(month.month)} ${month.year}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(s.lessonsCount(month.lessons)),
          trailing: Text(money(month.totalDirams),
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ),
      if (month.centers.isEmpty)
        EmptyStateIllustration(
          title: s.historyEmptyMonth,
          subtitle: s.historyEmptyMonthHint,
        )
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(s.historyBreakdownHint,
              style: const TextStyle(color: LiniyaColors.slate500)),
        ),
        for (final c in month.centers)
          Card(
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(c.centerName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.lessonsCount(c.lessons)),
              trailing: Text(money(c.totalDirams),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final co in c.courses) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            co.course.isEmpty ? s.courseNotSpecified : co.course,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(money(co.totalDirams)),
                    ],
                  ),
                  for (final b in co.branches)
                    Padding(
                      padding: const EdgeInsets.only(left: 14, top: 2),
                      child: Row(
                        children: [
                          const Icon(Icons.place_outlined,
                              size: 14, color: LiniyaColors.slate500),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${b.branch.isEmpty ? s.branchNotSpecified : b.branch} · ${s.lessonsCount(b.lessons)}',
                              style: const TextStyle(
                                  fontSize: 12, color: LiniyaColors.slate500),
                            ),
                          ),
                          Text(money(b.totalDirams),
                              style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
      ],
    ];
  }
}
