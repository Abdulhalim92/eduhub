import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/group_stats.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// Блок в нижней части мятной шапки карточки группы: обложка 72×72, расписание
/// и метки «Курс: …», «N учеников», шкала оценок (эскиз GroupDetail).
class GroupHeaderInfo extends StatelessWidget {
  const GroupHeaderInfo({super.key, required this.group});

  final TeacherGroup group;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final g = group;
    return Row(
      children: [
        CourseCover(
          subject: '${g.name} ${g.course}',
          size: 72,
          radius: 20,
          semanticLabel: g.course,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${g.scheduleLabel} · ${g.startTime}–${g.endTime}',
                style: TextStyle(fontSize: 13, color: context.onHeaderMuted),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (g.hasCourse)
                    _chip(context, s.groupCourseLine(g.course), accent: true),
                  _chip(context, s.studentsCount(g.membersCount)),
                  _chip(context, s.gradeScaleChip(g.gradeScale)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(BuildContext context, String text, {bool accent = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color:
            accent ? context.successBg : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: accent ? context.successFg : context.inkSubtle,
        ),
      ),
    );
  }
}

/// Кнопки «Открыть журнал» и «Оценки» над списком учеников.
class GroupActionButtons extends StatelessWidget {
  const GroupActionButtons({
    super.key,
    required this.onOpenJournal,
    required this.onOpenGrades,
    this.busy = false,
  });

  final VoidCallback onOpenJournal;
  final VoidCallback onOpenGrades;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Row(
      children: [
        Expanded(
          child: LiniyaButton(
            key: const Key('groupOpenJournal'),
            label: s.groupJournalShort,
            icon: Icons.menu_book_rounded,
            expanded: true,
            onPressed: busy ? null : onOpenJournal,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: LiniyaButton.secondary(
            key: const Key('groupOpenGrades'),
            label: s.gradesAction,
            expanded: true,
            onPressed: onOpenGrades,
          ),
        ),
      ],
    );
  }
}

/// Строка ученика в карточке группы: цветной аватар, имя, баланс баллов,
/// полоска и процент посещаемости, кнопка быстрого начисления баллов.
/// Нажатие на строку открывает карточку ученика.
class GroupRosterRow extends StatelessWidget {
  const GroupRosterRow({
    super.key,
    required this.student,
    required this.attendancePct,
    required this.onTap,
    required this.onGrantPoints,
  });

  final GroupStudent student;

  /// null — истории ещё нет (грузится или занятий не было).
  final int? attendancePct;
  final VoidCallback onTap;
  final VoidCallback onGrantPoints;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final pct = attendancePct;
    final good = pct == null || pct >= 75;
    final tone = good ? context.successFg : context.warningFg;
    return LiniyaCard(
      key: Key('rosterRow-${student.id}'),
      onTap: onTap,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      child: Row(
        children: [
          LiniyaAvatar(name: student.name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.ink,
                  ),
                ),
                Text(
                  s.studentPointsLine(student.coin),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.successFg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
            child: LiniyaProgressBar(
              value: pct == null ? 0 : pct / 100,
              height: 8,
              color: tone,
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              pct == null ? s.noAttendanceData : '$pct%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: pct == null ? context.inkSubtle : tone,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ),
          IconButton(
            onPressed: onGrantPoints,
            tooltip: s.grantPoints,
            icon: Icon(Icons.stars_rounded, color: context.accent),
          ),
        ],
      ),
    );
  }
}

/// Итоги посещаемости ученика по истории группы (для строки ростера).
int? rosterAttendance(List<LessonDetail>? history, GroupStudent st) {
  if (history == null) return null;
  return computeStudentStats(history, studentId: st.id, name: st.name)
      .attendancePct;
}
