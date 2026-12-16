import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../state/income_controller.dart';
import 'income_choice_sheet.dart';
import 'income_filter_pickers.dart';
import 'income_filters_sheet.dart';
import 'income_period_sheet.dart';

/// Панель фильтров вкладки «Доходы»: одна строка без прокрутки. Чипы «Период»
/// и «Центр» (центр только при нескольких центрах) открывают свои листы, чип
/// «Фильтры» (значок и число активных группы и схемы) — лист со всеми
/// фильтрами. Подписи длинных чипов сокращаются многоточием. «Сбросить
/// фильтры» появляется, когда есть отличия от умолчания.
class IncomeFilterBar extends StatelessWidget {
  const IncomeFilterBar({super.key, required this.controller});

  final IncomeController controller;

  /// С этой ширины строки чип «Фильтры» подписан словом, уже — только значок.
  static const double _labelledFrom = 350;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final c = controller;
    final f = c.filter;
    final def = c.defaultFilter;

    final periodLabel = s.incomePeriodLabel(f.period);
    final centerLabel = c.allCentersSelected
        ? s.allCentersLabel
        : c.centers
            .where((m) => f.centerIds.contains(m.tenantId))
            .map((m) => m.tenantName)
            .join(', ');
    final active = (f.groupId != null ? 1 : 0) + (f.scheme != null ? 1 : 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) => IncomeChipsRow(slots: [
              IncomeChipSlot(
                KeyedSubtree(
                  key: const Key('incomeChipPeriod'),
                  child: LiniyaPillChip(
                    label: periodLabel,
                    selected: f.period != def.period,
                    onTap: () => _pickPeriod(context),
                  ),
                ),
                weight: periodLabel.length,
              ),
              if (c.hasMultipleCenters)
                IncomeChipSlot(
                  KeyedSubtree(
                    key: const Key('incomeChipCenter'),
                    child: LiniyaPillChip(
                      label: centerLabel,
                      selected: !sameCenterSet(f.centerIds, def.centerIds),
                      onTap: () => _pickCenter(context),
                    ),
                  ),
                  weight: centerLabel.length,
                ),
              IncomeChipSlot(_FiltersChip(
                key: const Key('incomeChipFilters'),
                active: active,
                withLabel: box.maxWidth >= _labelledFrom,
                onTap: () => _openFilters(context),
              )),
            ]),
          ),
          if (!c.isDefault)
            Align(
              alignment: Alignment.centerRight,
              child: LiniyaButton.text(
                key: const Key('incomeResetFilters'),
                label: s.incomeResetFilters,
                icon: Icons.restart_alt_rounded,
                onPressed: c.reset,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickPeriod(BuildContext context) async {
    final picked = await showIncomePeriodSheet(context,
        current: controller.filter.period, now: controller.now);
    if (picked != null) {
      controller.apply(controller.filter.copyWith(period: picked));
    }
  }

  Future<void> _pickCenter(BuildContext context) async {
    final picked = await pickIncomeCenters(context,
        centers: controller.centers, selected: controller.filter.centerIds);
    if (picked != null) {
      controller.apply(controller.filter.copyWith(centerIds: picked));
    }
  }

  Future<void> _openFilters(BuildContext context) async {
    final next = await showIncomeFiltersSheet(context, controller: controller);
    if (next != null) controller.apply(next);
  }
}

/// Чип «Фильтры»: значок tune и число активных фильтров (группа, схема).
class _FiltersChip extends StatelessWidget {
  const _FiltersChip({
    super.key,
    required this.active,
    required this.withLabel,
    required this.onTap,
  });

  final int active;
  final bool withLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final on = active > 0;
    final fg = on ? Theme.of(context).colorScheme.onPrimary : context.ink;
    return Semantics(
      button: true,
      selected: on,
      label: on
          ? '${s.incomeFiltersTitle}: ${s.incomeFiltersActive(active)}'
          : s.incomeFiltersTitle,
      excludeSemantics: true,
      child: Material(
        color: on ? context.accent : Theme.of(context).colorScheme.surface,
        shape: StadiumBorder(
            side: BorderSide(color: on ? context.accent : context.hairline)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 18, color: fg),
                if (withLabel) ...[
                  const SizedBox(width: 6),
                  Text(s.incomeFiltersTitle,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                          color: fg)),
                ],
                if (on) ...[
                  const SizedBox(width: 6),
                  Text('$active',
                      key: const Key('incomeFiltersCount'),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: fg)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
