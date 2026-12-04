import 'package:flutter/material.dart';

import '../../core/salary/accrual_query.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';

/// Подпись периода фильтра: «01.03.2026 – 31.03.2026».
String accrualPeriodLabel(AppStrings s, AccrualFilters f) {
  String d(DateTime v) =>
      '${v.day.toString().padLeft(2, '0')}.${v.month.toString().padLeft(2, '0')}.${v.year}';
  if (f.from != null && f.to != null) return '${d(f.from!)} – ${d(f.to!)}';
  if (f.from != null) return '≥ ${d(f.from!)}';
  if (f.to != null) return '≤ ${d(f.to!)}';
  return s.periodDefault;
}

/// Нижний лист фильтров начислений: период, центр, курс, филиал, статус, схема.
/// Возвращает новый [AccrualFilters] либо `null`, если лист закрыли без применения.
Future<AccrualFilters?> showAccrualFiltersSheet(
  BuildContext context, {
  required AccrualFilters current,
  required List<Membership> centers,
  required List<String> courses,
  required List<String> branches,
  DateTime? now,
}) {
  return showModalBottomSheet<AccrualFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FiltersSheet(
      current: current,
      centers: centers,
      courses: courses,
      branches: branches,
      now: now ?? DateTime.now(),
    ),
  );
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({
    required this.current,
    required this.centers,
    required this.courses,
    required this.branches,
    required this.now,
  });

  final AccrualFilters current;
  final List<Membership> centers;
  final List<String> courses;
  final List<String> branches;
  final DateTime now;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late AccrualFilters _f = widget.current;

  DateTime _monthStart(int back) =>
      DateTime(widget.now.year, widget.now.month - back, 1);
  DateTime _monthEnd(int back) =>
      DateTime(widget.now.year, widget.now.month - back + 1, 0);

  bool _isPeriod(DateTime? from, DateTime? to) {
    bool same(DateTime? a, DateTime? b) =>
        (a == null && b == null) ||
        (a != null &&
            b != null &&
            a.year == b.year &&
            a.month == b.month &&
            a.day == b.day);
    return same(_f.from, from) && same(_f.to, to);
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(widget.now.year - 3),
      lastDate: DateTime(widget.now.year + 1, 12, 31),
      initialDateRange: _f.from != null && _f.to != null
          ? DateTimeRange(start: _f.from!, end: _f.to!)
          : null,
    );
    if (picked != null) {
      setState(() => _f = _f.copyWith(from: picked.start, to: picked.end));
    }
  }

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T?>> items,
    required ValueChanged<T?> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: DropdownButtonFormField<T?>(
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: items,
          onChanged: onChanged,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    DropdownMenuItem<T?> any<T>() =>
        DropdownMenuItem<T?>(value: null, child: Text(s.all));
    final customPeriod = _f.hasPeriod &&
        !_isPeriod(_monthStart(0), _monthEnd(0)) &&
        !_isPeriod(_monthStart(1), _monthEnd(1)) &&
        !_isPeriod(_monthStart(2), _monthEnd(0));
    final courseItems = {...widget.courses, if (_f.course != null) _f.course!};
    final branchItems = {...widget.branches, if (_f.branch != null) _f.branch!};
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.filtersTitle,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(s.filterPeriod,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(s.periodDefault),
                  selected: !_f.hasPeriod,
                  onSelected: (_) =>
                      setState(() => _f = _f.copyWith(clearPeriod: true)),
                ),
                ChoiceChip(
                  label: Text(s.periodThisMonth),
                  selected: _isPeriod(_monthStart(0), _monthEnd(0)),
                  onSelected: (_) => setState(() =>
                      _f = _f.copyWith(from: _monthStart(0), to: _monthEnd(0))),
                ),
                ChoiceChip(
                  label: Text(s.periodLastMonth),
                  selected: _isPeriod(_monthStart(1), _monthEnd(1)),
                  onSelected: (_) => setState(() =>
                      _f = _f.copyWith(from: _monthStart(1), to: _monthEnd(1))),
                ),
                ChoiceChip(
                  label: Text(s.period3Months),
                  selected: _isPeriod(_monthStart(2), _monthEnd(0)),
                  onSelected: (_) => setState(() =>
                      _f = _f.copyWith(from: _monthStart(2), to: _monthEnd(0))),
                ),
                ChoiceChip(
                  label: Text(customPeriod
                      ? accrualPeriodLabel(s, _f)
                      : s.periodCustom),
                  selected: customPeriod,
                  onSelected: (_) => _pickRange(),
                ),
              ],
            ),
            if (widget.centers.length > 1)
              _dropdown<int>(
                label: s.filterCenter,
                value: _f.centerId,
                items: [
                  any<int>(),
                  for (final m in widget.centers)
                    DropdownMenuItem<int?>(
                        value: m.tenantId, child: Text(m.tenantName)),
                ],
                onChanged: (v) => setState(() => _f = v == null
                    ? _f.copyWith(clearCenter: true)
                    : _f.copyWith(centerId: v)),
              ),
            _dropdown<String>(
              label: s.filterCourse,
              value: _f.course,
              items: [
                any<String>(),
                for (final c in courseItems)
                  DropdownMenuItem<String?>(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _f = v == null
                  ? _f.copyWith(clearCourse: true)
                  : _f.copyWith(course: v)),
            ),
            _dropdown<String>(
              label: s.filterBranch,
              value: _f.branch,
              items: [
                any<String>(),
                for (final b in branchItems)
                  DropdownMenuItem<String?>(value: b, child: Text(b)),
              ],
              onChanged: (v) => setState(() => _f = v == null
                  ? _f.copyWith(clearBranch: true)
                  : _f.copyWith(branch: v)),
            ),
            _dropdown<String>(
              label: s.filterStatus,
              value: _f.status,
              items: [
                any<String>(),
                for (final st in const [
                  SalaryAccrual.accruedStatus,
                  SalaryAccrual.postedStatus,
                  SalaryAccrual.pendingStatus,
                ])
                  DropdownMenuItem<String?>(
                      value: st, child: Text(s.accStatusLabel(st))),
              ],
              onChanged: (v) => setState(() => _f = v == null
                  ? _f.copyWith(clearStatus: true)
                  : _f.copyWith(status: v)),
            ),
            _dropdown<String>(
              label: s.filterScheme,
              value: _f.scheme,
              items: [
                any<String>(),
                for (final sc in const ['fixed', 'perhead', 'revshare'])
                  DropdownMenuItem<String?>(
                      value: sc, child: Text(s.accSchemeLabel(sc))),
              ],
              onChanged: (v) => setState(() => _f = v == null
                  ? _f.copyWith(clearScheme: true)
                  : _f.copyWith(scheme: v)),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        setState(() => _f = AccrualFilters.empty),
                    child: Text(s.resetFilters),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_f),
                    child: Text(s.applyFilters),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
