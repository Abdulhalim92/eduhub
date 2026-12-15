import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'behavior_tags.dart';

/// Цвет акцента статуса посещаемости: полоса слева и рамка выбранной кнопки.
Color attendanceAccent(BuildContext context, AttendanceStatus status) {
  switch (status) {
    case AttendanceStatus.present:
      return context.accent;
    case AttendanceStatus.late:
      return LiniyaColors.amberStripe;
    case AttendanceStatus.absent:
      return LiniyaColors.red600;
    case AttendanceStatus.excused:
      return LiniyaColors.blue500;
  }
}

IconData attendanceIcon(AttendanceStatus status) {
  switch (status) {
    case AttendanceStatus.present:
      return Icons.check_rounded;
    case AttendanceStatus.late:
      return Icons.schedule_rounded;
    case AttendanceStatus.absent:
      return Icons.close_rounded;
    case AttendanceStatus.excused:
      return Icons.description_outlined;
  }
}

String attendanceFullLabel(AppStrings s, AttendanceStatus status) {
  switch (status) {
    case AttendanceStatus.present:
      return s.attPresentFull;
    case AttendanceStatus.late:
      return s.attLateFull;
    case AttendanceStatus.absent:
      return s.attAbsentFull;
    case AttendanceStatus.excused:
      return s.attExcusedFull;
  }
}

/// Кнопка статуса 44×44 (Присутствовал / Опоздал / Пропустил без причины /
/// Уважительная причина). Выбранная окрашена в цвет статуса.
class AttendanceStatusButton extends StatelessWidget {
  const AttendanceStatusButton({
    super.key,
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final AttendanceStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final accent = attendanceAccent(context, status);
    final (bg, fg) = switch (status) {
      AttendanceStatus.present => (
          context.accent,
          Theme.of(context).colorScheme.onPrimary,
        ),
      AttendanceStatus.late => (context.warningBg, context.warningFg),
      AttendanceStatus.absent => (context.dangerBg, context.dangerFg),
      AttendanceStatus.excused => (context.blueBg, context.blueFg),
    };
    final label = attendanceFullLabel(s, status);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: selected ? bg : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? accent : context.hairline,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Icon(
                attendanceIcon(status),
                size: 22,
                color: selected ? fg : context.inkSubtle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Строка ученика в журнале (эскиз Journal): цветная полоса статуса, имя,
/// четыре кнопки статуса, строка тегов / оценки и ссылка «+ Комментарий» /
/// «Изменить».
class JournalStudentRow extends StatelessWidget {
  const JournalStudentRow({
    super.key,
    required this.entry,
    required this.onStatus,
    required this.onComment,
    required this.onPoints,
    this.selectionMode = false,
    this.selected = false,
    this.onSelectChanged,
  });

  final AttendanceEntry entry;

  /// Нажатие на кнопку статуса. «Опоздал» тоже приходит сюда: экран сам спросит минуты.
  final ValueChanged<AttendanceStatus> onStatus;
  final VoidCallback onComment;
  final VoidCallback onPoints;
  final bool selectionMode;
  final bool selected;
  final ValueChanged<bool>? onSelectChanged;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final tags = parseBehaviorTags(entry.tags);
    final hasComment = tags.isNotEmpty ||
        entry.comment.trim().isNotEmpty ||
        entry.grade != null ||
        entry.hwStatus != HomeworkStatus.none;
    final accent = attendanceAccent(context, entry.status);
    final note = switch (entry.status) {
      AttendanceStatus.absent => s.absentNote,
      AttendanceStatus.excused => s.excusedNote,
      _ => null,
    };
    final chips = <Widget>[
      if (entry.status == AttendanceStatus.late && entry.lateMin > 0)
        _chip(s.lateChip(entry.lateMin), context.warningBg, context.warningFg),
      if (entry.grade != null)
        _chip(s.gradeChip(entry.grade!), context.altSurface, context.ink),
      if (entry.hwStatus != HomeworkStatus.none)
        _hwChip(context, s, entry.hwStatus),
      for (final t in tags)
        isWarningBehaviorTag(t)
            ? _chip(s.behaviorTagLabel(t), context.warningBg, context.warningFg)
            : _chip(s.behaviorTagLabel(t),
                context.successBg.withValues(alpha: 0.7), context.successFg),
    ];
    return LiniyaCard(
      key: Key('journalRow-${entry.studentId}'),
      radius: LiniyaRadii.cardLarge,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      borderColor: entry.status == AttendanceStatus.present ||
              entry.status == AttendanceStatus.excused
          ? null
          : accent.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (selectionMode)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 24,
                    child: Checkbox(
                      value: selected,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) => onSelectChanged?.call(v ?? false),
                    ),
                  ),
                ),
              Container(
                key: Key('statusStripe-${entry.studentId}'),
                width: 4,
                height: 26,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: context.ink,
                        ),
                      ),
                    ),
                    if (entry.reportToCenter)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Tooltip(
                          message: s.tr3(
                              'Сигнал передаётся центру и родителям',
                              'Сигнал ба марказ ва падару модарон дода мешавад',
                              'The signal goes to the center and parents'),
                          child: Icon(Icons.campaign_outlined,
                              size: 16, color: context.dangerFg),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              for (final st in AttendanceStatus.values) ...[
                if (st != AttendanceStatus.present) const SizedBox(width: 6),
                AttendanceStatusButton(
                  key: Key('status-${entry.studentId}-${st.apiValue}'),
                  status: st,
                  selected: entry.status == st,
                  onTap: () => onStatus(st),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: chips.isNotEmpty
                    ? Wrap(spacing: 6, runSpacing: 6, children: chips)
                    : Text(
                        note ?? s.noComments,
                        style: TextStyle(
                          fontSize: 13,
                          color: note != null
                              ? attendanceTextColor(context, entry.status)
                              : context.inkSubtle,
                        ),
                      ),
              ),
              IconButton(
                key: Key('journalPoints-${entry.studentId}'),
                onPressed: onPoints,
                icon: Icon(Icons.stars_rounded,
                    color: context.successFg, size: 20),
                tooltip: s.grantPoints,
                visualDensity: VisualDensity.compact,
              ),
              TextButton(
                key: Key('journalComment-${entry.studentId}'),
                onPressed: onComment,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  hasComment ? s.edit : s.addComment,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Цвет пояснения под строкой для пропусков.
  static Color attendanceTextColor(BuildContext context, AttendanceStatus s) {
    switch (s) {
      case AttendanceStatus.absent:
        return context.dangerFg;
      case AttendanceStatus.excused:
        return context.blueFg;
      default:
        return context.inkSubtle;
    }
  }

  Widget _chip(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: LiniyaType.tabular,
        ),
      ),
    );
  }

  Widget _hwChip(BuildContext context, AppStrings s, HomeworkStatus st) {
    final (text, bg, fg) = switch (st) {
      HomeworkStatus.done => (
          '${s.kindHomework}: ${s.hwDone}',
          context.successBg,
          context.successFg,
        ),
      HomeworkStatus.partial => (
          '${s.kindHomework}: ${s.hwPartial}',
          context.warningBg,
          context.warningFg,
        ),
      HomeworkStatus.notDone => (
          '${s.kindHomework}: ${s.hwNotDone}',
          context.dangerBg,
          context.dangerFg,
        ),
      HomeworkStatus.none => ('', context.altSurface, context.ink),
    };
    return _chip(text, bg, fg);
  }
}
