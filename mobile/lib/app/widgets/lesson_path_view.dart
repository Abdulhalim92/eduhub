import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/gamification/lesson_path_logic.dart';
import '../../data/models/material_models.dart';
import '../../features/teacher/materials_item_tile.dart' show contentIcon;
import '../../l10n/app_strings.dart';
import '../design/design.dart';
import '../theme.dart';
import '../widgets.dart';

/// Интерактивная «змейка» пути уроков в стиле Duolingo.
/// Используется в контуре ученика (обучение шаг за шагом) и преподавателя (карта группы).
class LessonPathCanvas extends StatelessWidget {
  const LessonPathCanvas({
    super.key,
    required this.summary,
    required this.onNodeTap,
    this.isTeacher = false,
    this.onContinueTap,
    this.onPreviewTopic,
    this.onToggleSequential,
    this.scrollPhysics,
  });

  final CoursePathSummary summary;
  final void Function(PathUnit unit, PathNode node) onNodeTap;
  final bool isTeacher;
  final VoidCallback? onContinueTap;
  final void Function(Topic topic)? onPreviewTopic;
  final void Function(Topic topic, bool next)? onToggleSequential;
  final ScrollPhysics? scrollPhysics;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);

    if (summary.units.isEmpty) {
      return EmptyStateIllustration(
        title: s.pathEmptyTitle,
        subtitle: s.pathEmptySubtitle,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LessonPathSummaryBanner(
          summary: summary,
          isTeacher: isTeacher,
          onContinueTap: onContinueTap,
        ),
        const SizedBox(height: 12),
        for (var ui = 0; ui < summary.units.length; ui++) ...[
          FadeSlideIn(
            index: ui,
            child: _LessonPathUnitSection(
              unitIndex: ui + 1,
              unit: summary.units[ui],
              isTeacher: isTeacher,
              onNodeTap: (node) => onNodeTap(summary.units[ui], node),
              onPreviewTopic: onPreviewTopic,
              onToggleSequential: onToggleSequential,
            ),
          ),
          if (ui + 1 < summary.units.length) const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _LessonPathSummaryBanner extends StatelessWidget {
  const _LessonPathSummaryBanner({
    required this.summary,
    required this.isTeacher,
    this.onContinueTap,
  });

  final CoursePathSummary summary;
  final bool isTeacher;
  final VoidCallback? onContinueTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final pct = (summary.progress * 100).round();
    final cur = summary.currentNode;

    return LiniyaCard(
      key: const Key('lesson-path-summary'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: summary.isAllCompleted
                      ? context.successBg
                      : context.infoBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  summary.isAllCompleted
                      ? Icons.emoji_events_rounded
                      : Icons.route_rounded,
                  color: summary.isAllCompleted
                      ? context.successFg
                      : context.infoFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.isAllCompleted && !isTeacher
                          ? s.pathAllDoneBanner
                          : (isTeacher
                              ? s.teacherPathTitle
                              : s.lessonPathTitle),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isTeacher
                          ? s.teacherGroupProgressPill(
                              summary.completedNodes,
                              summary.totalNodes,
                            )
                          : s.pathStepsProgress(
                              summary.completedNodes,
                              summary.totalNodes,
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.inkSubtle,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: summary.isAllCompleted
                      ? context.successBg
                      : context.warningBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: summary.isAllCompleted
                        ? context.successFg
                        : context.warningFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiniyaProgressBar(
            value: summary.progress,
            height: 9,
            color: summary.isAllCompleted
                ? LiniyaColors.success600
                : cs.primary,
          ),
          if (!isTeacher && cur != null && onContinueTap != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${cur.topicTitle} · ${cur.item.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.inkSubtle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  key: const Key('path-continue-btn'),
                  onPressed: onContinueTap,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(s.pathContinueBtn),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LessonPathUnitSection extends StatelessWidget {
  const _LessonPathUnitSection({
    required this.unitIndex,
    required this.unit,
    required this.isTeacher,
    required this.onNodeTap,
    this.onPreviewTopic,
    this.onToggleSequential,
  });

  final int unitIndex;
  final PathUnit unit;
  final bool isTeacher;
  final void Function(PathNode node) onNodeTap;
  final void Function(Topic topic)? onPreviewTopic;
  final void Function(Topic topic, bool next)? onToggleSequential;

  /// Классическая S-образная змейка для узлов как в Duolingo.
  static const List<double> _waveOffsets = [
    0.0,
    0.34,
    0.54,
    0.34,
    0.0,
    -0.34,
    -0.54,
    -0.34,
  ];

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final topic = unit.topic;
    final headerColor = unit.isCompleted
        ? LiniyaColors.success700
        : (context.isDark
            ? LiniyaColors.darkHeader
            : Theme.of(context).colorScheme.primary);
    final subtitleParts = <String>[
      if (topic.lessonDate != null && topic.lessonDate!.isNotEmpty)
        s.lessonOn(topic.lessonDate!)
      else
        s.freeTopic,
      '${unit.completedCount}/${unit.totalCount}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Заголовок юнита в стиле Duolingo-баннера
        Container(
          key: ValueKey('path-unit-${topic.id}'),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: headerColor,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      s.pathUnitNumber(unitIndex),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (topic.sequentialUnlock)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.linear_scale_rounded,
                              size: 13, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            s.pathSequentialBadge,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Spacer(),
                  if (isTeacher && onPreviewTopic != null)
                    IconButton(
                      key: ValueKey('path-preview-${topic.id}'),
                      tooltip: s.previewTitle,
                      onPressed: () => onPreviewTopic!(topic),
                      visualDensity: VisualDensity.compact,
                      color: Colors.white,
                      icon: const Icon(Icons.visibility_outlined, size: 20),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                topic.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitleParts.join(' · '),
                style: const TextStyle(
                  fontSize: 12,
                  color: LiniyaColors.onScrimMint,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (isTeacher && onToggleSequential != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.teacherSequentialToggle,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      key: ValueKey('path-seq-switch-${topic.id}'),
                      value: topic.sequentialUnlock,
                      activeTrackColor: LiniyaColors.accent500,
                      onChanged: (v) => onToggleSequential!(topic, v),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (unit.nodes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              s.contentEmpty,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.inkSubtle),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final maxSwing =
                  math.max(0.0, (constraints.maxWidth - 170) / 2).clamp(0.0, 90.0);
              return Column(
                children: [
                  for (var i = 0; i < unit.nodes.length; i++) ...[
                    _PathNodeRow(
                      node: unit.nodes[i],
                      isTeacher: isTeacher,
                      offsetX:
                          _waveOffsets[i % _waveOffsets.length] * maxSwing,
                      onTap: () => onNodeTap(unit.nodes[i]),
                    ),
                    if (i + 1 < unit.nodes.length)
                      _PathConnector(
                        fromOffsetX:
                            _waveOffsets[i % _waveOffsets.length] * maxSwing,
                        toOffsetX: _waveOffsets[(i + 1) % _waveOffsets.length] *
                            maxSwing,
                        completed: unit.nodes[i].isCompleted,
                      ),
                  ],
                ],
              );
            },
          ),
        if (isTeacher && unit.toReviewCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: context.warningBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: context.warningFg.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  s.teacherToReviewCount(unit.toReviewCount),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.warningFg,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PathNodeRow extends StatelessWidget {
  const _PathNodeRow({
    required this.node,
    required this.isTeacher,
    required this.offsetX,
    required this.onTap,
  });

  final PathNode node;
  final bool isTeacher;
  final double offsetX;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final isDark = context.isDark;
    final item = node.item;

    late final Color topColor;
    late final Color lipColor;
    late final Color iconColor;
    late final Color borderColor;

    switch (node.state) {
      case PathNodeState.completed:
        topColor = LiniyaColors.success600;
        lipColor = LiniyaColors.success800;
        iconColor = Colors.white;
        borderColor = LiniyaColors.success700;
      case PathNodeState.current:
        topColor = isTeacher ? LiniyaColors.accent500 : LiniyaColors.brand;
        lipColor = isTeacher ? LiniyaColors.accent700 : LiniyaColors.brandDark;
        iconColor = Colors.white;
        borderColor = lipColor;
      case PathNodeState.available:
        topColor = context.infoBg;
        lipColor = isDark ? LiniyaColors.brandDark : LiniyaColors.slate300;
        iconColor = context.infoFg;
        borderColor = isDark ? LiniyaColors.darkBorder : LiniyaColors.slate300;
      case PathNodeState.locked:
        topColor = context.headerBg;
        lipColor = context.hairline;
        iconColor = context.inkSubtle;
        borderColor = context.hairline;
    }

    final IconData glyph;
    if (node.isLocked) {
      glyph = isTeacher ? Icons.visibility_off_outlined : Icons.lock_rounded;
    } else if (node.isCompleted) {
      glyph = Icons.check_rounded;
    } else {
      glyph = contentIcon(item);
    }

    final pillLabel = _badgeLabel(s);

    return Transform.translate(
      offset: Offset(offsetX, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (node.isCurrent) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: isTeacher
                    ? LiniyaColors.accent600
                    : LiniyaColors.brandDark,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                isTeacher ? s.teacherToReviewCount(node.progress?.toReview ?? 1) : s.pathStartBadge,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: Colors.white,
                ),
              ),
            ),
          ],
          DuolingoPressScale(
            scaleDown: 0.93,
            child: InkWell(
              key: ValueKey('path-node-${item.id}'),
              borderRadius: BorderRadius.circular(36),
              onTap: onTap,
              child: Container(
                padding: node.isCurrent
                    ? const EdgeInsets.all(4)
                    : EdgeInsets.zero,
                decoration: node.isCurrent
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (isTeacher
                                  ? LiniyaColors.accent500
                                  : LiniyaColors.brand)
                              .withValues(alpha: 0.45),
                          width: 3,
                        ),
                      )
                    : null,
                child: Container(
                  width: 64,
                  height: 66,
                  padding: const EdgeInsets.only(bottom: 5),
                  decoration: BoxDecoration(
                    color: lipColor,
                    shape: BoxShape.circle,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: topColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: borderColor, width: 1.5),
                    ),
                    child: Center(
                      child: node.isCompleted
                          ? CheckPop(
                              size: 28,
                              color: iconColor,
                              icon: glyph,
                            )
                          : Icon(glyph, size: 26, color: iconColor),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 168),
            child: Column(
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        node.isCurrent ? FontWeight.w800 : FontWeight.w600,
                    color: node.isLocked
                        ? context.inkSubtle
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (pillLabel != null) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: node.isCompleted
                          ? context.successBg
                          : context.altSurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: node.isCompleted
                            ? LiniyaColors.success600
                            : context.hairline,
                      ),
                    ),
                    child: Text(
                      pillLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: node.isCompleted
                            ? context.successFg
                            : context.inkSubtle,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _badgeLabel(AppStrings s) {
    final item = node.item;
    if (isTeacher) {
      if (item.status != PublishStatus.published) {
        return s.publishStatusLabel(item.status.name);
      }
      final p = node.progress;
      if (p == null || p.total == 0) return s.kindLabel(item.kind);
      final done = item.kind == ContentKind.material ? p.opened : p.submitted;
      return '$done/${p.total} · ${s.kindLabel(item.kind)}';
    }
    if (node.isCompleted) return '✓ ${s.pathNodeDoneLabel}';
    if (node.isLocked) return s.kindLabel(item.kind);
    return '+${node.xpReward} XP · ${s.kindLabel(item.kind)}';
  }
}

class _PathConnector extends StatelessWidget {
  const _PathConnector({
    required this.fromOffsetX,
    required this.toOffsetX,
    required this.completed,
  });

  final double fromOffsetX;
  final double toOffsetX;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final color =
        completed ? LiniyaColors.success600 : context.hairline;
    return SizedBox(
      width: 240,
      height: 28,
      child: CustomPaint(
        painter: _StepConnectorPainter(
          fromOffsetX: fromOffsetX,
          toOffsetX: toOffsetX,
          color: color,
        ),
      ),
    );
  }
}

class _StepConnectorPainter extends CustomPainter {
  const _StepConnectorPainter({
    required this.fromOffsetX,
    required this.toOffsetX,
    required this.color,
  });

  final double fromOffsetX;
  final double toOffsetX;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final start = Offset(centerX + fromOffsetX, 2);
    final end = Offset(centerX + toOffsetX, size.height - 2);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        start.dx,
        size.height * 0.55,
        end.dx,
        size.height * 0.45,
        end.dx,
        end.dy,
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_StepConnectorPainter old) =>
      old.fromOffsetX != fromOffsetX ||
      old.toOffsetX != toOffsetX ||
      old.color != color;
}

/// Компактная карточка-ярлык «Путь уроков» для главной вкладки ученика.
class StudentPathQuickCard extends StatelessWidget {
  const StudentPathQuickCard({
    super.key,
    required this.summary,
    required this.onOpenPath,
  });

  final CoursePathSummary summary;
  final VoidCallback onOpenPath;

  @override
  Widget build(BuildContext context) {
    if (summary.isEmpty) return const SizedBox.shrink();
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final cur = summary.currentNode;

    return DuolingoPressScale(
      child: LiniyaCard(
        key: const Key('home-lesson-path-card'),
        onTap: onOpenPath,
        padding: const EdgeInsets.all(14),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.infoBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.route_rounded,
                  size: 20,
                  color: context.infoFg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.lessonPathTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    Text(
                      cur != null
                          ? '${cur.topicTitle} · ${cur.item.title}'
                          : s.pathAllDoneBanner,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: context.inkSubtle),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${summary.completedNodes}/${summary.totalNodes}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: context.successFg,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 18, color: context.inkSubtle),
            ],
          ),
          const SizedBox(height: 10),
          LiniyaProgressBar(
            value: summary.progress,
            height: 7,
            color: summary.isAllCompleted
                ? LiniyaColors.success600
                : cs.primary,
          ),
        ],
      ),
      ),
    );
  }
}
