import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Экран ведения электронного журнала конкретного занятия (LRN-TCH-020, LRN-TCH-040).
/// Важно: телефоны родителей и долги учеников не запрашиваются и не отображаются (01-roles.md).
class LessonJournalScreen extends StatefulWidget {
  const LessonJournalScreen({
    super.key,
    required this.appState,
    required this.initialDetail,
    required this.groupName,
    required this.courseName,
    required this.gradeScale,
  });

  final AppState appState;
  final LessonDetail initialDetail;
  final String groupName;
  final String courseName;
  final int gradeScale;

  @override
  State<LessonJournalScreen> createState() => _LessonJournalScreenState();
}

class _LessonJournalScreenState extends State<LessonJournalScreen> {
  late LessonDto _lesson;
  late List<AttendanceEntry> _entries;
  PointBudget? _budget;
  bool _saving = false;
  bool _conducting = false;
  bool _dirty = false;

  static const _quickTags = [
    'Активен на уроке',
    'Сдал ДЗ',
    'Отличная работа',
    'Нужна помощь',
  ];

  @override
  void initState() {
    super.initState();
    _lesson = widget.initialDetail.lesson;
    _entries = List<AttendanceEntry>.from(widget.initialDetail.students);
    _loadBudget();
  }

  Future<void> _loadBudget() async {
    try {
      final b = await widget.appState.getPointBudget(_lesson.groupId);
      if (mounted) setState(() => _budget = b);
    } catch (_) {
      // Бюджет может быть ещё не настроен администратором — не блокируем журнал.
    }
  }

  void _updateEntry(int index, AttendanceEntry next) {
    setState(() {
      _entries[index] = next;
      _dirty = true;
    });
  }

  void _markAllPresent() {
    setState(() {
      _entries = _entries
          .map((e) => e.copyWith(status: AttendanceStatus.present, lateMin: 0))
          .toList();
      _dirty = true;
    });
  }

  Future<bool> _saveAttendance({bool silentSuccess = false}) async {
    setState(() => _saving = true);
    try {
      final updated =
          await widget.appState.saveAttendance(_lesson.id, _entries);
      if (mounted) {
        setState(() {
          _lesson = updated.lesson;
          _entries = List<AttendanceEntry>.from(updated.students);
          _dirty = false;
        });
        if (!silentSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Отметки журнала сохранены')),
          );
        }
      }
      return true;
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
      return false;
    } catch (e) {
      if (mounted) _showError(e.toString());
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _conductLesson() async {
    final s = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.conductConfirmTitle),
        content: Text(s.conductConfirmText),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.emerald600,
            ),
            child: Text(s.conductLesson),
          ),
        ],
      ),
    );
    if (ok != true) return;

    if (_dirty) {
      final saved = await _saveAttendance(silentSuccess: true);
      if (!saved) return;
    }

    setState(() => _conducting = true);
    try {
      final updated = await widget.appState.conductLesson(_lesson.id);
      if (mounted) {
        setState(() => _lesson = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Урок переведён в «Проведён», начисление сформировано'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
    } finally {
      if (mounted) setState(() => _conducting = false);
    }
  }

  Future<void> _openLateMinutesDialog(int index, AttendanceEntry entry) async {
    final ctrl = TextEditingController(
      text: entry.lateMin > 0 ? '${entry.lateMin}' : '10',
    );
    final minutes = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Опоздание: ${entry.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Минуты опоздания',
            suffixText: 'мин',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () {
              final val = int.tryParse(ctrl.text.trim()) ?? 0;
              if (val < 1) return;
              Navigator.pop(ctx, val);
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (minutes != null && minutes >= 1) {
      _updateEntry(
        index,
        entry.copyWith(status: AttendanceStatus.late, lateMin: minutes),
      );
    }
  }

  Future<void> _openDetailsSheet(int index, AttendanceEntry entry) async {
    final gradeCtrl = TextEditingController(
      text: entry.grade != null ? '${entry.grade}' : '',
    );
    final tagsCtrl = TextEditingController(text: entry.tags);
    final s = L10n.of(context);
    final maxGrade = widget.gradeScale;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              entry.name,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: LiniyaColors.heading,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: gradeCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '${s.gradeLabel} (0..$maxGrade)',
                hintText: maxGrade == 5 ? 'Например: 5' : 'Например: 92',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.commentTagLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: LiniyaColors.slate700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickTags
                  .map(
                    (tag) => ActionChip(
                      label: Text(tag, style: const TextStyle(fontSize: 12)),
                      onPressed: () {
                        tagsCtrl.text = tag;
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: tagsCtrl,
              decoration: InputDecoration(
                labelText: s.commentTagLabel,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                final rawGrade = gradeCtrl.text.trim();
                int? parsedGrade;
                if (rawGrade.isNotEmpty) {
                  parsedGrade = int.tryParse(rawGrade);
                  if (parsedGrade == null ||
                      parsedGrade < 0 ||
                      parsedGrade > maxGrade) {
                    _showError('Оценка должна быть от 0 до $maxGrade');
                    return;
                  }
                }
                _updateEntry(
                  index,
                  entry.copyWith(
                    grade: parsedGrade,
                    clearGrade: rawGrade.isEmpty,
                    tags: tagsCtrl.text.trim(),
                  ),
                );
                Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    gradeCtrl.dispose();
    tagsCtrl.dispose();
  }

  Future<void> _openGrantPointsSheet(AttendanceEntry entry) async {
    final amountCtrl = TextEditingController(text: '25');
    final reasonCtrl = TextEditingController();
    final s = L10n.of(context);
    String? localErr;
    var submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${s.grantPointsTitle}: ${entry.name}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: LiniyaColors.heading,
                ),
              ),
              if (_budget != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Остаток бюджета группы: ${_budget!.remaining} из ${_budget!.amount}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: LiniyaColors.emerald700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (localErr != null) ...[
                const SizedBox(height: 10),
                Text(
                  localErr!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: LiniyaColors.red700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.pointsAmount),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: s.pointsReason,
                  hintText: 'Активность и решение задач на уроке',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
                        final reason = reasonCtrl.text.trim();
                        if (amount < 1 || amount > 10000) {
                          setSheet(() => localErr = 'От 1 до 10 000 баллов');
                          return;
                        }
                        if (reason.runes.length < 5) {
                          setSheet(() =>
                              localErr = 'Укажите причину (минимум 5 символов)');
                          return;
                        }
                        setSheet(() {
                          submitting = true;
                          localErr = null;
                        });
                        try {
                          final remaining = await widget.appState.grantPoints(
                            groupId: _lesson.groupId,
                            studentId: entry.studentId,
                            amount: amount,
                            reason: reason,
                            lessonId: _lesson.id,
                          );
                          await _loadBudget();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '+$amount баллов начислено (${entry.name}). Остаток бюджета: $remaining',
                                ),
                              ),
                            );
                          }
                        } on ApiException catch (e) {
                          setSheet(() {
                            submitting = false;
                            localErr = e.message;
                          });
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(s.grantPoints),
              ),
            ],
          ),
        ),
      ),
    );
    amountCtrl.dispose();
    reasonCtrl.dispose();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: LiniyaColors.red700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final conducted = _lesson.isConducted;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.groupName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              '${_lesson.date} · ${_lesson.startTime} · ${widget.courseName}',
              style: const TextStyle(
                fontSize: 12,
                color: LiniyaColors.slate200,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: conducted
                        ? LiniyaColors.emerald50
                        : LiniyaColors.amber50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    conducted ? s.statusConducted : s.statusPlanned,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: conducted
                          ? LiniyaColors.emerald700
                          : LiniyaColors.amber700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_budget != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: LiniyaColors.brandSubtle,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${s.budgetLabel}: ${_budget!.remaining}/${_budget!.amount}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: LiniyaColors.brandDark,
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: _markAllPresent,
                  child: const Text('Все были'),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: LiniyaColors.slate200),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: _entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, idx) => _buildStudentCard(s, idx, _entries[idx]),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: LiniyaColors.slate200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          (_saving || _conducting) ? null : _saveAttendance,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(s.saveAttendance),
                    ),
                  ),
                  if (!conducted) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed:
                            (_saving || _conducting) ? null : _conductLesson,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: LiniyaColors.emerald600,
                        ),
                        child: _conducting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(s.conductLesson),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCard(
      AppStrings s, int index, AttendanceEntry entry) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: LiniyaColors.heading,
                    ),
                  ),
                ),
                if (entry.grade != null)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: LiniyaColors.brandSubtle,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${s.gradeLabel}: ${entry.grade}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: LiniyaColors.brandDark,
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => _openDetailsSheet(index, entry),
                  icon: const Icon(Icons.edit_note_outlined),
                  tooltip: '${s.gradeLabel} / ${s.commentTagLabel}',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  onPressed: () => _openGrantPointsSheet(entry),
                  icon: const Icon(
                    Icons.stars_rounded,
                    color: LiniyaColors.emerald600,
                  ),
                  tooltip: s.grantPoints,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (entry.tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  entry.tags,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LiniyaColors.slate500,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _statusChip(
                  label: s.attPresent,
                  selected: entry.status == AttendanceStatus.present,
                  selectedColor: LiniyaColors.emerald100,
                  selectedTextColor: LiniyaColors.emerald800,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.present,
                      lateMin: 0,
                    ),
                  ),
                ),
                _statusChip(
                  label: entry.status == AttendanceStatus.late &&
                          entry.lateMin > 0
                      ? '${s.attLate} (${entry.lateMin}м)'
                      : s.attLate,
                  selected: entry.status == AttendanceStatus.late,
                  selectedColor: LiniyaColors.amber50,
                  selectedTextColor: LiniyaColors.amber700,
                  onTap: () => _openLateMinutesDialog(index, entry),
                ),
                _statusChip(
                  label: s.attAbsent,
                  selected: entry.status == AttendanceStatus.absent,
                  selectedColor: LiniyaColors.red50,
                  selectedTextColor: LiniyaColors.red700,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.absent,
                      lateMin: 0,
                    ),
                  ),
                ),
                _statusChip(
                  label: s.attExcused,
                  selected: entry.status == AttendanceStatus.excused,
                  selectedColor: LiniyaColors.brandSubtle,
                  selectedTextColor: LiniyaColors.brandDark,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.excused,
                      lateMin: 0,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip({
    required String label,
    required bool selected,
    required Color selectedColor,
    required Color selectedTextColor,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? selectedTextColor : LiniyaColors.slate700,
        ),
      ),
      selected: selected,
      selectedColor: selectedColor,
      backgroundColor: LiniyaColors.slate50,
      showCheckmark: false,
      side: BorderSide(
        color: selected ? selectedTextColor.withAlpha(102) : LiniyaColors.slate200,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
