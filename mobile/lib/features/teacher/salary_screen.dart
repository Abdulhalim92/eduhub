import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/components.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/money/dirams.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'salary_insights_links.dart';
import 'salary_payout_section.dart';

/// Вкладка «Зарплата»: аналитика начислений, график, фильтр периода, схемы расчёта и детальные расчётные листы (CTR-PAY-010, CTR-PAY-030).
class SalaryScreen extends StatefulWidget {
  const SalaryScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends State<SalaryScreen> {
  String _periodFilter = 'all'; // all | 7d | 30d | this_month | prev_month

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final schemes = widget.appState.schemes;
    final allAccruals = widget.appState.accruals;

    final now = DateTime.now();
    final prevMonthDate = DateTime(now.year, now.month - 1, 1);
    final filtered = allAccruals.where((a) {
      if (_periodFilter == '7d') {
        return a.at.isAfter(now.subtract(const Duration(days: 7)));
      }
      if (_periodFilter == '30d') {
        return a.at.isAfter(now.subtract(const Duration(days: 30)));
      }
      if (_periodFilter == 'this_month') {
        return a.at.year == now.year && a.at.month == now.month;
      }
      if (_periodFilter == 'prev_month') {
        return a.at.year == prevMonthDate.year &&
            a.at.month == prevMonthDate.month;
      }
      return true;
    }).toList();

    // Итоги и график считаются по всему отфильтрованному набору.
    final totalDirams = filtered.fold<int>(0, (sum, a) => sum + a.amountDirams);
    final avgPerLesson =
        filtered.isEmpty ? 0 : (totalDirams ~/ filtered.length);

    final chartItems = filtered.take(6).toList().reversed.toList();
    final chartValues = chartItems.map((a) => a.amountDirams).toList();
    final chartLabels = chartItems
        .map((a) =>
            '${a.at.day.toString().padLeft(2, '0')}.${a.at.month.toString().padLeft(2, '0')}')
        .toList();

    return RefreshIndicator(
      onRefresh: widget.appState.refreshTeacherWorkspace,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SalaryInsightsLinks(appState: widget.appState),
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.totalEarned,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.inkSubtle,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: context.infoBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        switch (_periodFilter) {
                          '7d' => '7 дней',
                          '30d' => '30 дней',
                          'this_month' => 'Этот месяц',
                          'prev_month' => 'Прошлый месяц',
                          _ => 'За всё время',
                        },
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: context.infoFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  Dirams.format(totalDirams, currencyLabel: s.somoniShort),
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                    fontFeatures: LiniyaType.tabular,
                  ),
                ),
                const SizedBox(height: 14),
                LiniyaKpiStrip(
                  cells: [
                    LiniyaKpiCell(
                      value: '${filtered.length}',
                      label: 'Проведено уроков',
                    ),
                    LiniyaKpiCell(
                      value: Dirams.format(
                        avgPerLesson,
                        currencyLabel: s.somoniShort,
                      ),
                      label: 'Среднее за урок',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _periodChip('За всё время', 'all'),
                const SizedBox(width: 8),
                _periodChip('За 7 дней', '7d'),
                const SizedBox(width: 8),
                _periodChip('За 30 дней', '30d'),
                const SizedBox(width: 8),
                _periodChip('Этот месяц', 'this_month'),
                const SizedBox(width: 8),
                _periodChip('Прошлый месяц', 'prev_month'),
              ],
            ),
          ),
          Builder(builder: (_) {
            final plannedCount =
                widget.appState.slots.where((sl) => !sl.isConducted).length;
            final avgRate = avgPerLesson > 0
                ? avgPerLesson
                : (schemes.isNotEmpty ? schemes.first.rateDirams : 12000);
            final projectedAdd = plannedCount * avgRate;
            final thisMonthDirams = allAccruals
                .where((a) => a.at.year == now.year && a.at.month == now.month)
                .fold<int>(0, (sum, a) => sum + a.amountDirams);
            final projectedTotal = thisMonthDirams + projectedAdd;
            if (plannedCount == 0 && thisMonthDirams == 0) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      AnimatedProgressRing(
                        progress: projectedTotal > 0
                            ? (thisMonthDirams / projectedTotal).clamp(0.05, 1.0)
                            : 0.0,
                        centerText: projectedTotal > 0
                            ? '${((thisMonthDirams / projectedTotal) * 100).round()}%'
                            : '0%',
                        size: 56,
                        strokeWidth: 5.5,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tr3(
                                'Прогноз на конец периода',
                                'Пешгӯии даромади давра',
                                'Projected period payout',
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.inkSubtle,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Dirams.format(
                                projectedTotal,
                                currencyLabel: s.somoniShort,
                              ),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: context.successFg,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'В плане ещё $plannedCount ур. (~+${Dirams.format(projectedAdd, currencyLabel: s.somoniShort)})',
                              style: TextStyle(
                                fontSize: 11,
                                color: context.inkSubtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          SalaryPayoutSection(appState: widget.appState),
          if (chartValues.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Динамика начислений по урокам',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SalaryBarChart(
                      values: chartValues,
                      labels: chartLabels,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _periodChip(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    final selected = _periodFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? cs.onPrimary : cs.onSurface,
        ),
      ),
      selected: selected,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      showCheckmark: false,
      onSelected: (_) => setState(() {
        _periodFilter = value;
      }),
    );
  }
}
