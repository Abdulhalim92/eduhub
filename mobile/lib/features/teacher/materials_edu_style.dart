import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../data/models/course_models.dart';

/// Токены оформления «Свежий EdTech / Образовательный» из прототипа
/// `materials-flow.html` (`body.edu`, Вариант 2):
/// мягкий мятный градиент с тетрадной сеткой в шапке, тонкие зелёные
/// рамки карточек и деликатная тень глубины.
class EduStyle {
  EduStyle._();

  static const Color headerBorderLight = Color(0x29158051); // rgba(21,128,81,.16)
  static const Color controlBorderLight = Color(0x2E158051); // rgba(21,128,81,.18)
  static const Color cardBorderLight = Color(0x24158051); // rgba(21,128,81,.14)
  static const Color cardShadowLight = Color(0x0F10241A); // rgba(16,36,26,.06)
  static const Color topicHeaderOpenLight = Color(0xFFE4F2EA);
  static const Color topicHeaderClosedLight = Color(0xFFF2F8F4);
  static const Color starGoldLight = Color(0xFFC98A00);
  static const Color itemPageGradTopLight = Color(0xFFD0EADB);
  static const Color itemPageGradMidLight = Color(0xFFE2F2E9);

  static Color cardBorder(BuildContext context) =>
      context.isDark ? LiniyaColors.darkBorder : cardBorderLight;

  static Color controlBorder(BuildContext context) =>
      context.isDark ? LiniyaColors.darkBorder : controlBorderLight;

  static Color headerDivider(BuildContext context) =>
      context.isDark ? LiniyaColors.darkBorder : headerBorderLight;

  static Color controlFill(BuildContext context) => context.isDark
      ? LiniyaColors.darkSurface.withValues(alpha: 0.9)
      : Colors.white.withValues(alpha: 0.84);

  static Color topicHeaderColor(
    BuildContext context, {
    required bool collapsed,
  }) {
    if (context.isDark) {
      return collapsed
          ? LiniyaColors.darkSurface
          : LiniyaColors.darkInfoBg.withValues(alpha: 0.65);
    }
    return collapsed ? topicHeaderClosedLight : topicHeaderOpenLight;
  }

  static Color starColor(BuildContext context, {required bool active}) {
    if (!active) return context.inkSubtle;
    return context.isDark ? LiniyaColors.accent300 : starGoldLight;
  }

  static Color courseTagBg(BuildContext context) =>
      context.isDark ? LiniyaColors.darkInfoBg : LiniyaColors.slate50;

  static Color courseTagFg(BuildContext context) =>
      context.isDark ? LiniyaColors.darkInfoFg : LiniyaColors.slate700;

  static List<Color> fullHeaderGradient(BuildContext context) => context.isDark
      ? const [Color(0xFF13291F), Color(0xFF10221A), Color(0xFF0E1B15)]
      : const [Color(0xFFCBE9D9), Color(0xFFDDF0E6), Color(0xFFECF7F0)];

  static List<Color> appBarGradient(BuildContext context) => context.isDark
      ? const [Color(0xFF13291F), Color(0xFF11251C)]
      : const [Color(0xFFCBE9D9), Color(0xFFD9EFE3)];

  static List<Color> headerContinuationGradient(BuildContext context) =>
      context.isDark
          ? const [Color(0xFF11251C), Color(0xFF10221A), Color(0xFF0E1B15)]
          : const [Color(0xFFD9EFE3), Color(0xFFE4F3EA), Color(0xFFECF7F0)];

  static List<Color> itemPageBackdropGradient(BuildContext context) =>
      context.isDark
          ? [
              const Color(0xFF13291F),
              const Color(0xFF10221A),
              Theme.of(context).scaffoldBackgroundColor,
            ]
          : [
              itemPageGradTopLight,
              itemPageGradMidLight,
              Theme.of(context).scaffoldBackgroundColor,
            ];

  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = LiniyaRadii.card,
    Color? color,
  }) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: color ?? cs.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: cardBorder(context)),
      boxShadow: context.isDark
          ? null
          : const [
              BoxShadow(
                color: cardShadowLight,
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
    );
  }

  /// Путь к обложке курса по `coverKey` из прототипа, иначе по названию.
  static String courseCoverAsset(Course course) => switch (course.coverKey) {
        'python' => LiniyaAssets.coursePython,
        'math' => LiniyaAssets.courseMath,
        'english' => LiniyaAssets.courseEnglish,
        'chess' => LiniyaAssets.coverChess,
        'code' => LiniyaAssets.coverCode,
        'library' => LiniyaAssets.coverLibrary,
        'books' => LiniyaAssets.coverBooks,
        'classroom' => LiniyaAssets.coverClassroom,
        _ => LiniyaAssets.coverForCourse(course.title),
      };

  static String plural(int n, String one, String few, String many) {
    final a = n.abs() % 10;
    final b = n.abs() % 100;
    if (a == 1 && b != 11) return one;
    if (a >= 2 && a <= 4 && (b < 12 || b > 14)) return few;
    return many;
  }

  static int parseMinutes(String dur) {
    final m = RegExp(r'(\d+)').firstMatch(dur);
    return m == null ? 0 : (int.tryParse(m.group(1)!) ?? 0);
  }

  static int courseTotalMinutes(Course c) {
    var total = 0;
    for (final s in c.sections) {
      for (final l in s.lessons) {
        total += parseMinutes(l.dur);
      }
    }
    return total;
  }

  static String durText(int min) {
    if (min <= 0) return '0 мин';
    final h = min ~/ 60;
    final m = min % 60;
    return '${h > 0 ? '$h ч' : ''}${h > 0 && m > 0 ? ' ' : ''}${m > 0 ? '$m мин' : ''}';
  }

  static String quizCfgText(QuizGroupConfig? cfg) {
    if (cfg == null) return '';
    final p = <String>[];
    String shortD(String d) => d.length >= 5 ? d.substring(0, 5) : d;
    if (cfg.openDate.isNotEmpty && cfg.closeDate.isNotEmpty) {
      p.add('${shortD(cfg.openDate)}–${shortD(cfg.closeDate)}');
    } else if (cfg.closeDate.isNotEmpty) {
      p.add('до ${shortD(cfg.closeDate)}');
    } else if (cfg.openDate.isNotEmpty) {
      p.add('с ${shortD(cfg.openDate)}');
    }
    p.add(
      cfg.attempts > 0
          ? '${cfg.attempts} ${plural(cfg.attempts, 'попытка', 'попытки', 'попыток')}'
          : 'без лимита',
    );
    p.add('проходной ${cfg.passPct}%');
    return p.join(' · ');
  }
}

/// Мятный градиент с тонкой тетрадной сеткой (`26×26 px`) для верхней зоны экрана.
class EduGridBackdrop extends StatelessWidget {
  const EduGridBackdrop({
    super.key,
    required this.child,
    this.showBottomBorder = true,
    this.colors,
  });

  final Widget child;
  final bool showBottomBorder;
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final gradColors = colors ?? EduStyle.fullHeaderGradient(context);
    final gridColor =
        dark ? const Color(0x0AFFFFFF) : const Color(0x0D158051);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradColors,
        ),
        border: showBottomBorder
            ? Border(bottom: BorderSide(color: EduStyle.headerDivider(context)))
            : null,
      ),
      child: CustomPaint(
        painter: _GridPainter(color: gridColor),
        child: child,
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 26.0;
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
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Градиентная плавающая кнопка (`18px` радиус, мягкая изумрудная тень) по прототипу `body.edu`.
class EduFab extends StatelessWidget {
  const EduFab({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon = Icons.add,
  });

  final VoidCallback onPressed;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final colors = dark
        ? [LiniyaColors.darkBrand, LiniyaColors.brand]
        : const [LiniyaColors.brandBright, LiniyaColors.brand];
    final fg = dark ? LiniyaColors.darkCanvas : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: LiniyaColors.brand.withValues(alpha: dark ? 0.25 : 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 20, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: fg),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: fg,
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

/// Компактный бейдж `.cbadge` / `.tbadge` из прототипа; безопасен внутри `Wrap`.
class EduBadge extends StatelessWidget {
  const EduBadge({
    super.key,
    required this.text,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.maxWidth = 220,
  });

  final String text;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (context.isDark ? LiniyaColors.darkSurface : LiniyaColors.slate50);
    final fg = foregroundColor ??
        (context.isDark ? LiniyaColors.darkText : LiniyaColors.slate700);
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth + 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Нумерованный заголовок раздела в ленте `.fsec` (20×20).
class EduSectionDivider extends StatelessWidget {
  const EduSectionDivider({
    super.key,
    required this.number,
    required this.title,
  });

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: context.infoBg,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: context.infoFg,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.inkSubtle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Строка «ключ — значение» `.ip-info` на странице курса / элемента.
class EduInfoRow extends StatelessWidget {
  const EduInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.labelWidth = 104,
  });

  final String label;
  final String value;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: context.inkSubtle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                color: context.isDark
                    ? LiniyaColors.darkText
                    : LiniyaColors.slate700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Верхний градиентный фон `.ipage` / `.detail` по прототипу `body.edu`.
class EduItemPageBackdrop extends StatelessWidget {
  const EduItemPageBackdrop({super.key, this.height = 176});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: height,
      child: EduGridBackdrop(
        showBottomBorder: false,
        colors: EduStyle.itemPageBackdropGradient(context),
        child: const SizedBox.expand(),
      ),
    );
  }
}

