import 'package:flutter/material.dart';

import '../../app/design/motion.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Диалог оценки сдачи задания: целые баллы 0..[maxPoints] и комментарий.
/// Сохраняет через `appState.materials.grade`. Возвращает оценённую сдачу либо null.
Future<AssignmentSubmission?> showAssignmentGradeDialog(
  BuildContext context,
  AppState app, {
  required AssignmentSubmission submission,
  required int maxPoints,
}) {
  return showDialog<AssignmentSubmission>(
    context: context,
    builder: (_) => _GradeDialog(
        app: app, submission: submission, maxPoints: maxPoints),
  );
}

class _GradeDialog extends StatefulWidget {
  const _GradeDialog(
      {required this.app, required this.submission, required this.maxPoints});
  final AppState app;
  final AssignmentSubmission submission;
  final int maxPoints;

  @override
  State<_GradeDialog> createState() => _GradeDialogState();
}

class _GradeDialogState extends State<_GradeDialog> {
  late final _points = TextEditingController(
      text: widget.submission.points?.toString() ?? '');
  late final _comment = TextEditingController(text: widget.submission.comment);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _points.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    final p = int.tryParse(_points.text.trim());
    if (p == null || p < 0 || p > widget.maxPoints) {
      setState(() => _error = '0–${widget.maxPoints}');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final g = await widget.app.materials
          .grade(widget.submission.id, p, comment: _comment.text);
      if (mounted) Navigator.pop(context, g);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = formatUserError(e, s);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text('${s.gradeTitle}: ${widget.submission.studentName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.submission.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.submission.text),
              ),
            TextField(
              controller: _points,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                  labelText: s.pointsField(widget.maxPoints),
                  errorText: _error),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: s.commentLabel),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(s.cancel)),
        FilledButton(onPressed: _saving ? null : _save, child: Text(s.save)),
      ],
    );
  }
}

/// Секция «Задания» очереди проверки: непроверенные сдачи текущего центра.
/// Если сервер не поддерживает задания, секция тихо скрывается (тесты остаются).
class AssignmentReviewSection extends StatefulWidget {
  const AssignmentReviewSection({super.key, required this.appState});

  final AppState appState;

  @override
  State<AssignmentReviewSection> createState() =>
      _AssignmentReviewSectionState();
}

class _AssignmentReviewSectionState extends State<AssignmentReviewSection> {
  List<AssignmentReviewItem> _items = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.appState.materials.pendingAssignmentReviews();
      if (mounted) setState(() => _items = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _grade(AssignmentReviewItem it) async {
    final g = await showAssignmentGradeDialog(context, widget.appState,
        submission: it.submission, maxPoints: it.item.maxPoints);
    if (g != null && mounted) {
      final s = L10n.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              CheckPop(
                size: 20,
                color: context.isDark
                    ? LiniyaColors.success700
                    : LiniyaColors.darkSuccessFg,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(s.gradeSaved)),
            ],
          ),
        ),
      );
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    if (_loading && _items.isEmpty) return const SizedBox.shrink();
    if (_error != null) {
      // «Недоступно на сервере» и сетевые ошибки не должны ломать очередь тестов.
      return const SizedBox.shrink();
    }
    if (_items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(s.assignmentsReviewSection,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ),
        for (final it in _items)
          Card(
            key: ValueKey('asg-review-${it.submission.id}'),
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              title: Text(it.submission.studentName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${it.groupName} · ${it.item.title}\n'
                '${s.formatDateTime(it.submission.submittedAt)}',
                style: TextStyle(color: context.inkSubtle),
              ),
              isThreeLine: true,
              trailing: FilledButton.tonal(
                onPressed: () => _grade(it),
                child: Text(s.gradeTitle),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(s.quizzesReviewSection,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
      ],
    );
  }
}
