import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_form_screen.dart';

/// Экран «Новый курс» (эскиз `CourseNew`): название, предмет, уровень,
/// описание. Курс создаётся личным и попадает в «Мои курсы»; потом его можно
/// привязать к группе или передать в центр. Закрывается созданным курсом или `null`.
class CourseCreateScreen extends StatefulWidget {
  const CourseCreateScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<CourseCreateScreen> createState() => _CourseCreateScreenState();
}

class _CourseCreateScreenState extends State<CourseCreateScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _subject = TextEditingController();
  String _level = 'beginner';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = await widget.appState.createCourse(
        title: _title.text,
        description: _desc.text,
        subject: _subject.text,
        level: _level,
      );
      if (mounted) Navigator.of(context).pop<Course>(c);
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
    final levels = <(String, String)>[
      ('beginner', s.levelBeginner),
      ('intermediate', s.levelIntermediate),
      ('advanced', s.levelAdvanced),
    ];
    return MaterialsFormScreen(
      title: s.matNewCourse,
      actions: [
        LiniyaButton(
          key: const Key('cc-save'),
          label: s.createCourse,
          icon: Icons.add,
          expanded: true,
          loading: _saving,
          onPressed: _save,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.courseTitleLabel),
        TextField(key: const Key('cc-title'), controller: _title),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.courseSubjectLabel),
        TextField(key: const Key('cc-subject'), controller: _subject),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.matCourseLevel),
        LiniyaPillChipRow(chips: [
          for (final (value, label) in levels)
            LiniyaPillChip(
              key: ValueKey('cc-level-$value'),
              label: label,
              selected: _level == value,
              onTap: () => setState(() => _level = value),
            ),
        ]),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.courseDescriptionLabel),
        TextField(
          key: const Key('cc-desc'),
          controller: _desc,
          maxLines: 3,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: context.dangerFg)),
        ],
        const SizedBox(height: 16),
        MaterialsNote(text: s.matCourseNote),
      ],
    );
  }
}
