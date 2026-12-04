import 'package:flutter/material.dart';

/// Дизайн-токены «Линии» (docs/design/ui-principles.md). Стиль: плоский и чистый —
/// нейтральный светлый холст, белые карточки, ОДИН акцентный цвет.
///
/// Как сменить акцент (например, на фиолетовый): изменить ТОЛЬКО [_accent]
/// (например, `0xFF4F46E5`). Оттенки `brandDark`, `brandLight`, `brandSubtle`
/// и `darkBrand` вычисляются из него константными выражениями.
class LiniyaColors {
  LiniyaColors._();

  // --- Акцент (единственная точка смены) ---
  static const int _accent = 0xFF3C5C73;
  static const int _r = (_accent >> 16) & 0xFF;
  static const int _g = (_accent >> 8) & 0xFF;
  static const int _b = _accent & 0xFF;

  static const Color brand = Color(_accent);
  // Темнее на 25 %.
  static const Color brandDark =
      Color.fromARGB(255, _r * 75 ~/ 100, _g * 75 ~/ 100, _b * 75 ~/ 100);
  // Светлее на 82 % и 89 % (подложки, выбранные состояния).
  static const Color brandLight = Color.fromARGB(
      255,
      _r + (255 - _r) * 82 ~/ 100,
      _g + (255 - _g) * 82 ~/ 100,
      _b + (255 - _b) * 82 ~/ 100);
  static const Color brandSubtle = Color.fromARGB(
      255,
      _r + (255 - _r) * 89 ~/ 100,
      _g + (255 - _g) * 89 ~/ 100,
      _b + (255 - _b) * 89 ~/ 100);
  // Акцент для тёмной темы: светлее на 45 %.
  static const Color darkBrand = Color.fromARGB(
      255,
      _r + (255 - _r) * 45 ~/ 100,
      _g + (255 - _g) * 45 ~/ 100,
      _b + (255 - _b) * 45 ~/ 100);

  // --- Нейтральные токены (светлая тема) ---
  /// Холст страницы: нейтральный светло-серый, как у omuz.tj.
  static const Color canvas = Color(0xFFF4F5F7);
  static const Color surface = Colors.white;
  static const Color slate50 = Color(0xFFF7F8FA);
  static const Color slate100 = Color(0xFFEEF0F3);
  static const Color slate200 = Color(0xFFE1E4E8);
  static const Color slate300 = Color(0xFFC5CAD1);
  static const Color slate500 = Color(0xFF6B7280);
  static const Color slate700 = Color(0xFF374151);

  static const Color heading = Color(0xFF111827);
  static const Color sidebar = Color(0xFF2D384A);

  // Статусы «успех» — бирюзовые
  static const Color emerald50 = Color(0xFFEAF5F3);
  static const Color emerald100 = Color(0xFFD3ECE8);
  static const Color emerald600 = Color(0xFF2E7B81);
  static const Color emerald700 = Color(0xFF25666C);
  static const Color emerald800 = Color(0xFF1B464C);

  // Предупреждения и ошибки
  static const Color amber50 = Color(0xFFFFFBEB);
  static const Color amber200 = Color(0xFFFDE68A);
  static const Color amber700 = Color(0xFFB45309);

  static const Color red50 = Color(0xFFFEF2F2);
  static const Color red200 = Color(0xFFFECACA);
  static const Color red600 = Color(0xFFDC2626);
  static const Color red700 = Color(0xFFB91C1C);

  // Тёплый акцент (янтарная гамма): только баллы, серии, награды.
  static const Color accent50 = Color(0xFFFFF6E0);
  static const Color accent100 = Color(0xFFFFEBBD);
  static const Color accent300 = Color(0xFFFFCF70);
  static const Color accent500 = Color(0xFFF5A524);
  static const Color accent600 = Color(0xFFD98A0B);
  static const Color accent700 = Color(0xFF8A4B08);

  /// Едва заметная тень карточек (одна, вместо двухслойной).
  static const Color shadowSoft = Color(0x0F111827);

  // --- Тёмная тема (те же роли, нейтральные тона) ---
  static const Color darkCanvas = Color(0xFF0E1116);
  static const Color darkSurface = Color(0xFF171B21);
  static const Color darkBorder = Color(0xFF2A2F37);
  static const Color darkText = Color(0xFFF1F5F9);
  static const Color darkSubtext = Color(0xFF9AA3AF);
  static const Color darkHeader = Color(0xFF171B21);
  static const Color darkAccentBg = Color(0xFF3D2F14);
  static const Color darkRedBg = Color(0xFF4A2229);
  static const Color darkRedFg = Color(0xFFF4B3BC);
  static const Color darkInfoBg = Color(0xFF243447);
  static const Color darkInfoFg = Color(0xFFB9D3E6);
  static const Color darkEmeraldFg = Color(0xFFBFEAE5);
}

/// Пара цветов предмета: фон и контрастный цвет значка/текста (светлая и тёмная тема).
class SubjectPalette {
  const SubjectPalette({
    required this.bg,
    required this.fg,
    required this.darkBg,
    required this.darkFg,
  });

  final Color bg;
  final Color fg;
  final Color darkBg;
  final Color darkFg;

  static const english = SubjectPalette(
    bg: Color(0xFFE3EEFB),
    fg: Color(0xFF1F4E8C),
    darkBg: Color(0xFF1B3350),
    darkFg: Color(0xFFA9CBF2),
  );
  static const math = SubjectPalette(
    bg: Color(0xFFFCE8DC),
    fg: Color(0xFF9A3F12),
    darkBg: Color(0xFF4A2C1E),
    darkFg: Color(0xFFF5BE9C),
  );
  static const it = SubjectPalette(
    bg: Color(0xFFECE6F8),
    fg: Color(0xFF5233A0),
    darkBg: Color(0xFF30284F),
    darkFg: Color(0xFFCDBFF2),
  );
  static const russian = SubjectPalette(
    bg: Color(0xFFFBE4E6),
    fg: Color(0xFF9B2335),
    darkBg: Color(0xFF4A2229),
    darkFg: Color(0xFFF4B3BC),
  );
  static const prep = SubjectPalette(
    bg: Color(0xFFE2F3E8),
    fg: Color(0xFF1F6B3F),
    darkBg: Color(0xFF1D3D2B),
    darkFg: Color(0xFFA6DDBC),
  );
  static const chess = SubjectPalette(
    bg: Color(0xFFF3EAD9),
    fg: Color(0xFF6B4A12),
    darkBg: Color(0xFF45381F),
    darkFg: Color(0xFFE6CE9B),
  );
  static const fallback = SubjectPalette(
    bg: LiniyaColors.brandLight,
    fg: LiniyaColors.brandDark,
    darkBg: Color(0xFF243447),
    darkFg: Color(0xFFB9D3E6),
  );
}

/// Оформление предмета (цвета + значок) по названию курса или группы.
class SubjectStyle {
  const SubjectStyle._(this.palette, this.icon);

  final SubjectPalette palette;
  final IconData icon;

  Color background(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? palette.darkBg
          : palette.bg;

  Color foreground(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? palette.darkFg
          : palette.fg;

  static const _english =
      SubjectStyle._(SubjectPalette.english, Icons.translate_rounded);
  static const _math =
      SubjectStyle._(SubjectPalette.math, Icons.calculate_rounded);
  static const _it = SubjectStyle._(SubjectPalette.it, Icons.code_rounded);
  static const _russian =
      SubjectStyle._(SubjectPalette.russian, Icons.menu_book_rounded);
  static const _prep =
      SubjectStyle._(SubjectPalette.prep, Icons.edit_note_rounded);
  static const _chess =
      SubjectStyle._(SubjectPalette.chess, Icons.extension_rounded);
  static const _default =
      SubjectStyle._(SubjectPalette.fallback, Icons.school_rounded);

  static bool _has(String t, List<String> keys) =>
      keys.any((k) => t.contains(k));

  /// Подбор по ключевым словам (RU/TJ/EN); без совпадения — нейтральный стиль.
  static SubjectStyle of(String? subjectName) {
    final t = (subjectName ?? '').toLowerCase();
    if (t.isEmpty) return _default;
    if (_has(t, ['русск', 'russian', 'русӣ'])) return _russian;
    if (_has(t, ['english', 'англ', 'ielts', 'toefl', 'лингв', 'inglis'])) {
      return _english;
    }
    if (_has(t, ['матем', 'math', 'алгебр', 'геометр', 'физ', 'нцт', 'риёз'])) {
      return _math;
    }
    if (_has(t, [
          'python',
          'web',
          'html',
          'code',
          'программ',
          'информат',
          'scratch',
          'барномас',
        ]) ||
        RegExp(r'\b(it|js)\b').hasMatch(t)) {
      return _it;
    }
    if (_has(t, ['шахмат', 'chess', 'робот', 'шоҳмот'])) return _chess;
    if (_has(t, ['подгот', 'prep', 'экзам', 'абитур', 'омодагӣ', 'тест'])) {
      return _prep;
    }
    return _default;
  }
}

/// Радиусы и размеры, общие для кнопок, карточек и полей.
class LiniyaRadii {
  LiniyaRadii._();

  static const double button = 12;
  static const double card = 12;
  static const double field = 10;
  static const double sheet = 20;
}

/// Шкала шрифтов: заголовок экрана, раздел, заголовок карточки, текст, подпись.
class LiniyaType {
  LiniyaType._();

  static const double screenTitle = 22;
  static const double sectionTitle = 18;
  static const double cardTitle = 15;
  static const double body = 14;
  static const double caption = 12;
  static const double kpi = 28;

  /// Цифры одной ширины: суммы и счётчики не «пляшут».
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];
}

/// Доступ к цветам по теме без повторения `Theme.of(context).brightness`.
extension LiniyaThemeColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  /// Основной цвет текста.
  Color get ink => Theme.of(this).colorScheme.onSurface;

  /// Второстепенный текст и подписи.
  Color get inkSubtle =>
      isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500;

  /// Тонкая граница и разделители.
  Color get hairline =>
      isDark ? LiniyaColors.darkBorder : LiniyaColors.slate100;

  /// Единый акцент интерфейса (числа, значки, ссылки, главная кнопка).
  Color get accent => Theme.of(this).colorScheme.primary;
}

const _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(LiniyaRadii.button)),
);

TextTheme _textTheme(TextTheme base, Color body, Color heading) {
  // Иерархия: заголовок экрана 22/800, раздел 18/700, заголовок карточки 15/700,
  // основной текст 14, подпись 12; цифры одной ширины.
  const tab = LiniyaType.tabular;
  return base.copyWith(
    headlineSmall: base.headlineSmall?.copyWith(
        fontSize: LiniyaType.screenTitle,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: heading),
    titleLarge: base.titleLarge?.copyWith(
        fontSize: LiniyaType.sectionTitle,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: heading),
    titleMedium: base.titleMedium?.copyWith(
        fontSize: LiniyaType.cardTitle,
        fontWeight: FontWeight.w700,
        color: heading,
        fontFeatures: tab),
    bodyMedium: base.bodyMedium
        ?.copyWith(fontSize: LiniyaType.body, color: body, fontFeatures: tab),
    bodySmall: base.bodySmall?.copyWith(
        fontSize: LiniyaType.caption, color: body, fontFeatures: tab),
  );
}

ThemeData _build({required bool dark}) {
  final primary = dark ? LiniyaColors.darkBrand : LiniyaColors.brand;
  final onPrimary = dark ? LiniyaColors.darkCanvas : Colors.white;
  final surface = dark ? LiniyaColors.darkSurface : LiniyaColors.surface;
  final canvas = dark ? LiniyaColors.darkCanvas : LiniyaColors.canvas;
  final border = dark ? LiniyaColors.darkBorder : LiniyaColors.slate200;
  final hairline = dark ? LiniyaColors.darkBorder : LiniyaColors.slate100;
  final onSurface = dark ? LiniyaColors.darkText : LiniyaColors.heading;
  final subtle = dark ? LiniyaColors.darkSubtext : LiniyaColors.slate500;

  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      brightness: dark ? Brightness.dark : Brightness.light,
      seedColor: LiniyaColors.brand,
      primary: primary,
      onPrimary: onPrimary,
      secondary: LiniyaColors.emerald600,
      onSecondary: Colors.white,
      tertiary: LiniyaColors.accent500,
      onTertiary: LiniyaColors.accent700,
      surface: surface,
      onSurface: onSurface,
      error: LiniyaColors.red600,
    ),
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(LiniyaRadii.field),
    borderSide: BorderSide(color: border),
  );

  final outlinedSide = WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.focused)) {
      return BorderSide(color: primary, width: 2);
    }
    return BorderSide(color: border);
  });

  // Нажатие без «объёма»: цвет чуть темнеет, тени нет.
  final pressedOverlay = WidgetStateProperty.resolveWith((states) =>
      states.contains(WidgetState.pressed)
          ? onPrimary.withValues(alpha: 0.14)
          : null);

  // Стили строятся от шрифтов платформенной типографики (а не «с нуля»), чтобы
  // кнопки, заголовок панели и меню сохраняли то же семейство шрифта, что и тексты.
  final tt = base.textTheme;
  final labelLarge = tt.labelLarge ?? const TextStyle();

  return base.copyWith(
    scaffoldBackgroundColor: canvas,
    textTheme: _textTheme(base.textTheme, onSurface, onSurface),
    dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
    // Простая верхняя панель: поверхность, заголовок слева, значки справа,
    // тонкая линия снизу.
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: hairline)),
      iconTheme: IconThemeData(color: onSurface),
      actionsIconTheme: IconThemeData(color: onSurface),
      titleTextStyle: (tt.titleLarge ?? const TextStyle()).copyWith(
        color: onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    // Карточка: белая, радиус 12, тонкая светлая граница, без тени.
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        side: BorderSide(color: hairline),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: subtle,
      titleTextStyle: (tt.titleMedium ?? const TextStyle()).copyWith(
          fontSize: 15, fontWeight: FontWeight.w600, color: onSurface),
      subtitleTextStyle: (tt.bodyMedium ?? const TextStyle())
          .copyWith(fontSize: 13, color: subtle),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.field),
        borderSide: BorderSide(color: primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.field),
        borderSide: const BorderSide(color: LiniyaColors.red600),
      ),
    ),
    // Основная кнопка: плоский цвет акцента, радиус 12, без тени.
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ).copyWith(overlayColor: pressedOverlay),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ).copyWith(overlayColor: pressedOverlay),
    ),
    // Вторичная кнопка: контурная, на цвете поверхности.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? LiniyaColors.darkText : LiniyaColors.brand,
        backgroundColor: surface,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      ).copyWith(side: outlinedSide),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(48, 48),
        shape: _buttonShape,
        textStyle:
            labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: onPrimary,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card + 2),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LiniyaRadii.field)),
      side: BorderSide(color: border),
      backgroundColor: surface,
      selectedColor: dark ? LiniyaColors.darkInfoBg : LiniyaColors.brandLight,
      labelStyle: labelLarge.copyWith(
          fontSize: 13, fontWeight: FontWeight.w600, color: onSurface),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: surface,
        foregroundColor: onSurface,
        selectedBackgroundColor:
            dark ? LiniyaColors.darkInfoBg : LiniyaColors.brandLight,
        selectedForegroundColor: dark ? Colors.white : LiniyaColors.brandDark,
        side: BorderSide(color: border),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: hairline,
      linearMinHeight: 8,
      borderRadius: BorderRadius.circular(8),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(LiniyaRadii.sheet)),
      ),
      showDragHandle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card + 4),
      ),
    ),
    // Нижнее меню: значок и подпись, выбранный пункт — акцент и жирный шрифт, без «таблетки».
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 64,
      indicatorColor: Colors.transparent,
      indicatorShape: const RoundedRectangleBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return (tt.labelSmall ?? const TextStyle()).copyWith(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? primary : subtle,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? primary : subtle);
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: Colors.transparent,
      indicatorShape: const RoundedRectangleBorder(),
      selectedIconTheme: IconThemeData(color: primary),
      unselectedIconTheme: IconThemeData(color: subtle),
      selectedLabelTextStyle:
          labelLarge.copyWith(color: primary, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: labelLarge.copyWith(color: subtle),
    ),
  );
}

ThemeData buildLiniyaTheme() => _build(dark: false);

ThemeData buildLiniyaDarkTheme() => _build(dark: true);
