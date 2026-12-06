import 'package:flutter/material.dart';

import '../../core/error/error_formatter.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Редактор задания (практика на уроке или домашнее). Открывается на весь экран
/// (`pushFullScreen`): в нём несохранённый ввод, поэтому нижнее меню скрыто и «Назад» спрашивает.
/// Возвращает сохранённый [ContentItem] либо null.
class AssignmentEditorScreen extends StatefulWidget {
  const AssignmentEditorScreen({
    super.key,
    required this.appState,
    required this.topic,
    this.existing,
  });

  final AppState appState;
  final Topic topic;
  final ContentItem? existing;

  @override
  State<AssignmentEditorScreen> createState() => _AssignmentEditorScreenState();
}

class _AssignmentEditorScreenState extends State<AssignmentEditorScreen> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _text = TextEditingController(text: widget.existing?.text ?? '');
  late final _points =
      TextEditingController(text: '${widget.existing?.maxPoints ?? 10}');
  late final _attachments = TextEditingController(
      text: (widget.existing?.attachments ?? const []).join(', '));
  late AssignmentKind _kind =
      widget.existing?.assignmentKind ?? AssignmentKind.homework;
  late DateTime? _due = widget.existing?.dueAt;
  late DateTime? _openAt = widget.existing?.openAt;
  bool _dirty = false;
  bool _saving = false;
  String? _titleError;
  String? _textError;
  String? _pointsError;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    _points.dispose();
    _attachments.dispose();
    super.dispose();
  }

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<DateTime?> _pickDate(DateTime? initial, {required int hour}) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day, hour);
  }

  Future<void> _save({required bool publish}) async {
    final s = L10n.of(context);
    final pts = int.tryParse(_points.text.trim());
    setState(() {
      _titleError = _title.text.trim().isEmpty ? s.fieldRequired : null;
      _textError = _text.text.trim().isEmpty ? s.fieldRequired : null;
      _pointsError = (pts == null || pts < 1 || pts > 1000) ? '1–1000' : null;
    });
    if (_titleError != null || _textError != null || _pointsError != null) {
      return;
    }
    setState(() => _saving = true);
    try {
      final base = widget.existing ??
          ContentItem(
              id: 0,
              topicId: widget.topic.id,
              kind: ContentKind.assignment,
              title: '');
      final saved = await widget.appState.materials.saveItem(base.copyWith(
        title: _title.text,
        text: _text.text,
        assignmentKind: _kind,
        maxPoints: pts,
        attachments: [
          for (final a in _attachments.text.split(','))
            if (a.trim().isNotEmpty) a.trim(),
        ],
        dueAt: _due,
        clearDueAt: _due == null,
        openAt: _openAt,
        clearOpenAt: _openAt == null,
        status: publish ? PublishStatus.published : base.status,
      ));
      _dirty = false;
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  Future<void> _confirmExit() async {
    final s = L10n.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.unsavedChangesTitle),
        content: Text(s.unsavedChangesBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(s.stay)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.discardAndExit)),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  Widget _dateRow(AppStrings s, String label, DateTime? value,
      VoidCallback onPick, VoidCallback onClear) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_outlined),
      title: Text(label),
      subtitle: Text(value == null ? s.notSet : s.formatDate(value)),
      onTap: onPick,
      trailing: value == null
          ? null
          : IconButton(
              tooltip: s.clearValue,
              icon: const Icon(Icons.close),
              onPressed: onClear),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.existing == null
              ? s.newAssignmentTitle
              : s.editAssignmentTitle),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${s.topicLabel}: ${widget.topic.title} · ${widget.topic.groupName}'),
            const SizedBox(height: 12),
            SegmentedButton<AssignmentKind>(
              segments: [
                for (final k in AssignmentKind.values)
                  ButtonSegment(
                      value: k, label: Text(s.assignmentKindLabel(k.name))),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() {
                _kind = v.first;
                _dirty = true;
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              onChanged: (_) => _touch(),
              decoration: InputDecoration(
                  labelText: s.titleLabel, errorText: _titleError),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              onChanged: (_) => _touch(),
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(
                  labelText: s.assignmentTextLabel, errorText: _textError),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _points,
              onChanged: (_) => _touch(),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: s.maxPointsLabel, errorText: _pointsError),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _attachments,
              onChanged: (_) => _touch(),
              decoration: InputDecoration(labelText: s.attachmentsLabel),
            ),
            _dateRow(s, s.dueDateLabel, _due, () async {
              final d = await _pickDate(_due, hour: 23);
              if (d != null) {
                setState(() {
                  _due = d;
                  _dirty = true;
                });
              }
            }, () => setState(() {
                  _due = null;
                  _dirty = true;
                })),
            _dateRow(s, s.openDateLabel, _openAt, () async {
              final d = await _pickDate(_openAt, hour: 9);
              if (d != null) {
                setState(() {
                  _openAt = d;
                  _dirty = true;
                });
              }
            }, () => setState(() {
                  _openAt = null;
                  _dirty = true;
                })),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _save(publish: false),
                    child: Text(s.saveDraft),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(publish: true),
                    child: Text(s.publishNow),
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
