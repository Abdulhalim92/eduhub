import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/today_summary.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// Герой «Следующий урок» / «Идёт урок»: изумрудный градиент, стек аватаров
/// учеников и главная кнопка. Без денег.
class TodayHeroCard extends StatelessWidget {
  const TodayHeroCard({
    super.key,
    required this.slot,
    required this.running,
    required this.whenLabel,
    required this.endTime,
    required this.studentNames,
    required this.studentsCount,
    required this.busy,
    required this.onPressed,
    this.onSubstitutionTap,
  });

  final LessonSlot slot;

  /// Урок уже идёт: кнопка «Вернуться к уроку», ключ `runningLessonButton`.
  final bool running;

  /// «через 25 мин» или «Завтра, 10:00».
  final String whenLabel;

  /// Время окончания `HH:MM`.
  final String endTime;
  final List<String> studentNames;
  final int studentsCount;
  final bool busy;
  final VoidCallback onPressed;
  final VoidCallback? onSubstitutionTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    const onHero = LiniyaColors.surface;
    final details = [
      if (slot.isSubstitution) s.substitutionLabel,
      if (slot.courseName.isNotEmpty) slot.courseName,
      if (slot.branchName.isNotEmpty) slot.branchName,
      '${slot.startTime}–$endTime',
    ].join(' · ');
    return Container(
      key: const Key('todayHero'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            LiniyaColors.success800,
            LiniyaColors.brand,
            LiniyaColors.brandBright,
          ],
        ),
        boxShadow: const [
          BoxShadow(
            color: LiniyaColors.shadowSoft,
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: onHero.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(LiniyaRadii.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    running ? Icons.timer_outlined : Icons.schedule_rounded,
                    size: 14,
                    color: onHero,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      running
                          ? s.heroLessonRunning
                          : '${s.heroNextLesson} · $whenLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: onHero,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            slot.groupName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: onHero,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            details,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: onHero.withValues(alpha: 0.92),
            ),
          ),
          if (slot.isSubstitution && onSubstitutionTap != null)
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const Key('substitutionMore'),
                onTap: onSubstitutionTap,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    s.substitutionMore,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: onHero,
                      decoration: TextDecoration.underline,
                      decorationColor: onHero,
                    ),
                  ),
                ),
              ),
            ),
          if (studentsCount > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                LiniyaAvatarStack(names: studentNames, ringColor: onHero),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    s.studentsCount(studentsCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onHero.withValues(alpha: 0.95),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Material(
            color: onHero,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key(running ? 'runningLessonButton' : 'nextLessonButton'),
              onTap: busy ? null : onPressed,
              child: SizedBox(
                height: 52,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (busy)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        running
                            ? Icons.timer_outlined
                            : Icons.play_arrow_rounded,
                        size: 22,
                        color: LiniyaColors.success800,
                      ),
                    const SizedBox(width: 8),
                    Text(
                      running ? s.heroBackToLesson : s.startLessonAction,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: LiniyaColors.success800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка «Требует внимания»: значок, заголовок, подпись и необязательное
/// действие-таблетка справа. [warning] выделяет янтарной обводкой.
class TodayAttentionCard extends StatelessWidget {
  const TodayAttentionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.actionLabel,
    this.warning = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? actionLabel;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    return LiniyaRowCard(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      borderColor: warning ? LiniyaColors.amberStripe : null,
      leading: LiniyaIconBox(
        icon: icon,
        background: warning ? context.warningBg : null,
        foreground: warning ? context.warningFg : null,
      ),
      trailing: actionLabel == null
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: context.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: context.warningFg,
                ),
              ),
            ),
    );
  }
}

/// Строка таймлайна «Уроки сегодня»: время слева, точка с линией и карточка.
/// Без денег: только группа, подпись и статус.
class TodayTimelineRow extends StatelessWidget {
  const TodayTimelineRow({
    super.key,
    required this.slot,
    required this.state,
    required this.subtitle,
    required this.isLast,
    required this.onTap,
  });

  final LessonSlot slot;
  final TodaySlotState state;
  final String subtitle;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final (dot, pillBg, pillFg, pillText) = switch (state) {
      TodaySlotState.done => (
          context.successFg,
          context.successBg,
          context.successFg,
          s.statusConducted,
        ),
      TodaySlotState.running => (
          context.accent,
          context.infoBg,
          context.infoFg,
          s.lessonInProgressBadge,
        ),
      TodaySlotState.unmarked => (
          LiniyaColors.amberStripe,
          context.warningBg,
          context.warningFg,
          s.timelineUnmarked,
        ),
      TodaySlotState.next => (
          context.accent,
          context.altSurface,
          context.ink,
          s.timelineNext,
        ),
      TodaySlotState.planned => (
          context.inkSubtle,
          null,
          null,
          null,
        ),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 50,
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(
                slot.startTime,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: context.ink,
                  fontFeatures: LiniyaType.tabular,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state == TodaySlotState.planned
                        ? Theme.of(context).colorScheme.surface
                        : dot,
                    border: Border.all(color: dot, width: 2),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: context.hairline),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiniyaCard(
                key: Key('todaySlot-${slot.groupId}-${slot.startTime}'),
                onTap: onTap,
                radius: 18,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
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
                              fontWeight: FontWeight.w700,
                              color: context.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.3,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (pillText != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(10),
                          border: state == TodaySlotState.next
                              ? Border.all(color: context.hairline)
                              : null,
                        ),
                        child: Text(
                          pillText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: pillFg,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
