import 'package:flutter/material.dart';

import '../theme.dart';

/// Чип-«таблетка» эскиза: высота 40, радиус 20; выбранный — заливка акцентом.
class LiniyaPillChip extends StatelessWidget {
  const LiniyaPillChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Theme.of(context).colorScheme.onPrimary : context.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color:
            selected ? context.accent : Theme.of(context).colorScheme.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? context.accent : context.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            // widthFactor: 1 — чип по ширине содержимого в Wrap (Container с
            // alignment растягивался бы на всю доступную ширину).
            child: Center(
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Горизонтальный ряд чипов с прокруткой.
class LiniyaPillChipRow extends StatelessWidget {
  const LiniyaPillChipRow({super.key, required this.chips});

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            chips[i],
          ],
        ],
      ),
    );
  }
}

/// Сегмент-вкладки эскиза: полупрозрачная подложка, активный сегмент белый с
/// тенью и текстом цвета бренда. Ставится в `extra` мятной шапки.
class LiniyaSegmentTabs extends StatelessWidget {
  const LiniyaSegmentTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.tabKeys,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// Необязательные ключи сегментов (по одному на подпись) — для тестов.
  final List<Key>? tabKeys;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final track = dark
        ? LiniyaColors.darkSurface.withValues(alpha: 0.65)
        : LiniyaColors.surface.withValues(alpha: 0.65);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              key: tabKeys != null && i < tabKeys!.length ? tabKeys![i] : null,
              child: Semantics(
                button: true,
                selected: i == selected,
                label: labels[i],
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Container(
                    height: 38,
                    alignment: Alignment.center,
                    decoration: i == selected
                        ? BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                color: LiniyaColors.shadowSoft,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          )
                        : null,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            i == selected ? FontWeight.w800 : FontWeight.w600,
                        color: i == selected
                            ? (dark
                                ? LiniyaColors.darkText
                                : LiniyaColors.success800)
                            : context.inkSubtle,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
