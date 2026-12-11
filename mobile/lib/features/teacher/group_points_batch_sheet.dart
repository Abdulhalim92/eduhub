import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/points/points_limit.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Начисление баллов сразу нескольким ученикам группы (LRN-TCH-040).
/// Одинаковая сумма каждому; общая сумма `N × X` не может превышать остаток лимита группы.
/// Возвращает результат начисления или `null`, если лист закрыли.
Future<GrantPointsResult?> showGroupPointsBatchSheet(
  BuildContext context, {
  required AppState appState,
  required int groupId,
  required List<GroupStudent> students,
  required PointBudget budget,
}) {
  return showModalBottomSheet<GrantPointsResult>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _BatchSheet(
      appState: appState,
      groupId: groupId,
      students: students,
      budget: budget,
    ),
  );
}

class _BatchSheet extends StatefulWidget {
  const _BatchSheet({
    required this.appState,
    required this.groupId,
    required this.students,
    required this.budget,
  });

  final AppState appState;
  final int groupId;
  final List<GroupStudent> students;
  final PointBudget budget;

  @override
  State<_BatchSheet> createState() => _BatchSheetState();
}

class _BatchSheetState extends State<_BatchSheet> {
  late final Set<int> _selected = {for (final s in widget.students) s.id};
  final _amountCtrl = TextEditingController(text: '10');
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;
  String? _serverError;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  int get _amount => int.tryParse(_amountCtrl.text.trim()) ?? 0;

  BatchCheck get _check => checkBatch(
        students: _selected.length,
        perStudent: _amount,
        remaining: widget.budget.remaining,
      );

  bool get _reasonOk => _reasonCtrl.text.trim().runes.length >= 5;

  Future<void> _submit(AppStrings s) async {
    setState(() {
      _submitting = true;
      _serverError = null;
    });
    try {
      final res = await widget.appState.grantPointsBatch(
        groupId: widget.groupId,
        studentIds: _selected.toList(),
        amountPerStudent: _amount,
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) Navigator.pop(context, res);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _serverError = formatUserError(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final b = widget.budget;
    final check = _check;
    final n = _selected.length;
    final exhausted = b.remaining <= 0;
    final canSubmit =
        !_submitting && !exhausted && check == BatchCheck.ok && _reasonOk;
    final String? problem = exhausted
        ? s.limitExhausted
        : switch (check) {
            BatchCheck.noStudents => s.batchNoStudents,
            BatchCheck.badAmount => s.batchBadAmount,
            BatchCheck.overLimit =>
              s.batchOverLimit(batchTotal(n, _amount), b.remaining),
            BatchCheck.ok => null,
          };

    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.batchGrantTitle,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              '${s.budgetLabel}: ${b.remaining} / ${b.amount}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.successFg),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  key: const Key('batchSelectAll'),
                  onPressed: () => setState(() => _selected
                    ..clear()
                    ..addAll(widget.students.map((e) => e.id))),
                  child: Text(s.selectAllStudents),
                ),
                TextButton(
                  key: const Key('batchClear'),
                  onPressed: () => setState(_selected.clear),
                  child: Text(s.clearSelection),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final st in widget.students)
                    CheckboxListTile(
                      key: Key('batch-student-${st.id}'),
                      dense: true,
                      value: _selected.contains(st.id),
                      title: Text(st.name),
                      onChanged: (v) => setState(() =>
                          v == true ? _selected.add(st.id) : _selected.remove(st.id)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('batchAmount'),
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.pointsAmount),
            ),
            const SizedBox(height: 4),
            if (n > 0)
              Text(
                s.batchMaxHint(maxPerStudent(b.remaining, n)),
                key: const Key('batchMaxHint'),
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('batchReason'),
              controller: _reasonCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.pointsReason),
            ),
            const SizedBox(height: 10),
            if (check != BatchCheck.noStudents && check != BatchCheck.badAmount)
              Text(
                s.batchSummary(n, _amount, batchTotal(n, _amount), b.remaining),
                key: const Key('batchSummary'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: check == BatchCheck.overLimit
                      ? context.dangerFg
                      : context.ink,
                ),
              ),
            if (problem != null) ...[
              const SizedBox(height: 4),
              Text(problem,
                  key: const Key('batchProblem'),
                  style: TextStyle(fontSize: 13, color: context.dangerFg)),
            ],
            if (_serverError != null) ...[
              const SizedBox(height: 4),
              Text(_serverError!,
                  style: TextStyle(fontSize: 13, color: context.dangerFg)),
            ],
            const SizedBox(height: 12),
            ElevatedButton(
              key: const Key('batchSubmit'),
              onPressed: canSubmit ? () => _submit(s) : null,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(s.batchGrantAction),
            ),
          ],
        ),
      ),
    );
  }
}
