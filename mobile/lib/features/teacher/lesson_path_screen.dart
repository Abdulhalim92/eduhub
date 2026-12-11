import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../app/widgets/lesson_path_view.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/gamification/lesson_path_logic.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'assignment_detail_screen.dart';
import 'material_detail_screen.dart';
import 'materials_item_tile.dart';
import 'student_preview_screen.dart';

/// Карта «Пути уроков» выбранной группы для преподавателя:
/// юниты курса, последовательное открытие, статистика сдачи и быстрые переходы в детали/проверку.
class TeacherLessonPathScreen extends StatefulWidget {
  const TeacherLessonPathScreen({
    super.key,
    required this.appState,
    this.initialGroupId,
  });

  final AppState appState;
  final int? initialGroupId;

  @override
  State<TeacherLessonPathScreen> createState() =>
      _TeacherLessonPathScreenState();
}

class _TeacherLessonPathScreenState extends State<TeacherLessonPathScreen> {
  int? _groupId;
  List<Topic> _topics = const [];
  Map<int, ItemProgress> _progress = const {};
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;

  AppState get _app => widget.appState;

  @override
  void initState() {
    super.initState();
    final groups = _app.groups;
    _groupId = widget.initialGroupId ??
        (groups.isNotEmpty ? groups.first.id : null);
    _load();
  }

  Future<void> _load() async {
    final gid = _groupId;
    if (gid == null) {
      setState(() {
        _loading = false;
        _topics = const [];
        _progress = const {};
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _app.materials.topics(groupId: gid),
        _app.materials.page(
          ContentQuery(groupId: gid),
          page: 1,
          pageSize: 500,
        ),
      ]);
      if (!mounted) return;
      final topics = results[0] as List<Topic>;
      final page = results[1] as ContentPage;
      setState(() {
        _notAvailable = false;
        _topics = topics;
        _progress = page.progress;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.isNotAvailable) {
          _notAvailable = true;
        } else {
          _error = e;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleSequential(Topic topic, bool next) async {
    final s = L10n.of(context);
    try {
      await _app.materials.updateTopic(topic.id, sequentialUnlock: next);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserError(e, s))),
      );
    }
  }

  Future<void> _openNodeSheet(PathUnit unit, PathNode node) async {
    final item = node.item;
    final progress = node.progress ?? ItemProgress.zero;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final s = L10n.of(ctx);
        final cs = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: ctx.infoBg,
                      child: Icon(
                        contentIcon(item),
                        color: ctx.infoFg,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                            ),
                          ),
                          Text(
                            '${unit.topic.title} · ${unit.topic.groupName}',
                            style: TextStyle(fontSize: 12, color: ctx.inkSubtle),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (progress.total > 0) ...[
                  ProgressSummary(
                    progress: progress,
                    showSubmission: item.kind != ContentKind.material,
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  '${s.teacherChangeStatusTitle}: ${s.publishStatusLabel(item.status.name)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ctx.inkSubtle,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final st in PublishStatus.values)
                      ChoiceChip(
                        key: ValueKey('teacher-path-status-${st.name}'),
                        label: Text(s.publishStatusLabel(st.name)),
                        selected: item.status == st,
                        onSelected: item.status == st
                            ? null
                            : (_) async {
                                Navigator.pop(ctx);
                                await _setStatus(item, st);
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  key: const Key('teacher-path-open-details'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openDetails(unit.topic, item, progress);
                  },
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(s.teacherOpenDetailsBtn),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _setStatus(ContentItem item, PublishStatus st) async {
    final s = L10n.of(context);
    try {
      await _app.materials.setStatus(item.id, st);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserError(e, s))),
      );
    }
  }

  Future<void> _openDetails(
    Topic topic,
    ContentItem item,
    ItemProgress progress,
  ) async {
    if (item.kind == ContentKind.assignment) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AssignmentDetailScreen(
            appState: _app,
            item: item,
            topic: topic,
            progress: progress,
          ),
        ),
      );
      if (mounted) _load();
    } else if (item.kind == ContentKind.material) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              MaterialDetailScreen(appState: _app, itemId: item.id),
        ),
      );
      if (mounted) _load();
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => StudentPreviewScreen(topic: topic),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final groups = _app.groups;
    final summary = LessonPathEngine.buildTeacherPath(
      topics: _topics,
      progressByItemId: _progress,
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.teacherPathTitle)),
      body: Column(
        children: [
          if (groups.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final g in groups)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: ValueKey('teacher-path-group-${g.id}'),
                          label: Text(g.name),
                          selected: _groupId == g.id,
                          showCheckmark: false,
                          selectedColor: cs.primary,
                          backgroundColor: cs.surface,
                          labelStyle: TextStyle(
                            color:
                                _groupId == g.id ? cs.onPrimary : context.ink,
                            fontWeight: _groupId == g.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          onSelected: (_) {
                            if (_groupId == g.id) return;
                            setState(() => _groupId = g.id);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _body(s, summary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(AppStrings s, CoursePathSummary summary) {
    if (_loading) {
      return ListView(
        children: const [
          Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    if (_notAvailable) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EmptyStateIllustration(
            title: s.teacherPathTitle,
            subtitle: s.featureNotAvailable,
          ),
        ],
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            formatUserError(_error!, s),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.dangerFg),
          ),
          Center(
            child: TextButton(onPressed: _load, child: Text(s.retry)),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        LessonPathCanvas(
          summary: summary,
          isTeacher: true,
          onNodeTap: _openNodeSheet,
          onToggleSequential: _toggleSequential,
          onPreviewTopic: (t) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => StudentPreviewScreen(topic: t),
            ),
          ),
        ),
      ],
    );
  }
}
