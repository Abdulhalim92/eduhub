import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/tabbed_shell.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'assignment_editor_screen.dart';
import 'assignment_review_section.dart';
import 'materials_item_tile.dart';

/// Карточка задания: условие, сроки, счётчики прогресса и список сдач с оценкой.
class AssignmentDetailScreen extends StatefulWidget {
  const AssignmentDetailScreen({
    super.key,
    required this.appState,
    required this.item,
    required this.topic,
    required this.progress,
  });

  final AppState appState;
  final ContentItem item;
  final Topic topic;
  final ItemProgress progress;

  @override
  State<AssignmentDetailScreen> createState() => _AssignmentDetailScreenState();
}

class _AssignmentDetailScreenState extends State<AssignmentDetailScreen> {
  late ContentItem _item = widget.item;
  late ItemProgress _progress = widget.progress;
  List<AssignmentSubmission> _subs = const [];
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
      final r = await widget.appState.materials.submissions(_item.id);
      if (!mounted) return;
      final graded = r.where((e) => e.isGraded).length;
      setState(() {
        _subs = r;
        _progress = ItemProgress(
          total: _progress.total,
          opened: _progress.opened,
          submitted: r.length,
          graded: graded,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _grade(AssignmentSubmission sub) async {
    final g = await showAssignmentGradeDialog(context, widget.appState,
        submission: sub, maxPoints: _item.maxPoints);
    if (g != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.of(context).gradeSaved)));
      _load();
    }
  }

  Future<void> _edit() async {
    final saved = await pushFullScreen<ContentItem>(
      context,
      (_) => AssignmentEditorScreen(
          appState: widget.appState, topic: widget.topic, existing: _item),
    );
    if (saved != null && mounted) setState(() => _item = saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final i = _item;
    return Scaffold(
      appBar: AppBar(
        title: Text(i.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
              tooltip: s.actionEdit,
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${s.assignmentKindLabel(i.assignmentKind?.name ?? 'homework')} · ${s.publishStatusLabel(i.status.name)}'
              '${i.dueAt == null ? '' : ' · ${s.dueOn(s.formatDate(i.dueAt!))}'}'
              ' · ${s.maxPointsLabel}: ${i.maxPoints}',
              style: const TextStyle(color: LiniyaColors.slate500),
            ),
            const SizedBox(height: 8),
            Text(i.text),
            if (i.attachments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, children: [
                for (final a in i.attachments)
                  Chip(
                      avatar: const Icon(Icons.attach_file, size: 16),
                      label: Text(a)),
              ]),
            ],
            const SizedBox(height: 12),
            ProgressSummary(progress: _progress, showSubmission: true),
            const Divider(height: 28),
            Text(s.submissionsTitle,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (_loading && _subs.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Column(children: [
                Text(formatUserError(_error!, s),
                    style: const TextStyle(color: LiniyaColors.red700)),
                TextButton(onPressed: _load, child: Text(s.retry)),
              ])
            else if (_subs.isEmpty)
              EmptyStateIllustration(
                  title: s.noSubmissions, subtitle: s.contentEmptyHint)
            else
              for (final sub in _subs)
                Card(
                  child: ListTile(
                    key: ValueKey('submission-${sub.id}'),
                    title: Text(sub.studentName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${s.formatDateTime(sub.submittedAt)}'
                      '${sub.comment.isEmpty ? '' : '\n${sub.comment}'}',
                    ),
                    isThreeLine: sub.comment.isNotEmpty,
                    trailing: sub.isGraded
                        ? Text(s.pointsOf(sub.points!, i.maxPoints),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: LiniyaColors.emerald700))
                        : FilledButton.tonal(
                            onPressed: () => _grade(sub),
                            child: Text(s.waitingReview)),
                    onTap: () => _grade(sub),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
