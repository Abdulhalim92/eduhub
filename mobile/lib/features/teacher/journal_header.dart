import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/lesson_timer.dart';
import '../../core/journal/lesson_window.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'journal_student_row.dart';

/// Таймер-пилюля в шапке журнала. Урок идёт — живое время от «Начать урок»
/// (за 5 минут до конца и сверх плана цвет предупреждения); до начала, после
/// окна отметок и после проведения — статус урока.
class JournalTimerPill extends StatefulWidget {
  const JournalTimerPill({
    super.key,
    required this.lesson,
    required this.editState,
  });

  final LessonDto lesson;
  final LessonEditState editState;

  @override
  State<JournalTimerPill> createState() => _JournalTimerPillState();
}

class _JournalTimerPillState extends State<JournalTimerPill> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant JournalTimerPill old) {
    super.didUpdateWidget(old);
    _syncTicker();
  }

  /// Секундный тик нужен только пока идёт урок и перерисовывает одну пилюлю.
  void _syncTicker() {
    final running = widget.editState == LessonEditState.open &&
        widget.lesson.openedAt != null;
    if (running && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    } else if (!running) {
      _ticker?.cancel();
      _ticker = null;
    }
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
    if (widget.editState == LessonEditState.open && opened != null) {
      final view = lessonTimerView(
        openedAt: opened,
        durationMin: widget.lesson.durationMin,
        now: _now,
      );
      final warn = view.isOvertime || view.isEndingSoon;
      final text = view.isOvertime
          ? '${formatClock(view.planned)}  ${formatOvertime(view.overtime)}'
          : formatClock(view.elapsed);
      return _pill(
        context,
        key: const Key('lessonTimerPanel'),
        bg: warn ? context.warningBg : LiniyaColors.surface,
        fg: warn ? context.warningFg : context.ink,
        dot: warn ? LiniyaColors.amberStripe : context.accent,
        text: text,
        textKey: const Key('lessonTimerText'),
        tooltip:
            '${s.lessonInProgressBadge} · ${formatClock(view.elapsed)} / ${formatClock(view.planned)}',
      );
    }
    final (label, bg, fg) = switch (widget.editState) {
      LessonEditState.conducted => (
          s.statusConducted,
          context.successBg,
          context.successFg,
        ),
      LessonEditState.closed => (
          s.journalWindowClosed,
          context.warningBg,
          context.warningFg,
        ),
      _ => (s.journalNotStarted, LiniyaColors.surface, context.inkSubtle),
    };
    return _pill(
      context,
      key: const Key('lessonStatusPill'),
      bg: bg,
      fg: fg,
      text: label,
      tooltip: label,
    );
  }

  Widget _pill(
    BuildContext context, {
    required Key key,
    required Color bg,
    required Color fg,
    required String text,
    Color? dot,
    Key? textKey,
    required String tooltip,
  }) {
    final dark = context.isDark;
    return Tooltip(
      message: tooltip,
      child: Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: dark && bg == LiniyaColors.surface
              ? LiniyaColors.darkSurface
              : bg,
          borderRadius: BorderRadius.circular(LiniyaRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              text,
              key: textKey,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: fg,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Счётчики посещаемости в шапке: значок статуса + число. Подписи — для
/// скринридера и подсказки («Присутствовал», «Опоздал», «Пропустил без
/// причины», «Уважительная причина»).
class JournalCounters extends StatelessWidget {
  const JournalCounters({
    super.key,
    required this.entries,
    required this.onMarkAll,
  });

  final List<AttendanceEntry> entries;

  /// null — «Все были» недоступна (окно отметок закрыто).
  final VoidCallback? onMarkAll;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    int count(AttendanceStatus st) =>
        entries.where((e) => e.status == st).length;
    final shown = [
      for (final st in AttendanceStatus.values) (st, count(st)),
    ];
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (st, n) in shown) ...[
                  _counter(context, s, st, n),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        TextButton(
          key: const Key('journalMarkAll'),
          onPressed: onMarkAll,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 40),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          child: Text(
            s.journalMarkAll,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _counter(
      BuildContext context, AppStrings s, AttendanceStatus st, int n) {
    final (bg, fg) = switch (st) {
      AttendanceStatus.present => (context.successBg, context.successFg),
      AttendanceStatus.late => (context.warningBg, context.warningFg),
      AttendanceStatus.absent => (context.dangerBg, context.dangerFg),
      AttendanceStatus.excused => (context.blueBg, context.blueFg),
    };
    final label = '${attendanceFullLabel(s, st)}: $n';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Container(
          key: Key('counter-${st.apiValue}'),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(LiniyaRadii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(attendanceIcon(st), size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                '$n',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  fontFeatures: LiniyaType.tabular,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка темы урока: значок, «Тема: …», «ДЗ: …» и ссылка «Изменить».
class JournalTopicCard extends StatelessWidget {
  const JournalTopicCard({
    super.key,
    required this.lesson,
    required this.onTap,
  });

  final LessonDto lesson;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final hasTopic = lesson.topic.trim().isNotEmpty;
    final hasHw = lesson.homework.trim().isNotEmpty;
    return LiniyaCard(
      key: const Key('journalTopicCard'),
      onTap: onTap,
      radius: LiniyaRadii.cardLarge,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const LiniyaIconBox(icon: Icons.menu_book_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasTopic ? s.journalTopic(lesson.topic) : s.journalTopicEmpty,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: hasTopic ? context.ink : context.inkSubtle,
                  ),
                ),
                Text(
                  hasHw
                      ? s.journalHomework(lesson.homework)
                      : s.journalHomeworkEmpty,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: context.inkSubtle),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            s.edit,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: context.accent,
            ),
          ),
        ],
      ),
    );
  }
}
