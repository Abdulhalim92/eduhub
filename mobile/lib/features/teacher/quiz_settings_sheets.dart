import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'materials_edu_style.dart';

/// Использование теста курса в конкретной группе и уроке.
class CourseTestUse {
  const CourseTestUse({
    required this.group,
    required this.topic,
    required this.item,
  });

  final TeacherGroup group;
  final Topic topic;
  final ContentItem item;
}

String _isoToProtoDate(String? iso) {
  if (iso == null || iso.isEmpty) return '11.12.2026';
  final p = iso.split('-');
  if (p.length == 3 && p[0].length == 4) {
    return '${p[2].padLeft(2, '0')}.${p[1].padLeft(2, '0')}.${p[0]}';
  }
  return iso;
}

String _shiftProtoDate(String val, int delta, String? topicIsoDate) {
  final base = val.isNotEmpty ? val : _isoToProtoDate(topicIsoDate);
  final p = base.split('.');
  if (p.length != 3) return base;
  final d = int.tryParse(p[0]) ?? 11;
  final m = int.tryParse(p[1]) ?? 12;
  final y = int.tryParse(p[2]) ?? 2026;
  final dt = DateTime(y, m, d).add(Duration(days: delta));
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$dd.$mm.${dt.year}';
}

/// Шторка настроек выдачи теста конкретной группе (даты, попытки, проходной балл, копия для группы).
/// Возвращает `true`, если настройки были изменены.
Future<bool?> showQuizGroupSettingsSheet(
  BuildContext context,
  AppState app, {
  required Topic topic,
  required ContentItem item,
  Course? sourceCourse,
  bool fromCourse = false,
  VoidCallback? onBackToCourse,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _QuizGroupSettingsSheet(
      app: app,
      topic: topic,
      item: item,
      sourceCourse: sourceCourse,
      fromCourse: fromCourse,
      onBackToCourse: onBackToCourse,
    ),
  );
}

class _QuizGroupSettingsSheet extends StatefulWidget {
  const _QuizGroupSettingsSheet({
    required this.app,
    required this.topic,
    required this.item,
    this.sourceCourse,
    this.fromCourse = false,
    this.onBackToCourse,
  });

  final AppState app;
  final Topic topic;
  final ContentItem item;
  final Course? sourceCourse;
  final bool fromCourse;
  final VoidCallback? onBackToCourse;

  @override
  State<_QuizGroupSettingsSheet> createState() =>
      _QuizGroupSettingsSheetState();
}

class _QuizGroupSettingsSheetState extends State<_QuizGroupSettingsSheet> {
  late QuizGroupConfig _cfg = widget.item.quizConfig ??
      const QuizGroupConfig(
        openDate: '',
        closeDate: '',
        attempts: 2,
        passPct: 60,
      );
  late bool _isCopy = widget.item.isQuizCopy;
  bool _saving = false;
  bool _toggledCopy = false;

  Future<void> _toggleCopy() async {
    final s = L10n.of(context);
    final next = !_isCopy;
    setState(() => _saving = true);
    try {
      await widget.app.materials.toggleQuizCopy(widget.item.id, next);
      if (!mounted) return;
      setState(() {
        _isCopy = next;
        _toggledCopy = true;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(next
              ? 'Создана копия теста для группы'
              : 'Возвращён общий тест курса'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    setState(() => _saving = true);
    try {
      await widget.app.materials.updateQuizConfig(widget.item.id, _cfg);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final fromCourse = widget.sourceCourse != null;
    final subLine = _isCopy
        ? 'Копия для группы «${widget.topic.groupName}»'
        : fromCourse
            ? 'Из курса «${widget.sourceCourse!.title}» · группа «${widget.topic.groupName}»'
            : 'Собственный тест · группа «${widget.topic.groupName}»';

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {},
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Тест в группе',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (widget.fromCourse &&
                      fromCourse &&
                      widget.onBackToCourse != null)
                    TextButton.icon(
                      key: const Key('qz-back-course'),
                      onPressed: () {
                        Navigator.pop(context, _toggledCopy);
                        widget.onBackToCourse!();
                      },
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('К тесту курса'),
                    ),
                ],
              ),
              Text(
                '${widget.item.title}\n$subLine',
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.inkSubtle,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              _dateRow(
                context,
                label: 'Открыть',
                value: _cfg.openDate,
                decKey: const Key('qz-open-dec'),
                incKey: const Key('qz-open-inc'),
                onStep: (d) => setState(
                  () => _cfg = _cfg.copyWith(
                    openDate: _shiftProtoDate(
                      _cfg.openDate,
                      d,
                      widget.topic.lessonDate,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _dateRow(
                context,
                label: 'Закрыть',
                value: _cfg.closeDate,
                decKey: const Key('qz-close-dec'),
                incKey: const Key('qz-close-inc'),
                onStep: (d) => setState(
                  () => _cfg = _cfg.copyWith(
                    closeDate: _shiftProtoDate(
                      _cfg.closeDate,
                      d,
                      widget.topic.lessonDate,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _segRow(
                context,
                label: 'Попытки',
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1')),
                    ButtonSegment(value: 2, label: Text('2')),
                    ButtonSegment(value: 3, label: Text('3')),
                    ButtonSegment(value: 0, label: Text('∞')),
                  ],
                  selected: {_cfg.attempts},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(
                    () => _cfg = _cfg.copyWith(attempts: v.first),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _segRow(
                context,
                label: 'Проходной балл',
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 50, label: Text('50%')),
                    ButtonSegment(value: 60, label: Text('60%')),
                    ButtonSegment(value: 70, label: Text('70%')),
                    ButtonSegment(value: 80, label: Text('80%')),
                  ],
                  selected: {_cfg.passPct},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(
                    () => _cfg = _cfg.copyWith(passPct: v.first),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Даты, попытки и проходной балл действуют только для этой группы — тест курса остаётся общим.',
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
              if (fromCourse) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: EduStyle.cardDecoration(context, radius: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Копия для группы',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isCopy
                                  ? 'Это копия: вопросы можно менять для этой группы, курс не затрагивается.'
                                  : 'Отвязать тест от курса: вопросы можно будет менять только для этой группы.',
                              style: TextStyle(
                                  fontSize: 11.5, color: context.inkSubtle),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        key: const Key('qz-copy-toggle'),
                        onPressed: _saving ? null : _toggleCopy,
                        icon: Icon(
                          _isCopy ? Icons.link_off : Icons.content_copy,
                          size: 16,
                        ),
                        label: Text(
                          _isCopy ? 'Вернуть общий' : 'Создать копию',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('qz-save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Сохранение…' : 'Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateRow(
    BuildContext context, {
    required String label,
    required String value,
    required Key decKey,
    required Key incKey,
    required void Function(int delta) onStep,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: EduStyle.controlFill(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: EduStyle.controlBorder(context)),
            ),
            child: Row(
              children: [
                IconButton(
                  key: decKey,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onStep(-1),
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                Expanded(
                  child: Text(
                    value.isEmpty ? 'Без даты' : value,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: incKey,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onStep(1),
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _segRow(
    BuildContext context, {
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: context.inkSubtle,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// Шторка настроек общего теста курса (банк, фиксированный/случайные N, список групп).
/// Возвращает `true`, если настройки теста или группы изменились.
Future<bool?> showQuizCourseSettingsSheet(
  BuildContext context,
  AppState app, {
  required Course course,
  required CourseTest test,
  required List<CourseTestUse> uses,
  Future<void> Function(CourseTestUse use)? onOpenGroupUse,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _QuizCourseSettingsSheet(
      app: app,
      course: course,
      test: test,
      uses: uses,
      onOpenGroupUse: onOpenGroupUse,
    ),
  );
}

class _QuizCourseSettingsSheet extends StatefulWidget {
  const _QuizCourseSettingsSheet({
    required this.app,
    required this.course,
    required this.test,
    required this.uses,
    this.onOpenGroupUse,
  });

  final AppState app;
  final Course course;
  final CourseTest test;
  final List<CourseTestUse> uses;
  final Future<void> Function(CourseTestUse use)? onOpenGroupUse;

  @override
  State<_QuizCourseSettingsSheet> createState() =>
      _QuizCourseSettingsSheetState();
}

class _QuizCourseSettingsSheetState extends State<_QuizCourseSettingsSheet> {
  late CourseTest _test = widget.test;
  bool _saving = false;
  bool _changed = false;

  Future<void> _setMode(QuizSelectionMode mode) async {
    if (_test.selectionMode == mode) return;
    final s = L10n.of(context);
    setState(() => _saving = true);
    try {
      final updated = await widget.app.updateCourseTestMode(
        courseId: widget.course.id,
        testId: _test.id,
        selectionMode: mode,
        questionCount: _test.effectiveQuestionCount,
      );
      if (!mounted) return;
      setState(() {
        _test = updated;
        _changed = true;
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = _test.effectiveBankCount;
    final n = _test.effectiveQuestionCount;
    final isRandom = _test.selectionMode == QuizSelectionMode.random;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Тест курса',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${_test.title}\nКурс «${widget.course.title}»',
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.inkSubtle,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Банк вопросов',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.inkSubtle,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: context.infoBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$bank ${EduStyle.plural(bank, 'вопрос', 'вопроса', 'вопросов')}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: context.infoFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Набор',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: context.inkSubtle,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<QuizSelectionMode>(
                segments: [
                  const ButtonSegment(
                    value: QuizSelectionMode.fixed,
                    label: Text('Фиксированный'),
                  ),
                  ButtonSegment(
                    value: QuizSelectionMode.random,
                    label: Text('Случайные $n'),
                  ),
                ],
                selected: {_test.selectionMode},
                showSelectedIcon: false,
                onSelectionChanged:
                    _saving ? null : (v) => _setMode(v.first),
              ),
              const SizedBox(height: 6),
              Text(
                '${isRandom ? 'Каждому ученику достанутся $n случайных вопросов из $bank.' : 'Один и тот же набор из $n вопросов для всех учеников и групп.'} Набор общий для всех групп.',
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
              const SizedBox(height: 16),
              Text(
                'Группы, где используется тест (${widget.uses.length})',
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (widget.uses.isEmpty)
                Text(
                  'Тест пока не используется ни в одной группе.',
                  style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
                )
              else
                DecoratedBox(
                  decoration: EduStyle.cardDecoration(context, radius: 14),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < widget.uses.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: context.hairline),
                          ListTile(
                            dense: true,
                            title: Text(
                              '${widget.uses[i].group.name} · ${widget.uses[i].topic.title}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              EduStyle.quizCfgText(widget.uses[i].item.quizConfig),
                              style: TextStyle(
                                  fontSize: 12, color: context.inkSubtle),
                            ),
                            trailing: const Icon(Icons.chevron_right, size: 18),
                            onTap: () async {
                              final use = widget.uses[i];
                              Navigator.pop(context, _changed);
                              if (widget.onOpenGroupUse != null) {
                                await widget.onOpenGroupUse!(use);
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('qc-done'),
                onPressed: () => Navigator.pop(context, _changed),
                child: const Text('Готово'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
