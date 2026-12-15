import 'package:flutter/material.dart';

import '../theme.dart';
import 'components.dart';

/// Плитка-показатель эскиза: число крупно, подпись мелко. Нажатие — [onTap].
class LiniyaStatTile extends StatelessWidget {
  const LiniyaStatTile({
    super.key,
    required this.value,
    required this.label,
    this.valueColor,
    this.onTap,
  });

  final String value;
  final String label;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LiniyaCard(
      onTap: onTap,
      radius: LiniyaRadii.cardLarge - 2,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 22,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: valueColor ?? context.successFg,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style:
                TextStyle(fontSize: 12, height: 1.25, color: context.inkSubtle),
          ),
        ],
      ),
    );
  }
}

/// Квадратный значок 40×40 со скруглением 13 (левая часть строки-карточки).
class LiniyaIconBox extends StatelessWidget {
  const LiniyaIconBox({
    super.key,
    required this.icon,
    this.background,
    this.foreground,
    this.size = 40,
  });

  final IconData icon;
  final Color? background;
  final Color? foreground;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: background ?? context.successBg.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon,
            size: size / 2 + 2, color: foreground ?? context.successFg),
      ),
    );
  }
}

/// Строка-карточка эскиза: [leading], заголовок 15/700, подпись 13, [trailing]
/// (шеврон по умолчанию, если есть [onTap]). Радиус 18, минимальная высота 62.
class LiniyaRowCard extends StatelessWidget {
  const LiniyaRowCard({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.borderColor,
    this.background,
    this.minHeight = 62,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? borderColor;
  final Color? background;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final end = trailing ??
        (onTap != null
            ? Icon(Icons.chevron_right_rounded,
                size: 22, color: context.inkSubtle)
            : null);
    return LiniyaCard(
      onTap: onTap,
      color: background,
      borderColor: borderColor,
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight - 20),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: context.ink,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: context.inkSubtle,
                      ),
                    ),
                ],
              ),
            ),
            if (end != null) ...[const SizedBox(width: 8), end],
          ],
        ),
      ),
    );
  }
}
