import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/schedule_logic.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// Плитка урока в расписании (эскиз Schedule): обложка курса, название группы,
/// время и место, статус справа («Проведён», «Не отмечен», «Далее», «Идёт»).
class ScheduleLessonTile extends StatelessWidget {
  const ScheduleLessonTile({
    super.key,
    required this.slot,
    required this.onTap,
    this.centerName,
    DateTime? now,
  }) : _now = now;

  final LessonSlot slot;
  final VoidCallback onTap;

  /// Название центра: показывается, когда у преподавателя несколько центров.
  final String? centerName;
  final DateTime? _now;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final status = scheduleSlotStatus(slot, _now ?? DateTime.now());
    final end = slotEndTime(slot.startTime, slot.durationMin);
    final detail = [
      '${slot.startTime}–$end',
      if (slot.isSubstitution) s.substitutionTitle,
      if (slot.adHoc) s.tr3('Вне плана', 'Ғайринақша', 'Extra'),
      slot.branchName,
    ].where((e) => e.isNotEmpty && e != '–').join(' · ');
    return LiniyaCard(
      key: Key('scheduleTile-${slot.groupId}-${slot.date}-${slot.startTime}'),
      onTap: onTap,
      radius: LiniyaRadii.cardLarge - 2,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          CourseCover(
            subject: '${slot.groupName} ${slot.courseName}',
            size: 56,
            radius: 16,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slot.groupName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: slot.isSubstitution
                        ? context.warningFg
                        : context.inkSubtle,
                  ),
                ),
                if (centerName != null)
                  Text(
                    centerName!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.inkSubtle),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _statusPill(s, status),
        ],
      ),
    );
  }

  Widget _statusPill(AppStrings s, ScheduleSlotStatus status) {
    return switch (status) {
      ScheduleSlotStatus.conducted => StatusPill(
          key: const Key('scheduleStatus-conducted'),
          status: LiniyaStatus.success,
          label: s.statusConducted,
        ),
      ScheduleSlotStatus.inProgress => StatusPill(
          key: const Key('scheduleStatus-inProgress'),
          status: LiniyaStatus.info,
          icon: Icons.timer_outlined,
          label: s.lessonInProgressBadge,
        ),
      ScheduleSlotStatus.unmarked => StatusPill(
          key: const Key('scheduleStatus-unmarked'),
          status: LiniyaStatus.warning,
          label: s.timelineUnmarked,
        ),
      ScheduleSlotStatus.upcoming => StatusPill(
          key: const Key('scheduleStatus-upcoming'),
          status: LiniyaStatus.draft,
          label: s.timelineNext,
        ),
    };
  }
}
