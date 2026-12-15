import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_form_screen.dart';

/// Экран «Новый раздел» (эскиз `AddSection`): название раздела и, по желанию,
/// первый урок с длительностью. Раздел сразу виден в структуре курса. Закрывается
/// `true`, если раздел добавлен.
class CourseSectionScreen extends StatefulWidget {
  const CourseSectionScreen({
    super.key,
    required this.appState,
    required this.course,
  });

  final AppState appState;
  final Course course;

  @override
  State<CourseSectionScreen> createState() => _CourseSectionScreenState();
}

class _CourseSectionScreenState extends State<CourseSectionScreen> {
  final _title = TextEditingController();
  final _lesson = TextEditingController();
  final _dur = TextEditingController(text: '45');
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _lesson.dispose();
    _dur.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final section = await widget.appState.addCourseSection(
        courseId: widget.course.id,
        title: title,
      );
      final lessonTitle = _lesson.text.trim();
      if (lessonTitle.isNotEmpty) {
        final min = (int.tryParse(_dur.text.trim()) ?? 45).clamp(1, 240);
        await widget.appState.addCourseLesson(
          courseId: widget.course.id,
          sectionId: section.id,
          title: lessonTitle,
          dur: '$min мин',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return MaterialsFormScreen(
      title: s.matNewSection,
      subtitle: widget.course.title,
      actions: [
        LiniyaButton(
          key: const Key('as-save'),
          label: s.matAddSectionGo,
          icon: Icons.add,
          expanded: true,
          loading: _saving,
          onPressed: _save,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.matSectionName),
        TextField(
          key: const Key('as-title'),
          controller: _title,
          autofocus: true,
          decoration: InputDecoration(hintText: s.matSectionNameHint),
        ),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.matFirstLesson),
        TextField(
          key: const Key('as-lesson'),
          controller: _lesson,
          decoration: InputDecoration(hintText: s.matFirstLessonHint),
        ),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.matDurationMin),
        TextField(
          key: const Key('as-dur'),
          controller: _dur,
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 16),
        MaterialsNote(text: s.matSectionNote),
      ],
    );
  }
}
