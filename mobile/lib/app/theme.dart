import 'package:flutter/material.dart';

import 'design/motion.dart';

/// Дизайн-токены «Линии» (стиль «Свежий EdTech»): мягкий мятный холст,
/// скруглённые белые карточки с тонкой границей, воздушный AppBar и свежий
/// изумрудный акцент.
///
/// Как сменить акцент: изменить ТОЛЬКО [_accent]. Оттенки `brandDark`,
/// `brandLight`, `brandSubtle` и `darkBrand` вычисляются из него константными
/// выражениями.
///
/// Правило доступности: бренд и «оплачено/успех» одного зелёного семейства,
/// поэтому статус успеха никогда не держится на цвете одном: он всегда с
/// галочкой и текстом (см. `StatusPill`) и не выглядит как кнопка.
class LiniyaColors {
  LiniyaColors._();

  // --- Акцент (единственная точка смены) ---
  static const int _accent = 0xFF158051;
  static const int _r = (_accent >> 16) & 0xFF;
  static const int _g = (_accent >> 8) & 0xFF;
  static const int _b = _accent & 0xFF;

  static const Color brand = Color(_accent);
  static const Color brandBright = Color(0xFF1E9B63);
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

  // --- Нейтральные токены (светлая тема, свежий мятный подтон) ---
  /// Мягкий мятно-серый холст: белые карточки естественно выделяются на фоне.
  static const Color canvas = Color(0xFFF4F7F5);
  static const Color surface = Colors.white;
  /// Светлая полоса (KPI, тональные блоки).
  static const Color slate50 = Color(0xFFEDF5F0);
  /// Тонкая линия-разделитель и граница карточек.
  static const Color slate100 = Color(0xFFE0EBE4);
  static const Color slate200 = Color(0xFFC8DBD0);
  /// Контур полей и второстепенных элементов.
  static const Color slate300 = Color(0xFFA7C2B3);
  /// Второстепенный текст.
  static const Color slate500 = Color(0xFF5D7366);
  static const Color slate700 = Color(0xFF2D4035);

  static const Color heading = Color(0xFF10241A);
  static const Color sidebar = Color(0xFF143827);

  // Статусы «успех»: тот же зелёный, всегда с галочкой и текстом.
  static const Color success50 = Color(0xFFEAF7F0);
  static const Color success100 = Color(0xFFD6EFE2);
  static const Color success600 = Color(0xFF1E8E5A);
  static const Color success700 = Color(0xFF158051);
  static const Color success800 = Color(0xFF0F5737);

  // Предупреждения и ошибки
  static const Color amber50 = Color(0xFFFFF4DC);
  static const Color amber200 = Color(0xFFFDE68A);
  static const Color amber700 = Color(0xFF8A5A00);

  static const Color red50 = Color(0xFFFDE8E6);
  static const Color red200 = Color(0xFFF5C2BC);
  static const Color red600 = Color(0xFFC02B1F);
  static const Color red700 = Color(0xFF931E15);

  // Тёплый акцент (янтарная гамма): баллы, награды, промо.
  static const Color accent50 = Color(0xFFFFF7E6);
  static const Color accent100 = Color(0xFFFFECC2);
  static const Color accent300 = Color(0xFFFFCF70);
  static const Color accent500 = Color(0xFFF59E0B);
  static const Color accent600 = Color(0xFFD97706);
  static const Color accent700 = Color(0xFF8A4B08);

  /// Мягкая тень карточек и плавающих слоёв.
  static const Color shadowSoft = Color(0x0D10241A);

  // Слои над фото и картой (подложка заголовка, подписи, метки).
  static const Color scrimDeep = Color(0xE6102A1D);
  static const Color scrimMid = Color(0xCC164A32);
  static const Color scrimSoft = Color(0xB31E8555);
  /// Светлая подпись на тёмной подложке.
  static const Color onScrimMint = Color(0xFFC8EFE0);
  /// Почти чёрный для значков поверх светлой подложки.
  static const Color ink900 = Color(0xFF10241A);
  /// Бронзовый для 3-го места рейтинга.
  static const Color bronze = Color(0xFF8A5A00);

  // Карта каталога (рисуется кодом, поэтому токены, а не литералы).
  static const Color mapLand = Color(0xFFEAF2ED);
  static const Color mapPark = Color(0xFFD6ECDF);
  static const Color mapWater = Color(0xFFBBD8ED);
  static const Color mapDarkLand = Color(0xFF18241E);
  static const Color mapDarkPark = Color(0xFF1D342C);
  static const Color mapDarkWater = Color(0xFF214A6B);
  static const Color mapDarkRoad = Color(0xFF2B3D34);

  // --- Тёмная тема (глубокий графитово-изумрудный холст) ---
  static const Color darkCanvas = Color(0xFF0B110E);
  static const Color darkSurface = Color(0xFF141E19);
  static const Color darkBorder = Color(0xFF24342B);
  static const Color darkText = Color(0xFFEDF5F0);
  static const Color darkSubtext = Color(0xFF96ADA0);
  /// Глубокий изумрудный для тёмных баннеров юнитов в тёмной теме.
  static const Color darkHeader = Color(0xFF154D32);
  static const Color darkAccentBg = Color(0xFF3A2C12);
  static const Color darkRedBg = Color(0xFF472027);
  static const Color darkRedFg = Color(0xFFF5B6BF);
  static const Color darkInfoBg = Color(0xFF1B3628);
  static const Color darkInfoFg = Color(0xFFBAE3CC);
  static const Color darkSuccessFg = Color(0xFFC8EFE0);

  // --- Мятная шапка с тетрадной сеткой (кабинет преподавателя) ---
  static const Color mintHeaderTop = Color(0xFFD7ECDF);
  static const Color mintHeaderBottom = Color(0xFFE8F4EC);

  /// Линия сетки на шапке (зелёный с малой непрозрачностью).
  static const Color headerGridLine = Color(0x14158051);
  static const Color darkHeaderTop = Color(0xFF13291F);
  static const Color darkHeaderBottom = Color(0xFF0E1B15);
  static const Color darkHeaderGridLine = Color(0x0AFFFFFF);

  // --- Синий: статус «уважительная причина», аватары ---
  static const Color blue50 = Color(0xFFE5EEFA);
  static const Color blue500 = Color(0xFF3B6FB6);
  static const Color blue700 = Color(0xFF1F4A8A);
  static const Color darkBlueBg = Color(0xFF1B3350);
  static const Color darkBlueFg = Color(0xFFA9CBF2);

  // --- Янтарь для полос статуса «опоздал» и обводок ---
  static const Color amberStripe = Color(0xFFD49A1F);

  // --- Диаграммы доходов: различимые оттенки для светлой и тёмной темы ---
  // Данные не кодируются одним цветом: в каждой диаграмме есть подписи.
  static const Color chartFixed = Color(0xFF158051);
  static const Color chartPerHead = Color(0xFF3B6FB6);
  static const Color chartRevShare = Color(0xFFD97706);
  static const Color chartSubstitution = Color(0xFF7E57B5);
  static const Color chartOther = Color(0xFF5D7366);
  static const Color chartBonus = Color(0xFFB83B73);
  static const Color chartMonthBar = Color(0xFFA7C2B3);
  static const Color darkChartFixed = Color(0xFF4FC38A);
  static const Color darkChartPerHead = Color(0xFF7FAEE8);
  static const Color darkChartRevShare = Color(0xFFF2B35C);
  static const Color darkChartSubstitution = Color(0xFFB99BE6);
  static const Color darkChartOther = Color(0xFF96ADA0);
  static const Color darkChartBonus = Color(0xFFEE8DB5);
  static const Color darkChartMonthBar = Color(0xFF3F5A4B);
}

/// Пара «фон / буквы» цветного аватара по имени.
class AvatarPalette {
  const AvatarPalette(this.bg, this.fg, this.darkBg, this.darkFg);

  final Color bg;
  final Color fg;
  final Color darkBg;
  final Color darkFg;

  static const List<AvatarPalette> all = [
    AvatarPalette(Color(0xFFDDEFE4), Color(0xFF0F5737), Color(0xFF1D3D2B),
        Color(0xFFA6DDBC)),
    AvatarPalette(Color(0xFFE5EEFA), Color(0xFF1F4A8A), Color(0xFF1B3350),
        Color(0xFFA9CBF2)),
    AvatarPalette(Color(0xFFFFF1D6), Color(0xFF7A4E00), Color(0xFF3A2C12),
        Color(0xFFFFCF70)),
    AvatarPalette(Color(0xFFF3E5F5), Color(0xFF6A2C7A), Color(0xFF30284F),
        Color(0xFFCDBFF2)),
    AvatarPalette(Color(0xFFFDE8E6), Color(0xFF931E15), Color(0xFF472027),
        Color(0xFFF5B6BF)),
    AvatarPalette(Color(0xFFDDF3F3), Color(0xFF0B5A5A), Color(0xFF173A3A),
        Color(0xFFA3DADA)),
  ];

  /// Цвет стабилен для одного имени: сумма кодовых единиц по модулю.
  static AvatarPalette forName(String name) {
    var sum = 0;
    for (final c in name.codeUnits) {
      sum += c;
    }
    return all[sum % all.length];
  }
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
    darkBg: LiniyaColors.darkInfoBg,
    darkFg: LiniyaColors.darkInfoFg,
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

  static const double button = 14;
  static const double card = 16;

  /// Крупные карточки кабинета преподавателя (список, герой, плитки).
  static const double cardLarge = 20;
  static const double field = 14;
  /// Метки и чипы.
  static const double chip = 12;
  /// Капсулы статусов и бейджей.
  static const double pill = 999;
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

  /// Светлая полоса (KPI, тональные блоки).
  Color get altSurface =>
      isDark ? LiniyaColors.darkInfoBg.withValues(alpha: 0.45) : LiniyaColors.slate50;

  /// Текст и значки на воздушной шапке экрана.
  Color get onHeader => isDark ? LiniyaColors.darkText : LiniyaColors.heading;
  Color get onHeaderMuted =>
      isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500;

  /// Фон шапки экрана (светлая поверхность в light, глубокий графит в dark).
  Color get headerBg =>
      isDark ? LiniyaColors.darkSurface : LiniyaColors.surface;

  /// Единый акцент интерфейса (числа, значки, ссылки, главная кнопка).
  Color get accent => Theme.of(this).colorScheme.primary;

  /// Адаптивные подложки и контрастный цвет текста для статусов (light + dark).
  Color get successBg =>
      isDark ? LiniyaColors.success800 : LiniyaColors.success100;
  Color get successFg =>
      isDark ? LiniyaColors.darkSuccessFg : LiniyaColors.success800;

  Color get warningBg =>
      isDark ? LiniyaColors.darkAccentBg : LiniyaColors.amber50;
  Color get warningFg =>
      isDark ? LiniyaColors.accent300 : LiniyaColors.amber700;

  Color get dangerBg =>
      isDark ? LiniyaColors.darkRedBg : LiniyaColors.red50;
  Color get dangerFg =>
      isDark ? LiniyaColors.darkRedFg : LiniyaColors.red700;

  Color get blueBg => isDark ? LiniyaColors.darkBlueBg : LiniyaColors.blue50;
  Color get blueFg => isDark ? LiniyaColors.darkBlueFg : LiniyaColors.blue700;

  /// Цвета диаграмм доходов (см. `LiniyaColors.chart*`).
  Color get chartFixed =>
      isDark ? LiniyaColors.darkChartFixed : LiniyaColors.chartFixed;
  Color get chartPerHead =>
      isDark ? LiniyaColors.darkChartPerHead : LiniyaColors.chartPerHead;
  Color get chartRevShare =>
      isDark ? LiniyaColors.darkChartRevShare : LiniyaColors.chartRevShare;
  Color get chartSubstitution => isDark
      ? LiniyaColors.darkChartSubstitution
      : LiniyaColors.chartSubstitution;
  Color get chartOther =>
      isDark ? LiniyaColors.darkChartOther : LiniyaColors.chartOther;
  Color get chartBonus =>
      isDark ? LiniyaColors.darkChartBonus : LiniyaColors.chartBonus;
  Color get chartMonthBar =>
      isDark ? LiniyaColors.darkChartMonthBar : LiniyaColors.chartMonthBar;

  Color get infoBg =>
      isDark ? LiniyaColors.darkInfoBg : LiniyaColors.brandSubtle;
  Color get infoFg =>
      isDark ? LiniyaColors.darkInfoFg : LiniyaColors.brandDark;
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
        letterSpacing: -0.3,
        height: 1.22,
        color: heading),
    titleLarge: base.titleLarge?.copyWith(
        fontSize: LiniyaType.sectionTitle,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
        height: 1.25,
        color: heading),
    titleMedium: base.titleMedium?.copyWith(
        fontSize: LiniyaType.cardTitle,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: heading,
        fontFeatures: tab),
    bodyMedium: base.bodyMedium?.copyWith(
        fontSize: LiniyaType.body,
        height: 1.4,
        color: body,
        fontFeatures: tab),
    bodySmall: base.bodySmall?.copyWith(
        fontSize: LiniyaType.caption,
        height: 1.35,
        color: body,
        fontFeatures: tab),
  );
}

ThemeData _build({required bool dark}) {
  final primary = dark ? LiniyaColors.darkBrand : LiniyaColors.brand;
  final onPrimary = dark ? LiniyaColors.darkCanvas : Colors.white;
  final surface = dark ? LiniyaColors.darkSurface : LiniyaColors.surface;
  final canvas = dark ? LiniyaColors.darkCanvas : LiniyaColors.canvas;
  final header = dark ? LiniyaColors.darkSurface : LiniyaColors.surface;
  final border = dark ? LiniyaColors.darkBorder : LiniyaColors.slate200;
  final hairline = dark ? LiniyaColors.darkBorder : LiniyaColors.slate100;
  final onSurface = dark ? LiniyaColors.darkText : LiniyaColors.heading;
  final subtle = dark ? LiniyaColors.darkSubtext : LiniyaColors.slate500;
  final fieldFill = dark ? const Color(0xFF19251E) : const Color(0xFFEFF5F1);
  final tonalBg = dark
      ? LiniyaColors.darkInfoBg.withValues(alpha: 0.72)
      : LiniyaColors.brandSubtle;

  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      brightness: dark ? Brightness.dark : Brightness.light,
      seedColor: LiniyaColors.brand,
      primary: primary,
      onPrimary: onPrimary,
      secondary: LiniyaColors.success600,
      onSecondary: Colors.white,
      tertiary: LiniyaColors.accent500,
      onTertiary: LiniyaColors.accent700,
      surface: surface,
      onSurface: onSurface,
      error: LiniyaColors.red600,
      outlineVariant: hairline,
    ),
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(LiniyaRadii.field),
    borderSide: BorderSide(color: hairline),
  );

  final outlinedSide = WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.focused)) {
      return BorderSide(color: primary, width: 2);
    }
    if (states.contains(WidgetState.disabled)) {
      return BorderSide(color: primary.withValues(alpha: 0.45), width: 1.5);
    }
    return BorderSide(color: primary, width: 1.5);
  });

  // Мягкий отклик нажатия.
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
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: LiniyaPageTransitionsBuilder(),
        TargetPlatform.iOS: LiniyaPageTransitionsBuilder(),
        TargetPlatform.macOS: LiniyaPageTransitionsBuilder(),
        TargetPlatform.linux: LiniyaPageTransitionsBuilder(),
        TargetPlatform.windows: LiniyaPageTransitionsBuilder(),
        TargetPlatform.fuchsia: LiniyaPageTransitionsBuilder(),
      },
    ),
    dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
    // Воздушная шапка на цвете поверхности с тонкой нижней линией.
    appBarTheme: AppBarTheme(
      backgroundColor: header,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      toolbarHeight: 58,
      titleSpacing: 16,
      shape: Border(bottom: BorderSide(color: hairline)),
      iconTheme: IconThemeData(color: onSurface),
      actionsIconTheme: IconThemeData(color: onSurface),
      titleTextStyle: (tt.titleLarge ?? const TextStyle()).copyWith(
        color: onSurface,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    ),
    // Скруглённые белые карточки с тонкой границей поверх мятного холста.
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shadowColor: LiniyaColors.shadowSoft,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        side: BorderSide(color: hairline),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: subtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card - 4),
      ),
      titleTextStyle: (tt.titleMedium ?? const TextStyle()).copyWith(
          fontSize: 15, fontWeight: FontWeight.w600, color: onSurface),
      subtitleTextStyle: (tt.bodyMedium ?? const TextStyle())
          .copyWith(fontSize: 13, color: subtle),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.field),
        borderSide: const BorderSide(color: LiniyaColors.red600, width: 2),
      ),
    ),
    // Основная кнопка: сочный изумрудный акцент, радиус 14, уверенная высота 50.
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ).copyWith(overlayColor: pressedOverlay),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ).copyWith(overlayColor: pressedOverlay),
    ),
    // Вторичная кнопка: поверхность и рамка 1.5 px цвета бренда (как
    // `LiniyaButton.secondary`), чтобы не сливаться с мятными карточками.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        backgroundColor: surface,
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: _buttonShape,
        animationDuration: const Duration(milliseconds: 100),
        textStyle:
            labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
      ).copyWith(side: outlinedSide),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(48, 48),
        shape: _buttonShape,
        textStyle:
            labelLarge.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: onPrimary,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 3,
      highlightElevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LiniyaRadii.card + 2),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LiniyaRadii.chip)),
      side: BorderSide(color: border),
      backgroundColor: surface,
      selectedColor: dark ? LiniyaColors.darkInfoBg : LiniyaColors.brandSubtle,
      labelStyle: labelLarge.copyWith(
          fontSize: 13, fontWeight: FontWeight.w600, color: onSurface),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: surface,
        foregroundColor: onSurface,
        selectedBackgroundColor:
            dark ? LiniyaColors.darkInfoBg : LiniyaColors.brandSubtle,
        selectedForegroundColor: dark ? Colors.white : LiniyaColors.brandDark,
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle:
            labelLarge.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(LiniyaRadii.field))),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: hairline,
      linearMinHeight: 7,
      borderRadius: BorderRadius.circular(999),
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
        borderRadius: BorderRadius.circular(LiniyaRadii.sheet),
      ),
    ),
    // Нижнее меню: мягкая мятная капсула под активной вкладкой.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: tonalBg,
      indicatorShape: const StadiumBorder(),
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
      indicatorColor: tonalBg,
      indicatorShape: const StadiumBorder(),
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
