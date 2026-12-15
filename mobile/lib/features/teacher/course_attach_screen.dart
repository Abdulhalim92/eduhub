import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_form_screen.dart';

/// Группа, к которой можно привязать курс, вместе с центром (BR-042).
class CourseAttachOption {
  const CourseAttachOption({
    required this.centerId,
    required this.centerName,
    required this.group,
  });

  final int centerId;
  final String centerName;
  final TeacherGroup group;
}

/// Экран «Привязать к группе» (эскиз `AttachGroup`): список групп с выбором,
/// предупреждение о видимости материалов и аудите, кнопка «Привязать» /
/// «Заменить курс». Правила не менялись: личный курс — любая группа любого
/// центра преподавателя, курс центра — только группы этого центра; к группе
/// прикрепляется один курс, прежний открепляется одним действием.
///
/// Закрывается результатом — `id` группы, к которой привязан курс, или `null`.
class CourseAttachScreen extends StatefulWidget {
  const CourseAttachScreen({
    super.key,
    required this.appState,
    required this.course,
  });

  final AppState appState;
  final Course course;

  @override
  State<CourseAttachScreen> createState() => _CourseAttachScreenState();
}

class _CourseAttachScreenState extends State<CourseAttachScreen> {
  List<CourseAttachOption>? _options;
  Object? _error;
  int? _selectedGroupId;
  bool _saving = false;

  AppState get _app => widget.appState;
  Course get _course => widget.course;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final options = <CourseAttachOption>[];
    try {
      if (_course.isPersonal) {
        for (final cg in await _app.teaching.groupsAcrossCenters()) {
          for (final g in cg.groups) {
            options.add(CourseAttachOption(
              centerId: cg.centerId,
              centerName: cg.centerName,
              group: g,
            ));
          }
        }
      } else if (_course.centerId != null) {
        for (final g in await _app.teaching.groupsOf(_course.centerId!)) {
          options.add(CourseAttachOption(
            centerId: _course.centerId!,
            centerName: _course.centerName,
            group: g,
          ));
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    if (mounted) setState(() => _options = options);
  }

  CourseAttachOption? get _picked => _options
      ?.where((o) => o.group.id == _selectedGroupId)
      .cast<CourseAttachOption?>()
      .firstOrNull;

  Future<void> _attach(CourseAttachOption picked) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      if (_app.session?.tenantId != picked.centerId) {
        await _app.switchTeacherCenter(picked.centerId);
      }
      await _app.setGroupCourse(
        groupId: picked.group.id,
        courseId: _course.id,
      );
      messenger.showSnackBar(SnackBar(
        content: Text(s.matAttachedSnack(_course.title, picked.group.name)),
      ));
      // После смены центра оболочка пересобирается и этот экран уже закрыт.
      if (mounted) Navigator.of(context).pop(picked.group.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  String _subtitleFor(AppStrings s, CourseAttachOption o) {
    final status = !o.group.hasCourse
        ? s.matAttachNoCourse
        : o.group.courseId == _course.id
            ? s.matAttachAlready
            : s.matAttachCurrent(o.group.course);
    return _course.isPersonal ? '${o.centerName} · $status' : status;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final options = _options;
    final picked = _picked;
    final oldTitle = picked != null &&
            picked.group.hasCourse &&
            picked.group.courseId != _course.id
        ? picked.group.course
        : null;

    final List<Widget> body;
    if (_error != null) {
      body = [
        Text(formatUserError(_error!, s),
            style: TextStyle(color: context.dangerFg)),
        TextButton(onPressed: _load, child: Text(s.retry)),
      ];
    } else if (options == null) {
      body = const [
        Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    } else {
      body = [
        Text(
          s.matAttachIntro,
          style:
              TextStyle(fontSize: 13, height: 1.35, color: context.inkSubtle),
        ),
        const SizedBox(height: 12),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              s.matAttachNoGroups,
              style: TextStyle(fontSize: 13, color: context.inkSubtle),
            ),
          )
        else
          for (final o in options)
            KeyedSubtree(
              key: ValueKey('att-group-${o.group.id}'),
              child: MaterialsChoiceTile(
                title: o.group.name,
                subtitle: _subtitleFor(s, o),
                selected: o.group.id == _selectedGroupId,
                onTap: () => setState(() => _selectedGroupId = o.group.id),
              ),
            ),
        const SizedBox(height: 4),
        if (oldTitle != null) ...[
          MaterialsNote(
            text: s.matAttachReplaceWarning(oldTitle),
            icon: Icons.warning_amber_rounded,
            warning: true,
          ),
          const SizedBox(height: 8),
        ],
        MaterialsNote(
          text: s.matAttachVisibility,
          icon: Icons.visibility_outlined,
        ),
      ];
    }

    return MaterialsFormScreen(
      title: s.matAttachToGroup,
      subtitle: _course.title,
      actions: [
        LiniyaButton(
          key: const Key('att-go'),
          label: oldTitle != null ? s.matAttachReplace : s.matAttachGo,
          icon: Icons.link,
          expanded: true,
          loading: _saving,
          onPressed: picked == null ? null : () => _attach(picked),
        ),
      ],
      children: body,
    );
  }
}
