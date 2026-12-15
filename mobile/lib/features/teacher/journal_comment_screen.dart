import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'behavior_tags.dart';
import 'journal_student_row.dart';

/// Комментарий к ученику (эскиз Comment): теги «Что получилось» / «Что мешало»,
/// оценка за урок, свой текст и пояснение про уведомление родителю.
/// Возвращает обновлённый [AttendanceEntry] или null (если закрыт без сохранения).
///
/// Оценка: для 5-балльной шкалы кнопки 1–5, для 100-балльной числовое поле.
/// Тип оценки, проверка ДЗ и «Сообщить администрации центра» вынесены в
/// «Дополнительно». Замечание в тегах ставит сигнал центру автоматически.
class StudentCommentScreen extends StatefulWidget {
  const StudentCommentScreen({
    super.key,
    required this.entry,
    required this.groupName,
    required this.gradeScale,
  });

  final AttendanceEntry entry;
  final String groupName;
  final int gradeScale;

  @override
  State<StudentCommentScreen> createState() => _StudentCommentScreenState();
}

class _StudentCommentScreenState extends State<StudentCommentScreen> {
  late final TextEditingController _commentCtrl;
  late final TextEditingController _gradeCtrl;
  late List<String> _tags;
  int? _grade;
  late GradeKind _gradeKind;
  late HomeworkStatus _hwStatus;
  late bool _reportToCenter;
  String? _gradeError;
  bool _changed = false;

  bool get _fiveScale => widget.gradeScale == 5;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _commentCtrl = TextEditingController(text: e.comment);
    _gradeCtrl =
        TextEditingController(text: e.grade != null ? '${e.grade}' : '');
    _tags = parseBehaviorTags(e.tags);
    _grade = e.grade;
    _gradeKind = e.gradeKind;
    _hwStatus = e.hwStatus;
    _reportToCenter = e.reportToCenter;
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _gradeCtrl.dispose();
    super.dispose();
  }

  void _toggleTag(String tag) {
    setState(() {
      _changed = true;
      if (_tags.contains(tag)) {
        _tags.remove(tag);
      } else {
        _tags.add(tag);
        // Замечание сразу ставит сигнал центру (можно снять в «Дополнительно»).
        if (isWarningBehaviorTag(tag)) _reportToCenter = true;
      }
    });
  }

  void _save() {
    final s = L10n.of(context);
    int? grade = _grade;
    if (!_fiveScale) {
      final raw = _gradeCtrl.text.trim();
      grade = raw.isEmpty ? null : int.tryParse(raw);
      if (raw.isNotEmpty &&
          (grade == null || grade < 0 || grade > widget.gradeScale)) {
        setState(() =>
            _gradeError = '${s.commentGradeError} (0..${widget.gradeScale})');
        return;
      }
    }
    Navigator.of(context).pop(
      widget.entry.copyWith(
        grade: grade,
        clearGrade: grade == null,
        gradeKind: _gradeKind,
        hwStatus: _hwStatus,
        tags: _tags.join(', '),
        comment: _commentCtrl.text.trim(),
        reportToCenter: _reportToCenter,
      ),
    );
  }

  Future<void> _confirmDiscard() async {
    final s = L10n.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.unsavedChangesTitle),
        content: Text(s.unsavedChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.stay),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.discardAndExit),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _changed = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final e = widget.entry;
    final statusLine = e.status == AttendanceStatus.late && e.lateMin > 0
        ? '${s.attLateFull} · ${s.lateChip(e.lateMin)}'
        : attendanceFullLabel(s, e.status);
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LiniyaMintHeader(
              title: e.name,
              onBack: () => Navigator.of(context).maybePop(),
              extra: Row(
                children: [
                  LiniyaAvatar(name: e.name, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${widget.groupName} · $statusLine',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.onHeaderMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  _label(context, s.commentWhatWorked, context.successFg),
                  _tagWrap(context, s, kPositiveBehaviorTags),
                  const SizedBox(height: 14),
                  _label(context, s.commentWhatHindered, context.warningFg),
                  _tagWrap(context, s, kWarningBehaviorTags),
                  const SizedBox(height: 16),
                  _label(context, s.commentLessonGrade, context.ink),
                  if (_fiveScale) _gradeBoxes(context) else _gradeField(s),
                  const SizedBox(height: 16),
                  _label(context, s.commentOwn, context.inkSubtle, size: 13),
                  TextField(
                    key: const Key('commentText'),
                    controller: _commentCtrl,
                    minLines: 3,
                    maxLines: 5,
                    onChanged: (_) => _changed = true,
                    decoration: InputDecoration(
                      hintText: s.commentHint,
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: context.hairline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: context.hairline),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.commentParentNotice,
                    key: const Key('commentParentNotice'),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: context.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _moreOptions(context, s),
                ],
              ),
            ),
            LiniyaActionBar(
              children: [
                LiniyaButton(
                  key: const Key('commentSave'),
                  label: s.save,
                  expanded: true,
                  onPressed: _save,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text, Color color,
      {double size = 14}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _tagWrap(BuildContext context, AppStrings s, List<String> tags) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in tags)
          LiniyaPillChip(
            key: Key('tag-$t'),
            label: s.behaviorTagLabel(t),
            selected: _tags.contains(t),
            onTap: () => _toggleTag(t),
          ),
      ],
    );
  }

  Widget _gradeBoxes(BuildContext context) {
    return Row(
      children: [
        for (var g = 1; g <= 5; g++) ...[
          if (g > 1) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: _grade == g,
              label: '$g',
              excludeSemantics: true,
              child: Material(
                color: _grade == g
                    ? context.accent
                    : Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('grade-$g'),
                  onTap: () => setState(() {
                    _changed = true;
                    _grade = _grade == g ? null : g;
                  }),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _grade == g ? context.accent : context.hairline,
                      ),
                    ),
                    child: Text(
                      '$g',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _grade == g
                            ? Theme.of(context).colorScheme.onPrimary
                            : context.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _gradeField(AppStrings s) {
    return TextField(
      key: const Key('gradeField'),
      controller: _gradeCtrl,
      keyboardType: TextInputType.number,
      onChanged: (_) => _changed = true,
      decoration: InputDecoration(
        labelText: '${s.gradeLabel} (0..${widget.gradeScale})',
        errorText: _gradeError,
      ),
    );
  }

  Widget _moreOptions(BuildContext context, AppStrings s) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: const Key('commentMoreOptions'),
        tilePadding: EdgeInsets.zero,
        title: Text(
          s.commentMoreOptions,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: context.ink,
          ),
        ),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.commentGradeKind,
              style: TextStyle(fontSize: 12.5, color: context.inkSubtle)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in [
                (GradeKind.lesson, s.kindLesson),
                (GradeKind.homework, s.kindHomework),
                (GradeKind.exam, s.kindExam),
              ])
                LiniyaPillChip(
                  label: item.$2,
                  selected: _gradeKind == item.$1,
                  onTap: () => setState(() {
                    _changed = true;
                    _gradeKind = item.$1;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(s.commentHwCheck,
              style: TextStyle(fontSize: 12.5, color: context.inkSubtle)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in [
                (HomeworkStatus.none, s.hwNone),
                (HomeworkStatus.done, s.hwDone),
                (HomeworkStatus.partial, s.hwPartial),
                (HomeworkStatus.notDone, s.hwNotDone),
              ])
                LiniyaPillChip(
                  label: item.$2,
                  selected: _hwStatus == item.$1,
                  onTap: () => setState(() {
                    _changed = true;
                    _hwStatus = item.$1;
                    if (item.$1 == HomeworkStatus.notDone) {
                      _reportToCenter = true;
                    }
                  }),
                ),
            ],
          ),
          SwitchListTile(
            key: const Key('commentReportCenter'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.commentReportCenter,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              s.commentReportCenterHint,
              style: const TextStyle(fontSize: 12),
            ),
            value: _reportToCenter,
            onChanged: (v) => setState(() {
              _changed = true;
              _reportToCenter = v;
            }),
          ),
        ],
      ),
    );
  }
}
