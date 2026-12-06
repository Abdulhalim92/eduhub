import 'package:flutter/material.dart';

import '../theme.dart';

/// Однократное появление: прозрачность и сдвиг на 12 px вверх.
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
/// (сдано, проверено).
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
