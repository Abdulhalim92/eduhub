import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Круглый значок предмета в его цвете (фон + контрастный глиф).
class SubjectBadge extends StatelessWidget {
  const SubjectBadge({
    super.key,
    required this.subject,
    this.size = 44,
    this.icon,
  });

  final String? subject;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final st = SubjectStyle.of(subject);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: st.background(context),
          borderRadius: BorderRadius.circular(size * 0.34),
        ),
        alignment: Alignment.center,
        child: Icon(icon ?? st.icon,
            size: size * 0.5, color: st.foreground(context)),
      ),
    );
  }
}

/// Заголовок раздела: 17/700, необязательные подпись и элемент справа.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
      {super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: tt.titleLarge),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12,
                      color: dark
                          ? LiniyaColors.darkSubtext
                          : LiniyaColors.slate500,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Скруглённая карточка «Свежий EdTech»: поверхность с тонкой границей и
/// мягкой тенью в светлой теме. Если задан [color], рисуется тональной плашкой.
class LiniyaCard extends StatelessWidget {
  const LiniyaCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.radius = LiniyaRadii.card,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;

  /// Радиус углов: по умолчанию 16, для крупных карточек кабинета — `LiniyaRadii.cardLarge`.
  final double radius;

  /// Граница вместо стандартной тонкой (например, янтарная у карточки внимания).
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final line =
        borderColor ?? (dark ? LiniyaColors.darkBorder : LiniyaColors.slate100);
    final surface = Theme.of(context).colorScheme.surface;
    final tinted = color != null;
    final radius = BorderRadius.circular(this.radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? surface,
        borderRadius: radius,
        border: Border.all(color: line),
        boxShadow: tinted || dark
            ? null
            : const [
                BoxShadow(
                  color: LiniyaColors.shadowSoft,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Полоса из равных ячеек с вертикальными разделителями на мягком фоне
/// (сводка в начале экрана, 2-3 показателя).
class LiniyaKpiStrip extends StatelessWidget {
  const LiniyaKpiStrip({super.key, required this.cells});

  /// Ячейки: обычно [LiniyaKpiCell].
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    final line = context.hairline;
    final children = <Widget>[];
    for (var i = 0; i < cells.length; i++) {
      if (i > 0) children.add(VerticalDivider(width: 1, color: line));
      children.add(Expanded(child: cells[i]));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(LiniyaRadii.card),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.altSurface,
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          border: Border.all(color: line),
        ),
        child: IntrinsicHeight(child: Row(children: children)),
      ),
    );
  }
}

/// Ячейка [LiniyaKpiStrip]: число и подпись по центру.
class LiniyaKpiCell extends StatelessWidget {
  const LiniyaKpiCell({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: context.accent,
                    fontFeatures: LiniyaType.tabular)),
          ),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: context.inkSubtle)),
        ],
      ),
    );
  }
}

/// Нижняя панель главного действия: белая, тонкая линия сверху, кнопки на
/// всю ширину. Ставится в `bottomNavigationBar` экрана потока или деталей.
class LiniyaActionBar extends StatelessWidget {
  const LiniyaActionBar({super.key, required this.children});

  /// Одна кнопка на всю ширину или две рядом (равные доли).
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final row = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) row.add(const SizedBox(width: 8));
      row.add(Expanded(child: children[i]));
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: context.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(children: row),
        ),
      ),
    );
  }
}

/// Тонкая полоса прогресса (5 px, радиус 2); заполняется один раз при появлении.
class LiniyaProgressBar extends StatelessWidget {
  const LiniyaProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    this.color,
    this.semanticLabel,
  });

  final double value;
  final double height;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final v = value.clamp(0.0, 1.0);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fill = color ?? (dark ? LiniyaColors.darkBrand : LiniyaColors.brand);
    final track = dark ? LiniyaColors.darkBorder : LiniyaColors.slate100;
    Widget bar(double t) => ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: ColoredBox(
              color: track,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: t,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(height),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    return Semantics(
      label: semanticLabel,
      value: '${(v * 100).round()}%',
      child: reduce
          ? bar(v)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, t, __) => bar(t),
            ),
    );
  }
}

/// Круговой прогресс с закруглёнными концами и содержимым в центре.
class LiniyaRingProgress extends StatelessWidget {
  const LiniyaRingProgress({
    super.key,
    required this.value,
    this.size = 64,
    this.stroke = 8,
    this.color,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final v = value.clamp(0.0, 1.0);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fill = color ?? (dark ? LiniyaColors.darkBrand : LiniyaColors.brand);
    final track = dark ? LiniyaColors.darkBorder : LiniyaColors.slate100;
    Widget ring(double t) => SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(t, stroke, fill, track),
            child: Center(child: child),
          ),
        );
    return RepaintBoundary(
      child: reduce
          ? ring(v)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, t, __) => ring(t),
            ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.fill, this.track);

  final double value;
  final double stroke;
  final Color fill;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (value > 0) {
      canvas.drawArc(
          r, -math.pi / 2, math.pi * 2 * value, false, p..color = fill);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.value != value ||
      o.fill != fill ||
      o.track != track ||
      o.stroke != stroke;
}

/// Тёплая «капсула» для серий и баллов (янтарный акцент).
class StreakChip extends StatelessWidget {
  const StreakChip({
    super.key,
    required this.label,
    this.icon = Icons.local_fire_department_rounded,
  });

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? LiniyaColors.accent300 : LiniyaColors.accent700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: dark ? LiniyaColors.darkAccentBg : LiniyaColors.accent100,
        borderRadius: BorderRadius.circular(LiniyaRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 16,
              color: dark ? LiniyaColors.accent300 : LiniyaColors.accent600),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Вид статуса для [StatusPill].
enum LiniyaStatus {
  draft,
  published,
  archived,
  graded,
  late,
  pending,
  success,
  warning,
  danger,
  info,
}

/// Статусная метка единого вида. Текст передаёт вызывающий (локализация).
class StatusPill extends StatelessWidget {
  const StatusPill(
      {super.key, required this.status, required this.label, this.icon});

  final LiniyaStatus status;
  final String label;
  final IconData? icon;

  (Color, Color) _colors(bool dark) {
    switch (status) {
      case LiniyaStatus.draft:
        return dark
            ? (LiniyaColors.darkBorder, LiniyaColors.darkText)
            : (LiniyaColors.slate100, LiniyaColors.slate700);
      case LiniyaStatus.published:
      case LiniyaStatus.success:
        return dark
            ? (LiniyaColors.success800, LiniyaColors.darkSuccessFg)
            : (LiniyaColors.success100, LiniyaColors.success700);
      case LiniyaStatus.archived:
        return dark
            ? (LiniyaColors.darkBorder, LiniyaColors.darkSubtext)
            : (LiniyaColors.slate200, LiniyaColors.slate700);
      case LiniyaStatus.graded:
      case LiniyaStatus.info:
        return dark
            ? (LiniyaColors.darkInfoBg, LiniyaColors.darkInfoFg)
            : (LiniyaColors.brandLight, LiniyaColors.brandDark);
      case LiniyaStatus.late:
      case LiniyaStatus.danger:
        return dark
            ? (LiniyaColors.darkRedBg, LiniyaColors.darkRedFg)
            : (LiniyaColors.red50, LiniyaColors.red700);
      case LiniyaStatus.pending:
        return dark
            ? (LiniyaColors.darkAccentBg, LiniyaColors.accent300)
            : (LiniyaColors.accent100, LiniyaColors.accent700);
      case LiniyaStatus.warning:
        return dark
            ? (LiniyaColors.darkAccentBg, LiniyaColors.accent300)
            : (LiniyaColors.amber50, LiniyaColors.amber700);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = _colors(dark);
    // Успех не должен держаться на цвете (бренд тоже зелёный): без значка
    // от вызывающего подставляется галочка.
    final isSuccess =
        status == LiniyaStatus.success || status == LiniyaStatus.published;
    final shownIcon = icon ?? (isSuccess ? Icons.check_rounded : null);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(LiniyaRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (shownIcon != null) ...[
            Icon(shownIcon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
