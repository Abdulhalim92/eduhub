import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/paginator.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/money/dirams.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'salary_insights_links.dart';

/// Вкладка «Зарплата»: аналитика начислений, график, фильтр периода, схемы расчёта и детальные расчётные листы (CTR-PAY-010, CTR-PAY-030).
class SalaryScreen extends StatefulWidget {
  const SalaryScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends State<SalaryScreen> {
  String _periodFilter = 'all'; // all | 7d | 30d | this_month | prev_month
  int _page = 1;

  String _schemeTitle(SalaryScheme sc, String somoni) {
    switch (sc.type) {
      case 'fixed':
        return 'Фикс за урок · ${Dirams.format(sc.rateDirams, currencyLabel: somoni)}';
      case 'perhead':
        return 'Подушевая · ${Dirams.format(sc.rateDirams, currencyLabel: somoni)} / ученик';
      case 'revshare':
        return 'Процент (${sc.percent}%) от ${Dirams.format(sc.lessonPriceDirams, currencyLabel: somoni)}';
      default:
        return sc.type;
    }
  }

  String _schemeLabel(String type) {
    switch (type) {
      case 'fixed':
        return 'Фиксированная ставка';
      case 'perhead':
        return 'Подушевая оплата';
      case 'revshare':
        return 'Процент от выручки';
      default:
        return type;
    }
  }

  void _openPayslipSheet(
    BuildContext context,
    SalaryAccrual accrual,
    AppStrings s,
  ) {
    final dt = s.formatDateTime(accrual.at);
    final totalFormatted =
        Dirams.format(accrual.amountDirams, currencyLabel: s.somoniShort);
    final messenger = ScaffoldMessenger.of(context);

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LiniyaColors.emerald50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.receipt_long_outlined,
                      color: LiniyaColors.emerald700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Расчётный лист',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                          ),
                        ),
                        const Text(
                          'Подтверждённое начисление',
                          style: TextStyle(
                            fontSize: 12,
                            color: LiniyaColors.emerald700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _payslipRow(ctx, 'Занятие', '#${accrual.lessonId}'),
              const Divider(height: 16),
              _payslipRow(ctx, 'Дата начисления', dt),
              const Divider(height: 16),
              _payslipRow(ctx, 'Схема расчёта', _schemeLabel(accrual.schemeType)),
              const Divider(height: 16),
              _payslipRow(
                ctx,
                'Формула / детали',
                accrual.detail.isNotEmpty
                    ? accrual.detail
                    : 'Стандартный расчёт',
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Итого к выплате',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  Text(
                    totalFormatted,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: LiniyaColors.emerald700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  final text = 'Расчётный лист «Линия»\n'
                      'Занятие: #${accrual.lessonId}\n'
                      'Дата: $dt\n'
                      'Схема: ${_schemeLabel(accrual.schemeType)}\n'
                      'Детали: ${accrual.detail.isNotEmpty ? accrual.detail : 'Стандартный расчёт'}\n'
                      'Итого: $totalFormatted';
                  Clipboard.setData(ClipboardData(text: text)).then<void>(
                    (_) {},
                    onError: (_, __) {},
                  );
                  Navigator.pop(ctx);
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Расчётный лист скопирован в буфер обмена'),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Скопировать расчётный лист'),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.close),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _payslipRow(BuildContext context, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    // Страница списка начислений; итоги и график считаются по всему отфильтрованному набору.
    final page = clampPage(_page, pageCount(filtered.length, kPageSize));
    final span = pageSpan(page, filtered.length, kPageSize);
    final pageRows = filtered.isEmpty
        ? const <SalaryAccrual>[]
        : filtered.sublist(span.from - 1, span.to);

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
                Text(
                  s.totalEarned,
                  style: TextStyle(
                    fontSize: 13,
                    color: context.inkSubtle,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  Dirams.format(totalDirams, currencyLabel: s.somoniShort),
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.event_available_outlined,
                        value: '${filtered.length}',
                        label: 'Проведено уроков',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.trending_up,
                        value: Dirams.format(
                          avgPerLesson,
                          currencyLabel: s.somoniShort,
                        ),
                        label: 'Среднее за урок',
                      ),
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
                                color: isDark
                                    ? LiniyaColors.darkSubtext
                                    : LiniyaColors.slate500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Dirams.format(
                                projectedTotal,
                                currencyLabel: s.somoniShort,
                              ),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: LiniyaColors.emerald700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'В плане ещё $plannedCount ур. (~+${Dirams.format(projectedAdd, currencyLabel: s.somoniShort)})',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? LiniyaColors.darkSubtext
                                    : LiniyaColors.slate500,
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
          const SizedBox(height: 18),
          Text(
            s.salarySchemes,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (schemes.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Индивидуальные схемы расчёта ещё не настроены',
                  style: TextStyle(
                    color: isDark
                        ? LiniyaColors.darkSubtext
                        : LiniyaColors.slate500,
                  ),
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: schemes.asMap().entries.map((entry) {
                  final sc = entry.value;
                  return Column(
                    children: [
                      if (entry.key > 0) const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.calculate_outlined,
                          color: cs.primary,
                        ),
                        title: Text(
                          sc.groupName ??
                              (sc.groupId != null
                                  ? 'Группа #${sc.groupId}'
                                  : 'По умолчанию'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(_schemeTitle(sc, s.somoniShort)),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 18),
          Text(
            s.salaryAccruals,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            const EmptyStateIllustration(
              title: 'Начислений за период нет',
              subtitle:
                  'Проведите занятие в журнале или расширьте выбранный период.',
            )
          else
            ...pageRows.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    onTap: () => _openPayslipSheet(context, a, s),
                    leading: const CircleAvatar(
                      backgroundColor: LiniyaColors.emerald50,
                      child: Icon(
                        Icons.receipt_long_outlined,
                        color: LiniyaColors.emerald700,
                      ),
                    ),
                    title: Text(
                      a.detail.isNotEmpty ? a.detail : 'Занятие #${a.lessonId}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${s.formatDate(a.at)} · ${_schemeLabel(a.schemeType)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? LiniyaColors.darkSubtext
                            : LiniyaColors.slate500,
                      ),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '+${Dirams.format(a.amountDirams, currencyLabel: s.somoniShort)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: LiniyaColors.emerald700,
                          ),
                        ),
                        Text(
                          'Лист ›',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Paginator(
            page: page,
            total: filtered.length,
            pageSize: kPageSize,
            onPageChanged: (p) => setState(() => _page = p),
          ),
        ],
      ),
    );
  }

  Widget _periodChip(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = _periodFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected
              ? Colors.white
              : (isDark ? LiniyaColors.darkText : LiniyaColors.slate700),
        ),
      ),
      selected: selected,
      selectedColor: LiniyaColors.brand,
      backgroundColor: isDark ? LiniyaColors.darkSurface : Colors.white,
      showCheckmark: false,
      onSelected: (_) => setState(() {
        _periodFilter = value;
        _page = 1;
      }),
    );
  }
}
