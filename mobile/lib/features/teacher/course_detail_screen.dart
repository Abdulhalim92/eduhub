import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/grading/quiz_models.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'group_course_widgets.dart';
import 'my_courses_screen.dart';
import 'quiz_builder_screen.dart';

/// Подпись режима проверки теста.
String gradingModeLabel(AppStrings s, GradingMode m) => switch (m) {
      GradingMode.auto => s.gradingAuto,
      GradingMode.manual => s.gradingManual,
      GradingMode.mixed => s.gradingMixed,
    };

/// Карточка курса: материалы, тесты, автор, передача в центр.
/// Копия в каталоге центра открывается только для чтения.
class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen(
      {super.key, required this.appState, required this.course});

  final AppState appState;
  final Course course;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  late Course _course = widget.course;

  Future<void> _reload() async {
    final app = widget.appState;
    final list = _course.isPersonal
        ? await app.listMyCourses()
        : await app.listCenterCourses(_course.centerId!);
    final match = list.where((c) => c.id == _course.id);
    if (match.isNotEmpty && mounted) setState(() => _course = match.first);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addMaterial() async {
    final s = L10n.of(context);
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _AddCourseMaterialSheet(appState: widget.appState, courseId: _course.id),
    );
    if (added == true) {
      await _reload();
      if (mounted) _toast(s.materialAdded);
    }
  }

  Future<void> _addTest() async {
    // Редактор теста: экран с несохранённым вводом, нижнее меню скрыто.
    final created = await pushFullScreen<bool>(
      context,
      (_) => QuizBuilderScreen(appState: widget.appState, course: _course),
    );
    if (created == true) await _reload();
  }

  Future<void> _transfer() async {
    final s = L10n.of(context);
    final already = _course.transfers.map((t) => t.centerId).toSet();
    final options = widget.appState.teaching
        .teacherMemberships()
        .where((m) => !already.contains(m.tenantId))
        .toList();
    if (options.isEmpty) {
      _toast(s.transferNoCenters);
      return;
    }
    final target = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(s.transferChooseCenter,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(s.transferExplain,
                  style: TextStyle(color: ctx.inkSubtle)),
            ),
            for (final m in options)
              ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: Text(m.tenantName),
                onTap: () => Navigator.pop(ctx, m.tenantId),
              ),
          ],
        ),
      ),
    );
    if (target == null || !mounted) return;
    try {
      final updated = await widget.appState
          .transferCourseToCenter(_course.id, target);
      if (!mounted) return;
      setState(() => _course = updated);
      _toast(s.transferDone);
    } catch (e) {
      if (mounted) _toast(formatUserError(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final c = _course;
    final editable = c.isPersonal;
    return Scaffold(
      appBar: AppBar(title: Text(c.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${c.subject} · ${courseLevelLabel(s, c.level)}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (c.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(c.description),
                  ],
                  const SizedBox(height: 6),
                  Text(s.courseAuthor(c.authorName),
                      style: TextStyle(color: context.inkSubtle)),
                  if (c.transfers.isNotEmpty ||
                      c.transferStatus != null ||
                      c.centerName.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final t in c.transfers)
                        TransferBadge(
                            text: s.transferredToCenter(t.centerName)),
                      if (!c.isPersonal) TransferBadge(text: c.centerName),
                      if (c.transferStatus != null)
                        TransferBadge(text: s.transferredFromTeacher),
                    ]),
                  ],
                ],
              ),
            ),
          ),
          if (editable)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: _transfer,
                icon: const Icon(Icons.send_outlined),
                label: Text(s.transferToCenter),
              ),
            ),
          AnimatedBuilder(
            animation: widget.appState,
            builder: (_, __) =>
                CourseGroupsSection(appState: widget.appState, course: c),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(s.courseMaterials,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (editable)
                TextButton.icon(
                  onPressed: _addMaterial,
                  icon: const Icon(Icons.add),
                  label: Text(s.addMaterial),
                ),
            ],
          ),
          if (c.materials.isEmpty)
            Text(s.courseNoMaterials,
                style: TextStyle(color: context.inkSubtle))
          else
            for (final m in c.materials)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(m.title),
                  subtitle: Text('${s.materialKind(m.kind)} · ${m.urlOrSize}'),
                ),
              ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(s.courseTests,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (editable)
                TextButton.icon(
                  onPressed: _addTest,
                  icon: const Icon(Icons.add),
                  label: Text(s.createTest),
                ),
            ],
          ),
          if (c.tests.isEmpty)
            Text(s.courseNoTests,
                style: TextStyle(color: context.inkSubtle))
          else
            for (final t in c.tests)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.quiz_outlined),
                  title: Text(t.title),
                  subtitle: Text(
                      '${s.questionsCount(t.questions.length)} · ${gradingModeLabel(s, t.mode)}'),
                ),
              ),
        ],
      ),
    );
  }
}

class _AddCourseMaterialSheet extends StatefulWidget {
  const _AddCourseMaterialSheet(
      {required this.appState, required this.courseId});

  final AppState appState;
  final int courseId;

  @override
  State<_AddCourseMaterialSheet> createState() =>
      _AddCourseMaterialSheetState();
}

class _AddCourseMaterialSheetState extends State<_AddCourseMaterialSheet> {
  final _title = TextEditingController();
  final _link = TextEditingController();
  String _kind = 'pdf';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.appState.addCourseMaterial(
        courseId: widget.courseId,
        title: _title.text,
        kind: _kind,
        urlOrSize: _link.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserError(e, s);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.addMaterial,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: s.materialTitleLabel),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: InputDecoration(labelText: s.materialKindLabel),
              items: [
                for (final k in const ['pdf', 'video', 'slides', 'plan', 'text'])
                  DropdownMenuItem(value: k, child: Text(s.materialKind(k))),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'pdf'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _link,
              decoration: InputDecoration(
                labelText: s.materialLinkLabel,
                helperText: s.materialFilePlaceholderHint,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: context.dangerFg)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
