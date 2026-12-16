import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/salary/income_filter.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';

/// Нижний лист выбора периода: месяц, квартал, год (стрелки назад и вперёд,
/// будущее выбрать нельзя) или диапазон дат. Возвращает выбранный период;
/// `null` — лист закрыт без выбора.
Future<IncomePeriod?> showIncomePeriodSheet(
  BuildContext context, {
  required IncomePeriod current,
  required DateTime now,
}) {
  return showModalBottomSheet<IncomePeriod>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _IncomePeriodSheet(current: current, now: now),
  );
}

class _IncomePeriodSheet extends StatefulWidget {
  const _IncomePeriodSheet({required this.current, required this.now});

  final IncomePeriod current;
  final DateTime now;

  @override
  State<_IncomePeriodSheet> createState() => _IncomePeriodSheetState();
}

class _IncomePeriodSheetState extends State<_IncomePeriodSheet> {
  late IncomePeriod _period = widget.current;

  DateTime get _today =>
      DateTime(widget.now.year, widget.now.month, widget.now.day);

  /// Опорная дата для смены вида: конец периода, но не позже сегодня.
  DateTime get _anchor => _period.end.isAfter(_today) ? _today : _period.end;

  void _selectKind(IncomePeriodKind kind) {
    if (kind == _period.kind) return;
    final a = _anchor;
    setState(() {
      _period = switch (kind) {
        IncomePeriodKind.month => IncomePeriod.month(a.year, a.month),
        IncomePeriodKind.quarter =>
          IncomePeriod.quarter(a.year, (a.month - 1) ~/ 3 + 1),
        IncomePeriodKind.year => IncomePeriod.year(a.year),
        IncomePeriodKind.range => IncomePeriod.range(_period.start, a),
      };
    });
  }

  bool get _canGoNext => !_period.shifted(1).start.isAfter(_today);

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      useRootNavigator: true,
      firstDate: DateTime(2020),
      lastDate: _today,
      initialDateRange: DateTimeRange(
          start: _period.start.isAfter(_today) ? _today : _period.start,
          end: _anchor),
    );
    if (picked == null || !mounted) return;
    setState(() => _period = IncomePeriod.range(picked.start, picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final isRange = _period.kind == IncomePeriodKind.range;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(s.incomeFilterPeriodTitle,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: context.ink)),
            ),
            LiniyaPillChipRow(chips: [
              for (final k in IncomePeriodKind.values)
                KeyedSubtree(
                  key: Key('incomePeriodKind-${k.name}'),
                  child: LiniyaPillChip(
                    label: s.incomePeriodKindName(k),
                    selected: _period.kind == k,
                    onTap: () => _selectKind(k),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            if (isRange) ...[
              Text(s.incomePeriodLabel(_period),
                  key: const Key('incomePeriodValue'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: context.ink)),
              const SizedBox(height: 10),
              LiniyaButton.secondary(
                key: const Key('incomePickRange'),
                label: s.incomePickDates,
                icon: Icons.date_range_outlined,
                expanded: true,
                onPressed: _pickRange,
              ),
              const SizedBox(height: 8),
              Text(s.incomeRangeLimitNote,
                  style: TextStyle(
                      fontSize: 12, height: 1.35, color: context.inkSubtle)),
            ] else
              Row(
                children: [
                  IconButton(
                    key: const Key('incomePeriodPrev'),
                    tooltip: s.incomePrevPeriod,
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () =>
                        setState(() => _period = _period.shifted(-1)),
                  ),
                  Expanded(
                    child: Text(s.incomePeriodLabel(_period),
                        key: const Key('incomePeriodValue'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: context.ink)),
                  ),
                  IconButton(
                    key: const Key('incomePeriodNext'),
                    tooltip: s.incomeNextPeriod,
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: _canGoNext
                        ? () => setState(() => _period = _period.shifted(1))
                        : null,
                  ),
                ],
              ),
            const SizedBox(height: 16),
            LiniyaButton(
              key: const Key('incomePeriodApply'),
              label: s.incomeApply,
              expanded: true,
              onPressed: () => Navigator.of(context).pop(_period),
            ),
          ],
        ),
      ),
    );
  }
}
