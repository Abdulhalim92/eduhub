import 'package:flutter/material.dart';

import '../../../app/design/design.dart';
import '../../../app/theme.dart';
import '../../../core/salary/income_chart_data.dart';
import '../../../core/salary/income_filter.dart';
import '../../../l10n/app_strings.dart';
import '../../../l10n/teacher_income_strings.dart';
import '../../../state/income_view_model.dart';
import '../salary_statement_blocks.dart';
import 'income_bars_chart.dart';
import 'income_donut_chart.dart';
import 'income_month_chart.dart';

/// Блок «Аналитика» под итогом вкладки «Доходы»: кольцо «Из чего складывается
/// доход», полосы «По группам» и «По центрам» (только при нескольких центрах и
/// «Все центры») и столбцы «По месяцам». Строится по текущему фильтру.
class IncomeAnalyticsSection extends StatelessWidget {
  const IncomeAnalyticsSection({
    super.key,
    required this.model,
    required this.now,
    required this.centerNames,
    required this.allCentersSelected,
  });

  final IncomeViewModel model;
  final DateTime now;

  /// Названия центров преподавателя по id.
  final Map<int, String> centerNames;
  final bool allCentersSelected;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final f = model.filter;
    final summary = model.summary;
    final slices = buildIncomeSlices(
      bySchemes: sumBySchemes(model.entries),
      bonusDirams: summary.bonusDirams,
    );
    final multiCenter = f.centerIds.length > 1;

    final groupBuckets = [
      for (final b in sumByGroup(model.entries))
        IncomeBucket(
          key: b.key,
          label: multiCenter && centerNames[b.centerId] != null
              ? '${b.label} · ${centerNames[b.centerId]}'
              : b.label,
          centerId: b.centerId,
          amountDirams: b.amountDirams,
        ),
    ];
    final groupBars =
        buildTopBars(groupBuckets, othersLabel: s.incomeOthersLabel);

    final showCenters = multiCenter && allCentersSelected;
    final centerBars = showCenters
        ? buildTopBars([
            for (final e in sumByCenter(model.entries).entries)
              IncomeBucket(
                  key: 'center-${e.key}',
                  label: centerNames[e.key] ?? '#${e.key}',
                  centerId: e.key,
                  amountDirams: e.value),
          ], othersLabel: s.incomeOthersLabel)
        : const <IncomeBar>[];

    final monthBars = buildMonthWindow(
      end: chartWindowEnd(f.period, now),
      byMonth: sumByMonth(model.entriesAnyPeriod),
      highlighted: f.period.months.toSet(),
      current: YearMonth.of(now),
    );
    final hasMonthData = monthBars.any((b) => b.amountDirams > 0);
    final empty = slices.isEmpty;

    return Column(
      key: const Key('incomeAnalytics'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatementSectionHeading(title: s.incomeAnalyticsTitle),
        const SizedBox(height: 10),
        if (empty)
          LiniyaRowCard(
            key: const Key('incomeAnalyticsEmpty'),
            title: s.incomeNoAccrualsForPeriod,
            leading: LiniyaIconBox(
              icon: Icons.bar_chart_rounded,
              background: context.altSurface,
              foreground: context.inkSubtle,
            ),
          )
        else ...[
          _ChartCard(
            title: s.incomeDonutTitle,
            child: IncomeDonutChart(
              slices: slices,
              accruedDirams: summary.accruedDirams,
              advanceDirams: summary.advanceDirams,
              penaltyDirams: summary.penaltyDirams,
              showDeductions: summary.showManual,
            ),
          ),
          if (groupBars.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ChartCard(
              title: s.incomeByGroupsTitle,
              child:
                  IncomeBarsChart(bars: groupBars, keyPrefix: 'incomeGroupBar'),
            ),
          ],
          if (centerBars.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ChartCard(
              title: s.incomeByCentersTitle,
              child: IncomeBarsChart(
                  bars: centerBars, keyPrefix: 'incomeCenterBar'),
            ),
          ],
        ],
        if (hasMonthData) ...[
          const SizedBox(height: 10),
          _ChartCard(
            title: s.incomeByMonthsTitle,
            child: IncomeMonthChart(bars: monthBars),
          ),
        ],
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LiniyaCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: context.ink)),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
