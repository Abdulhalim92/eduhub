import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/salary/income_filter.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../state/income_controller.dart';
import '../../state/income_loader.dart';
import 'income_filter_pickers.dart';
import 'income_period_sheet.dart';

/// Нижний лист «Фильтры»: все фильтры вкладки «Доходы» в одном месте (период,
/// центр если их несколько, группа, схема). Изменения копятся в черновике и
/// применяются кнопкой «Применить»; «Сбросить» возвращает умолчание
/// (текущий месяц, текущий центр, все группы и схемы). Возвращает новый
/// фильтр; `null` — лист закрыт без применения.
Future<IncomeFilter?> showIncomeFiltersSheet(
  BuildContext context, {
  required IncomeController controller,
}) {
  return showModalBottomSheet<IncomeFilter>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _IncomeFiltersSheet(controller: controller),
  );
}

class _IncomeFiltersSheet extends StatefulWidget {
  const _IncomeFiltersSheet({required this.controller});

  final IncomeController controller;

  @override
  State<_IncomeFiltersSheet> createState() => _IncomeFiltersSheetState();
}

class _IncomeFiltersSheetState extends State<_IncomeFiltersSheet> {
  late IncomeFilter _draft = widget.controller.filter;

  IncomeController get _c => widget.controller;

  Map<int, String> get _names =>
      {for (final m in _c.centers) m.tenantId: m.tenantName};

  String _centerLabel(AppStrings s) {
    final all = _c.centers.length > 1 &&
        _c.centers.every((m) => _draft.centerIds.contains(m.tenantId));
    if (all) return s.allCentersLabel;
    return _c.centers
        .where((m) => _draft.centerIds.contains(m.tenantId))
        .map((m) => m.tenantName)
        .join(', ');
  }

  Future<void> _pickPeriod() async {
    final picked = await showIncomePeriodSheet(context,
        current: _draft.period, now: _c.now);
    if (picked != null && mounted) {
      setState(() => _draft = _draft.copyWith(period: picked));
    }
  }

  Future<void> _pickCenter() async {
    final picked = await pickIncomeCenters(context,
        centers: _c.centers, selected: _draft.centerIds);
    if (picked == null || !mounted) return;
    var next = _draft.copyWith(centerIds: picked);
    // Группа другого центра в новом выборе не нужна.
    if (next.groupId != null &&
        !_groupsFor(next).any((g) => g.id == next.groupId)) {
      next = next.copyWith(clearGroup: true);
    }
    setState(() => _draft = next);
  }

  List<IncomeGroupOption> _groupsFor(IncomeFilter f) => [
        for (final g in _c.data?.groups ?? const <IncomeGroupOption>[])
          if (f.centerIds.contains(g.centerId)) g,
      ];

  Future<void> _pickGroup() async {
    final picked = await pickIncomeGroup(context,
        groups: _groupsFor(_draft),
        centerNames: _names,
        showCenter: _draft.centerIds.length > 1,
        selected: _draft.groupId);
    if (picked == null || !mounted) return;
    setState(() => _draft = picked.value == null
        ? _draft.copyWith(clearGroup: true)
        : _draft.copyWith(groupId: picked.value));
  }

  Future<void> _pickScheme() async {
    final picked = await pickIncomeScheme(context, selected: _draft.scheme);
    if (picked == null || !mounted) return;
    setState(() => _draft = picked.value == null
        ? _draft.copyWith(clearScheme: true)
        : _draft.copyWith(scheme: picked.value));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    String? groupName;
    for (final g in _c.data?.groups ?? const <IncomeGroupOption>[]) {
      if (g.id == _draft.groupId) groupName = g.name;
    }
    Widget row(String key, IconData icon, String title, String value,
            VoidCallback onTap) =>
        ListTile(
          key: Key('incomeFiltersRow-$key'),
          leading: Icon(icon, color: context.inkSubtle),
          title: Text(title),
          subtitle: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text(s.incomeFiltersTitle,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: context.ink)),
            ),
            row(
                'period',
                Icons.calendar_month_outlined,
                s.incomeFilterPeriodTitle,
                s.incomePeriodLabel(_draft.period),
                _pickPeriod),
            if (_c.hasMultipleCenters)
              row('center', Icons.apartment_outlined, s.incomeFilterCenterTitle,
                  _centerLabel(s), _pickCenter),
            row('group', Icons.groups_2_outlined, s.incomeFilterGroupTitle,
                groupName ?? s.allGroupsLabel, _pickGroup),
            row(
                'scheme',
                Icons.tune_rounded,
                s.incomeFilterSchemeTitle,
                _draft.scheme == null
                    ? s.allSchemesLabel
                    : s.incomeSchemeFilterName(_draft.scheme!),
                _pickScheme),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: LiniyaButton.secondary(
                      key: const Key('incomeFiltersReset'),
                      label: s.incomeResetShort,
                      expanded: true,
                      onPressed: () =>
                          setState(() => _draft = _c.defaultFilter),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LiniyaButton(
                      key: const Key('incomeFiltersApply'),
                      label: s.incomeApply,
                      expanded: true,
                      onPressed: () => Navigator.of(context).pop(_draft),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
