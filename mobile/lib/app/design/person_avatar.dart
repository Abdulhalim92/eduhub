import 'package:flutter/material.dart';

import '../theme.dart';

/// Инициалы по имени: первые буквы первых двух слов, в верхнем регистре.
String initialsOf(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final buf = StringBuffer();
  for (final p in parts.take(2)) {
    buf.write(String.fromCharCode(p.runes.first));
  }
  return buf.toString().toUpperCase();
}

/// Круглый аватар с инициалами; цвет стабилен для имени (`AvatarPalette`).
class LiniyaAvatar extends StatelessWidget {
  const LiniyaAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.ringColor,
  });

  final String name;
  final double size;

  /// Обводка (например, белая в стеке аватаров на тёмной карточке).
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final p = AvatarPalette.forName(name);
    final dark = context.isDark;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: dark ? p.darkBg : p.bg,
          shape: BoxShape.circle,
          border: ringColor == null
              ? null
              : Border.all(color: ringColor!, width: 2),
        ),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontSize: size / 3 < 12 ? 12 : size / 3,
            fontWeight: FontWeight.w700,
            color: dark ? p.darkFg : p.fg,
          ),
        ),
      ),
    );
  }
}

/// Стек перекрывающихся аватаров (до [max] штук), как в герое «Мой день».
class LiniyaAvatarStack extends StatelessWidget {
  const LiniyaAvatarStack({
    super.key,
    required this.names,
    this.size = 34,
    this.max = 5,
    this.ringColor = LiniyaColors.surface,
  });

  final List<String> names;
  final double size;
  final int max;
  final Color ringColor;

  @override
  Widget build(BuildContext context) {
    final shown = names.take(max).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final step = size * 0.72;
    return SizedBox(
      width: step * (shown.length - 1) + size,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: LiniyaAvatar(
                  name: shown[i], size: size, ringColor: ringColor),
            ),
        ],
      ),
    );
  }
}
