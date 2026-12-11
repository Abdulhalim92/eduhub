import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/journal/lesson_timer.dart';
import '../../core/journal/lesson_window.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';

/// Панель управления занятием в верхней части журнала (LRN-TCH-010).
///
/// Три шага: «Начать урок» → таймер → «Закончить урок». После проведения и по
/// истечении окна отметок показывает причину блокировки журнала.
class LessonControlPanel extends StatelessWidget {
  const LessonControlPanel({
    super.key,
    required this.lesson,
    required this.editState,
    required this.lockReason,
    required this.starting,
    required this.finishing,
    required this.onStart,
    required this.onFinish,
  });

  final LessonDto lesson;
  final LessonEditState editState;

  /// Текст для закрытых состояний (не начат, окно закрыто, проведён).
  final String lockReason;
  final bool starting;
  final bool finishing;
  final VoidCallback onStart;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    switch (editState) {
      case LessonEditState.notStarted:
        return _banner(
          context,
          bg: context.warningBg,
          fg: context.warningFg,
          icon: Icons.schedule_outlined,
          text: lockReason,
          action: ElevatedButton.icon(
            key: const Key('startLesson'),
            onPressed: starting ? null : onStart,
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.success600,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
            ),
            icon: starting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(s.startLessonAction),
          ),
        );
      case LessonEditState.open:
        return _InProgress(
          lesson: lesson,
          finishing: finishing,
          onFinish: onFinish,
        );
      case LessonEditState.closed:
        return _banner(
          context,
          bg: context.warningBg,
          fg: context.warningFg,
          icon: Icons.schedule_outlined,
          text: lockReason,
        );
      case LessonEditState.conducted:
        return _banner(
          context,
          bg: context.successBg,
          fg: context.successFg,
          icon: Icons.lock_outline,
          text: lockReason,
        );
    }
  }

  Widget _banner(
    BuildContext context, {
    required Color bg,
    required Color fg,
    required IconData icon,
    required String text,
    Widget? action,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(color: fg.withValues(alpha: 0.18)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action],
        ],
      ),
    );
  }
}

/// Идущий урок: живой таймер с прогрессом и кнопка «Закончить урок».
class _InProgress extends StatefulWidget {
  const _InProgress({
    required this.lesson,
    required this.finishing,
    required this.onFinish,
  });

  final LessonDto lesson;
  final bool finishing;
  final VoidCallback onFinish;

  @override
  State<_InProgress> createState() => _InProgressState();
}

class _InProgressState extends State<_InProgress> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Один секундный тик перерисовывает только эту панель, а не весь журнал.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final opened = widget.lesson.openedAt;
    if (opened == null) return const SizedBox.shrink();
    final view = lessonTimerView(
      openedAt: opened,
      durationMin: widget.lesson.durationMin,
      now: _now,
    );
    final warn = view.isOvertime || view.isEndingSoon;
    final bg = warn ? context.warningBg : context.successBg;
    final fg = warn ? context.warningFg : context.successFg;

    final String note = view.isOvertime
        ? s.lessonOvertimeLabel
        : (view.isEndingSoon ? s.lessonEndingSoonLabel : s.lessonInProgressBadge);

    return Container(
      key: const Key('lessonTimerPanel'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(color: fg.withValues(alpha: 0.2)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 16, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                // Масштабируем вниз, а не переносим: на узком экране строка не ломается.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    view.isOvertime
                        ? '${formatClock(view.planned)}  ${formatOvertime(view.overtime)}'
                        : '${formatClock(view.elapsed)} / ${formatClock(view.planned)}',
                    key: const Key('lessonTimerText'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: fg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                  child: LinearProgressIndicator(
                    value: view.progress,
                    minHeight: 5,
                    backgroundColor: context.hairline,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            key: const Key('finishLesson'),
            onPressed: widget.finishing ? null : widget.onFinish,
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.success600,
              foregroundColor: Colors.white,
            ),
            icon: widget.finishing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.stop_circle_outlined, size: 18),
            label: Text(s.finishLessonAction),
          ),
        ],
      ),
    );
  }
}
