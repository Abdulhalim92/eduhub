import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Однократное появление: прозрачность и сдвиг на [offset] px вверх.
/// Ничего не делает, если в системе отключены анимации.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 12,
  });

  final Widget child;

  /// Порядковый номер в списке: задаёт небольшую ступенчатую задержку (до 6 шагов).
  final int index;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final step = index.clamp(0, 6);
    final total = 220 + step * 40;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(step * 40 / total, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, (1 - t) * offset), child: child),
      ),
      child: child,
    );
  }
}

/// Значок-«галочка», который один раз «выпрыгивает» при появлении
/// (сдано, проверено, цель закрыта).
class CheckPop extends StatelessWidget {
  const CheckPop({
    super.key,
    this.size = 20,
    this.color = LiniyaColors.success600,
    this.icon = Icons.check_circle_rounded,
  });

  final double size;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final glyph = Icon(icon, size: size, color: color);
    if (MediaQuery.disableAnimationsOf(context)) return glyph;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.4, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: glyph,
    );
  }
}

/// Плавный переход экранов в духе Duolingo: быстрый вертикальный/боковой сдвиг (6 %)
/// и проявление за 220 мс. Мгновенный, если включено уменьшение анимации.
class LiniyaPageTransitionsBuilder extends PageTransitionsBuilder {
  const LiniyaPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context) || route.isFirst) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Мягкий однократный переход при переключении вкладки оболочки (без сброса IndexedStack).
class TabTransitionFrame extends StatelessWidget {
  const TabTransitionFrame({
    super.key,
    required this.tabIndex,
    required this.child,
  });

  final int tabIndex;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey('liniya-tab-$tabIndex'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
      builder: (_, t, inner) => Opacity(
        opacity: 0.85 + 0.15 * t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 5),
          child: inner,
        ),
      ),
      child: child,
    );
  }
}

/// Тактильный отклик нажатия (упругое сжатие 1.0 → 0.96) для узлов пути и карточек.
class DuolingoPressScale extends StatefulWidget {
  const DuolingoPressScale({
    super.key,
    required this.child,
    this.scaleDown = 0.96,
  });

  final Widget child;
  final double scaleDown;

  @override
  State<DuolingoPressScale> createState() => _DuolingoPressScaleState();
}

class _DuolingoPressScaleState extends State<DuolingoPressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!_pressed && mounted) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed && mounted) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed && mounted) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Плавная однократная анимация целого счётчика (XP, баллы, проценты).
class AnimatedCounterText extends StatelessWidget {
  const AnimatedCounterText({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final int value;
  final String Function(int current) formatter;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      return Text(
        formatter(value),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: value, end: value),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(
        formatter(v),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

/// Однократный салют-вспышка вокруг значка награды (без бесконечного цикла).
class CelebrationBurst extends StatelessWidget {
  const CelebrationBurst({
    super.key,
    required this.child,
    this.size = 76,
    this.accentColor = LiniyaColors.accent500,
    this.secondaryColor = LiniyaColors.success600,
  });

  final Widget child;
  final double size;
  final Color accentColor;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: child),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 560),
      curve: Curves.easeOutCubic,
      builder: (_, t, inner) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CelebrationBurstPainter(
            progress: t,
            primary: accentColor,
            secondary: secondaryColor,
          ),
          child: Center(
            child: Transform.scale(
              scale: 0.8 + 0.2 * Curves.easeOutBack.transform(t.clamp(0.0, 1.0)),
              child: inner,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

class _CelebrationBurstPainter extends CustomPainter {
  _CelebrationBurstPainter({
    required this.progress,
    required this.primary,
    required this.secondary,
  });

  final double progress;
  final Color primary;
  final Color secondary;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.02 || progress >= 0.99) return;
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.shortestSide / 2;
    final alpha = (1 - progress).clamp(0.0, 1.0);
    final paint = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    const rays = 8;
    for (var i = 0; i < rays; i++) {
      final angle = (math.pi * 2 / rays) * i;
      final r1 = maxR * (0.45 + 0.35 * progress);
      final r2 = maxR * (0.62 + 0.38 * progress);
      final color = (i.isEven ? primary : secondary).withValues(alpha: alpha);
      paint.color = color;
      canvas.drawLine(
        center + Offset(math.cos(angle) * r1, math.sin(angle) * r1),
        center + Offset(math.cos(angle) * r2, math.sin(angle) * r2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CelebrationBurstPainter old) =>
      old.progress != progress ||
      old.primary != primary ||
      old.secondary != secondary;
}

/// Встроенный праздничный баннер награды (сданный тест, закрытая цель, повышение).
class RewardBurstBanner extends StatelessWidget {
  const RewardBurstBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.badgeLabel,
    this.icon = Icons.emoji_events_rounded,
    this.accentColor = LiniyaColors.success600,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final String? badgeLabel;
  final IconData icon;
  final Color accentColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final bg = isDark ? LiniyaColors.darkInfoBg : LiniyaColors.success50;
    final fg = isDark ? LiniyaColors.darkSuccessFg : LiniyaColors.success800;

    return FadeSlideIn(
      offset: 10,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accentColor.withValues(alpha: 0.65)),
        ),
        child: Row(
          children: [
            CelebrationBurst(
              size: 52,
              accentColor: LiniyaColors.accent500,
              secondaryColor: accentColor,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: CheckPop(
                  size: 22,
                  color: Colors.white,
                  icon: icon,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                      if (badgeLabel != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? LiniyaColors.darkAccentBg
                                : LiniyaColors.accent100,
                            borderRadius:
                                BorderRadius.circular(LiniyaRadii.chip),
                          ),
                          child: Text(
                            badgeLabel!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? LiniyaColors.accent300
                                  : LiniyaColors.accent700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.inkSubtle,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Праздничный нижний лист награды/достижения (для ученика и преподавателя).
Future<void> showRewardCelebrationSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String rewardPill,
  required String buttonLabel,
  IconData icon = Icons.local_fire_department_rounded,
  Color badgeColor = LiniyaColors.accent500,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final isDark = ctx.isDark;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CelebrationBurst(
                size: 88,
                accentColor: badgeColor,
                secondaryColor: LiniyaColors.success600,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                  child: CheckPop(
                    size: 34,
                    color: Colors.white,
                    icon: icon,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark
                      ? LiniyaColors.darkAccentBg
                      : LiniyaColors.accent100,
                  borderRadius: BorderRadius.circular(LiniyaRadii.chip),
                ),
                child: Text(
                  rewardPill,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? LiniyaColors.accent300
                        : LiniyaColors.accent700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: ctx.inkSubtle),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const Key('reward-celebration-close'),
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(buttonLabel),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
