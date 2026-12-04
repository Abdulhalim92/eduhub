import 'package:flutter/material.dart';

/// Дизайн-токены «Линии» (синхронизированы с frontend/src/styles/theme.css и docs/design/ui-principles.md).
class LiniyaColors {
  LiniyaColors._();

  static const Color canvas = Color(0xFFE1EAF3);
  static const Color surface = Colors.white;
  static const Color slate50 = Color(0xFFF3F6FA);
  static const Color slate100 = Color(0xFFE6EDF3);
  static const Color slate200 = Color(0xFFD3DEE7);
  static const Color slate300 = Color(0xFFB5C3D0);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate700 = Color(0xFF334155);

  static const Color heading = Color(0xFF0F1B2D);
  static const Color sidebar = Color(0xFF2D384A);

  static const Color brand = Color(0xFF3C5C73);
  static const Color brandDark = Color(0xFF2D4559);
  static const Color brandLight = Color(0xFFDCE8EF);
  static const Color brandSubtle = Color(0xFFE8F0F5);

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

  // Тёмная тема
  static const Color darkCanvas = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkBorder = Color(0xFF334155);
  static const Color darkText = Color(0xFFF1F5F9);
  static const Color darkSubtext = Color(0xFF94A3B8);
}

ThemeData buildLiniyaTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: LiniyaColors.brand,
      primary: LiniyaColors.brand,
      onPrimary: Colors.white,
      secondary: LiniyaColors.emerald600,
      onSecondary: Colors.white,
      surface: LiniyaColors.surface,
      onSurface: LiniyaColors.heading,
      error: LiniyaColors.red600,
    ),
  );

  return base.copyWith(
    scaffoldBackgroundColor: LiniyaColors.canvas,
    appBarTheme: const AppBarTheme(
      backgroundColor: LiniyaColors.sidebar,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: LiniyaColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: LiniyaColors.slate200),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.slate200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.slate200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.brand, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.red600),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: LiniyaColors.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: LiniyaColors.brandDark,
        side: const BorderSide(color: LiniyaColors.slate200),
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: LiniyaColors.brandLight,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? LiniyaColors.brandDark : LiniyaColors.slate500,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? LiniyaColors.brandDark : LiniyaColors.slate500,
        );
      }),
    ),
  );
}

ThemeData buildLiniyaDarkTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      brightness: Brightness.dark,
      seedColor: LiniyaColors.emerald600,
      primary: const Color(0xFF6BA4C8),
      onPrimary: const Color(0xFF0F172A),
      secondary: LiniyaColors.emerald600,
      onSecondary: Colors.white,
      surface: LiniyaColors.darkSurface,
      onSurface: LiniyaColors.darkText,
      error: LiniyaColors.red600,
    ),
  );

  return base.copyWith(
    scaffoldBackgroundColor: LiniyaColors.darkCanvas,
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF162033),
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: LiniyaColors.darkSurface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: LiniyaColors.darkBorder),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LiniyaColors.darkCanvas,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.darkBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: LiniyaColors.darkBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF6BA4C8), width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: LiniyaColors.emerald600,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: LiniyaColors.darkText,
        side: const BorderSide(color: LiniyaColors.darkBorder),
        backgroundColor: LiniyaColors.darkSurface,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF162033),
      indicatorColor: LiniyaColors.emerald800,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? Colors.white : LiniyaColors.darkSubtext,
        );
      }),
    ),
  );
}
