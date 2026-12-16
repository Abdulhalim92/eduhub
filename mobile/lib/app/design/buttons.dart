import 'package:flutter/material.dart';

import '../theme.dart';

/// Вид кнопки «Линии».
enum LiniyaButtonKind { primary, secondary, accent, destructive, text }

/// Единая кнопка приложения: основная, вторичная (контурная), акцентная
/// (баллы и награды), опасная и текстовая.
///
/// * плоская: без теней; нажатие — лёгкое сжатие за ~100 мс (без анимации,
///   если в системе отключены анимации);
/// * вторичная — заливка цвета поверхности и рамка 1.5 px цвета бренда, чтобы
///   не сливаться с мятными карточками и фоном; янтарная «accent» только для
///   баллов и наград;
/// * состояние загрузки блокирует нажатие и показывает индикатор;
/// * минимальная высота 48, кольцо фокуса для клавиатуры и switch-управления.
class LiniyaButton extends StatefulWidget {
  const LiniyaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = LiniyaButtonKind.primary,
    this.icon,
    this.loading = false,
    this.expanded = false,
  });

  const LiniyaButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
  }) : kind = LiniyaButtonKind.secondary;

  const LiniyaButton.accent({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
  }) : kind = LiniyaButtonKind.accent;

  const LiniyaButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
  }) : kind = LiniyaButtonKind.destructive;

  const LiniyaButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expanded = false,
  }) : kind = LiniyaButtonKind.text;

  final String label;
  final VoidCallback? onPressed;
  final LiniyaButtonKind kind;
  final IconData? icon;
  final bool loading;
  final bool expanded;

  @override
  State<LiniyaButton> createState() => _LiniyaButtonState();
}

class _ButtonColors {
  const _ButtonColors(this.bg, this.fg, {this.border});

  final Color bg;
  final Color fg;

  /// Рамка (только у вторичной кнопки).
  final Color? border;
}

class _LiniyaButtonState extends State<LiniyaButton> {
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  _ButtonColors _colors(bool dark) {
    switch (widget.kind) {
      case LiniyaButtonKind.primary:
        return dark
            ? const _ButtonColors(
                LiniyaColors.darkBrand, LiniyaColors.darkCanvas)
            : const _ButtonColors(LiniyaColors.brand, Colors.white);
      case LiniyaButtonKind.secondary:
        return dark
            ? const _ButtonColors(
                LiniyaColors.darkSurface, LiniyaColors.darkBrand,
                border: LiniyaColors.darkBrand)
            : const _ButtonColors(LiniyaColors.surface, LiniyaColors.brand,
                border: LiniyaColors.brand);
      case LiniyaButtonKind.accent:
        return const _ButtonColors(
            LiniyaColors.accent300, LiniyaColors.accent700);
      case LiniyaButtonKind.destructive:
        return const _ButtonColors(LiniyaColors.red600, Colors.white);
      case LiniyaButtonKind.text:
        return _ButtonColors(Colors.transparent,
            dark ? LiniyaColors.darkBrand : LiniyaColors.brand);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = _colors(dark);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final dur = reduce ? Duration.zero : const Duration(milliseconds: 100);
    final bg = _enabled ? c.bg : c.bg.withValues(alpha: 0.45);
    final fg = _enabled ? c.fg : c.fg.withValues(alpha: 0.6);
    final down = _pressed && _enabled;
    final border = c.border == null
        ? null
        : (_enabled ? c.border! : c.border!.withValues(alpha: 0.45));

    final content = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 20, color: fg),
        if (widget.loading || widget.icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style:
                TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      excludeSemantics: true,
      onTap: _enabled ? widget.onPressed : null,
      child: AnimatedScale(
        scale: down ? 0.98 : 1,
        duration: dur,
        child: DecoratedBox(
          decoration: const BoxDecoration(),
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LiniyaRadii.button),
              side: _focused
                  ? BorderSide(
                      color: dark ? Colors.white : LiniyaColors.heading,
                      width: 2)
                  : (border == null
                      ? BorderSide.none
                      : BorderSide(color: border, width: 1.5)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _enabled ? widget.onPressed : null,
              onHighlightChanged: (v) => setState(() => _pressed = v),
              onFocusChange: (v) => setState(() => _focused = v),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50, minWidth: 48),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Круглая иконка-кнопка. [semanticLabel] обязателен: он же подсказка.
class LiniyaIconCircleButton extends StatelessWidget {
  const LiniyaIconCircleButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.accent = false,
    this.size = 48,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = accent
        ? LiniyaColors.accent300
        : (dark ? LiniyaColors.darkBorder : LiniyaColors.brandSubtle);
    final fg = accent
        ? LiniyaColors.accent700
        : (dark ? LiniyaColors.darkText : LiniyaColors.brand);
    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: true,
        child: SizedBox(
          width: size < 48 ? 48 : size,
          height: size < 48 ? 48 : size,
          child: Center(
            child: Material(
              color: bg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Icon(icon, color: fg, size: size * 0.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
