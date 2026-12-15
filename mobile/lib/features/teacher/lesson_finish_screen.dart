import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/journal/lesson_finish_summary.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'teacher_tabs.dart';

/// Итоги проведённого урока (эскиз Finish). Без денег и начислений: только
/// фактическая длительность, посещаемость, что уйдёт родителям, тема и ДЗ.
class LessonFinishScreen extends StatelessWidget {
  const LessonFinishScreen({
    super.key,
    required this.lesson,
    required this.entries,
    required this.groupName,
  });

  final LessonDto lesson;
  final List<AttendanceEntry> entries;
  final String groupName;

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sum = buildLessonFinishSummary(
      lesson: lesson,
      entries: entries,
      now: DateTime.now(),
    );
    final actual = sum.actualMin;
    final actualText = s.durationText(actual ?? sum.plannedMin);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, top + 16, 16, 16),
              children: [
                const _Celebration(),
                const SizedBox(height: 4),
                Text(
                  s.finishTitle,
                  key: const Key('finishTitle'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$groupName · $actualText',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: context.inkSubtle),
                ),
                const SizedBox(height: 16),
                _durationCard(context, s, sum, actualText),
                const SizedBox(height: 12),
                _tiles(context, s, sum),
                const SizedBox(height: 18),
                Text(
                  s.finishWhatHappened,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 10),
                LiniyaRowCard(
                  key: const Key('finishParents'),
                  title: sum.parentNotices > 0
                      ? s.finishParentsNotified
                      : s.finishParentsNone,
                  subtitle: sum.parentNotices > 0
                      ? s.finishParentsNotifiedSub(sum.parentNotices)
                      : s.finishParentsNoneSub,
                  leading: const LiniyaIconBox(icon: Icons.check_rounded),
                ),
                const SizedBox(height: 10),
                LiniyaRowCard(
                  title: s.finishAttendanceSaved,
                  subtitle: s.finishAttendanceSavedSub,
                  leading: const LiniyaIconBox(icon: Icons.check_rounded),
                ),
                const SizedBox(height: 10),
                LiniyaRowCard(
                  key: const Key('finishTopic'),
                  title: sum.hasTopic || sum.hasHomework
                      ? s.finishTopicSaved
                      : s.finishTopicMissing,
                  subtitle: [
                    if (sum.hasTopic) lesson.topic,
                    if (sum.hasHomework) s.journalHomework(lesson.homework),
                  ].join(' · '),
                  leading: LiniyaIconBox(
                    icon: sum.hasTopic || sum.hasHomework
                        ? Icons.check_rounded
                        : Icons.info_outline_rounded,
                  ),
                ),
              ],
            ),
          ),
          LiniyaActionBar(
            children: [
              LiniyaButton.secondary(
                key: const Key('finishDone'),
                label: s.finishDone,
                expanded: true,
                onPressed: () =>
                    Navigator.of(context).popUntil((r) => r.isFirst),
              ),
              LiniyaButton(
                key: const Key('finishWriteParent'),
                label: s.finishWriteParent,
                expanded: true,
                onPressed: () {
                  final scope = TabbedShellScope.maybeOf(context);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  scope?.goTo(kTeacherTabChats);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _durationCard(BuildContext context, AppStrings s,
      LessonFinishSummary sum, String actualText) {
    final start = sum.startedAt;
    final end = sum.endedAt;
    return Container(
      key: const Key('finishDuration'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LiniyaRadii.cardLarge),
        border: Border.all(color: context.successFg.withValues(alpha: 0.3)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            context.successBg.withValues(alpha: 0.8),
            Theme.of(context).colorScheme.surface,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.finishActualDuration,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.successFg,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            actualText,
            style: TextStyle(
              fontSize: 34,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              color: context.successFg,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.finishPlanLine(
              s.durationText(sum.plannedMin),
              start == null ? null : _hhmm(start),
              end == null ? null : _hhmm(end),
            ),
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          ),
        ],
      ),
    );
  }

  Widget _tiles(BuildContext context, AppStrings s, LessonFinishSummary sum) {
    final items = [
      (sum.present, s.finishPresent, context.successFg),
      (sum.late, s.finishLate(sum.late), context.warningFg),
      (sum.absent, s.finishAbsent, context.dangerFg),
      if (sum.excused > 0) (sum.excused, s.finishExcused, context.blueFg),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: LiniyaStatTile(
                key: Key('finishTile-$i'),
                value: '${items[i].$1}',
                label: items[i].$2,
                valueColor: items[i].$3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Значок успеха с конфетти: статичный рисунок из токенов палитры.
class _Celebration extends StatelessWidget {
  const _Celebration();

  @override
  Widget build(BuildContext context) {
    Widget dot(double l, double t, double size, Color c) => Positioned(
          left: l,
          top: t,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
        );
    Widget square(double l, double t, double size, Color c, double angle) =>
        Positioned(
          left: l,
          top: t,
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        );
    return ExcludeSemantics(
      child: SizedBox(
        height: 130,
        child: Center(
          child: SizedBox(
            width: 150,
            height: 130,
            child: Stack(
              children: [
                Positioned(
                  left: 29,
                  top: 22,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: context.successBg,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Positioned(
                  left: 43,
                  top: 36,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: context.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 40,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ),
                dot(15, 23, 10, LiniyaColors.amberStripe),
                dot(123, 17, 8, LiniyaColors.blue500),
                dot(131, 87, 10, LiniyaColors.red600.withValues(alpha: 0.7)),
                square(14, 83, 9, context.accent, 0.35),
                square(112, 43, 8, LiniyaColors.amberStripe, -0.35),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
