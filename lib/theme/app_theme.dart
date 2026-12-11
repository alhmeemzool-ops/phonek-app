import 'package:flutter/material.dart';

/// الهوية البصرية الجديدة لتطبيق PhoneK:
/// أسود للخلفية، زمردي للمساحات الرئيسية، كريمي للمحتوى، وأصفر كناري للفت الانتباه.
class AppColors {
  // Brand palette
  static const emerald = Color(0xFF075B49);
  static const emeraldDark = Color(0xFF043D32);
  static const emeraldDeep = Color(0xFF062820);
  static const emeraldLight = Color(0xFF0B7058);

  static const cream = Color(0xFFF4EEDF);
  static const creamMuted = Color(0xFFD9D0BC);
  static const creamDark = Color(0xFFBDB39E);

  static const yellow = Color(0xFFFFD60A);
  static const yellowSoft = Color(0xFFEBCB36);
  static const yellowDark = Color(0xFFC5A500);

  // Backward-compatible names used throughout existing screens.
  static const gold = yellow;
  static const goldDark = yellowDark;
  static const background = Color(0xFF000000);
  static const surface = emeraldDark;
  static const surfaceLight = emeraldDeep;
  static const danger = Color(0xFFE35D5B);
  static const warning = yellowSoft;
  static const success = emeraldLight;
  static const textPrimary = cream;
  static const textSecondary = creamMuted;
}

class AppTheme {
  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: AppColors.emerald,
      onPrimary: AppColors.cream,
      secondary: AppColors.yellow,
      onSecondary: Color(0xFF171300),
      surface: AppColors.surface,
      onSurface: AppColors.cream,
      error: AppColors.danger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      primaryColor: AppColors.emerald,
      fontFamily: 'Arial',
      fontFamilyFallback: const ['Noto Sans Arabic', 'Tahoma', 'sans-serif'],
      colorScheme: scheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.cream,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: AppColors.cream,
          fontWeight: FontWeight.bold,
          fontSize: 18,
        ),
        iconTheme: IconThemeData(color: AppColors.cream),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.yellow,
        unselectedItemColor: AppColors.textSecondary,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceLight,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        hintStyle: const TextStyle(color: AppColors.textSecondary),
        labelStyle: const TextStyle(color: AppColors.creamMuted),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.yellow,
          foregroundColor: const Color(0xFF171300),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.cream,
          side: const BorderSide(color: AppColors.emeraldLight),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.emeraldDeep,
        selectedColor: AppColors.yellow,
        labelStyle: const TextStyle(color: AppColors.cream, fontSize: 13),
        secondaryLabelStyle: const TextStyle(color: Color(0xFF171300), fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.emeraldDark,
        contentTextStyle: const TextStyle(color: AppColors.cream),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerColor: AppColors.cream.withValues(alpha: 0.12),
    );
  }
}
