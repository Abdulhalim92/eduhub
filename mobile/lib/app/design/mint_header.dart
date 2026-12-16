import 'package:flutter/material.dart';

import '../theme.dart';

/// Мятный градиент с тетрадной сеткой 24×24 px (верхняя зона экрана кабинета
/// преподавателя). Цвета берутся из токенов `LiniyaColors.mintHeader*`.
class LiniyaGridBackdrop extends StatelessWidget {
  const LiniyaGridBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [
                  LiniyaColors.darkHeaderTop,
                  LiniyaColors.darkHeaderBottom
                ]
              : const [
                  LiniyaColors.mintHeaderTop,
                  LiniyaColors.mintHeaderBottom
                ],
        ),
      ),
      child: CustomPaint(
        painter: _HeaderGridPainter(
          dark ? LiniyaColors.darkHeaderGridLine : LiniyaColors.headerGridLine,
        ),
        child: child,
      ),
    );
  }
}

class _HeaderGridPainter extends CustomPainter {
  const _HeaderGridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 24.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_HeaderGridPainter old) => old.color != color;
}

/// Круглая кнопка на мятной шапке (42 px, полупрозрачно-белая): «назад»,
/// колокольчик и т.п. [badge] > 0 рисует счётчик в углу. Вместо значка можно
/// передать [child] (например, аватар): он занимает круг 42 px целиком.
class LiniyaHeaderButton extends StatelessWidget {
  const LiniyaHeaderButton({
    super.key,
    this.icon,
    this.child,
    required this.semanticLabel,
    required this.onPressed,
    this.badge = 0,
  }) : assert(icon != null || child != null);

  final IconData? icon;
  final Widget? child;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fill = dark
        ? LiniyaColors.darkSurface.withValues(alpha: 0.7)
        : LiniyaColors.surface.withValues(alpha: 0.7);
    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: true,
        child: SizedBox(
          width: 46,
          height: 46,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Material(
                color: fill,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: child ??
                        Icon(icon, size: 22, color: context.onHeader),
                  ),
                ),
              ),
              if (badge > 0)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: context.accent,
                      borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                      border: Border.all(
                        color: dark
                            ? LiniyaColors.darkSurface
                            : LiniyaColors.surface,
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Мятная шапка экрана: сетка, заголовок с подзаголовком, кнопка «назад» в
/// круге слева, действия справа и необязательный блок [extra] (вкладки, поиск,
/// чипы). Заменяет `AppBar` на экранах кабинета преподавателя; ставится первым
/// элементом `Column` в теле экрана и сама отступает от строки состояния.
class LiniyaMintHeader extends StatelessWidget {
  const LiniyaMintHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.onBack,
    this.backLabel,
    this.actions = const [],
    this.extra,
    this.compactTitle,
  });

  final String title;

  /// Подзаголовок обычным текстом. Для интерактивного (выбор центра) — [subtitleWidget].
  final String? subtitle;
  final Widget? subtitleWidget;

  /// Есть обработчик — слева рисуется кнопка «назад»; заголовок становится 18 px.
  final VoidCallback? onBack;
  final String? backLabel;
  final List<Widget> actions;
  final Widget? extra;

  /// Принудительно мелкий заголовок (18 px) даже без кнопки «назад».
  final bool? compactTitle;

  @override
  Widget build(BuildContext context) {
    final compact = compactTitle ?? onBack != null;
    final top = MediaQuery.paddingOf(context).top;
    final sub = subtitleWidget ??
        (subtitle == null
            ? null
            : Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: context.onHeaderMuted,
                ),
              ));
    return LiniyaGridBackdrop(
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, extra == null ? 12 : 10),
              child: Row(
                children: [
                  if (onBack != null) ...[
                    LiniyaHeaderButton(
                      key: const Key('headerBack'),
                      icon: Icons.arrow_back_rounded,
                      semanticLabel: backLabel ??
                          MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 18 : 24,
                              height: compact ? 1.3 : 1.25,
                              fontWeight: FontWeight.w800,
                              letterSpacing: compact ? 0 : -0.3,
                              color: context.onHeader,
                            ),
                          ),
                        ),
                        if (sub != null) sub,
                      ],
                    ),
                  ),
                  for (var i = 0; i < actions.length; i++) ...[
                    const SizedBox(width: 8),
                    actions[i],
                  ],
                ],
              ),
            ),
            if (extra != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: extra,
              ),
          ],
        ),
      ),
    );
  }
}
