import 'package:flutter/material.dart';
import 'design_tokens.dart';

/// Backwards-compatible semantic aliases used by existing PhoneK widgets.
/// New UI should prefer PhoneKColors and the shared design tokens directly.
class AppColors {
  static const gold = PhoneKColors.gold;
  static const goldDark = PhoneKColors.navy;
  static const background = PhoneKColors.darkBackground;
  static const surface = PhoneKColors.darkSurface;
  static const surfaceLight = PhoneKColors.darkSurfaceMuted;
  static const danger = PhoneKColors.darkDanger;
  static const warning = PhoneKColors.darkWarning;
  static const success = PhoneKColors.darkSuccess;
  static const textPrimary = PhoneKColors.darkTextPrimary;
  static const textSecondary = PhoneKColors.darkTextSecondary;
}

class AppTheme {
  static ThemeData get light => _buildLightTheme();
  static ThemeData get dark => _buildDarkTheme();

  static ThemeData _buildLightTheme() {
    const scheme = ColorScheme.light(
      primary: PhoneKColors.navy,
      onPrimary: Colors.white,
      secondary: PhoneKColors.trustBlue,
      onSecondary: Colors.white,
      tertiary: PhoneKColors.gold,
      surface: PhoneKColors.surface,
      onSurface: PhoneKColors.textPrimary,
      error: PhoneKColors.danger,
      onError: Colors.white,
    );

    return _baseTheme(
      scheme: scheme,
      scaffoldBackground: PhoneKColors.background,
      cardColor: PhoneKColors.surface,
      inputFill: PhoneKColors.surfaceMuted,
      primaryText: PhoneKColors.textPrimary,
      secondaryText: PhoneKColors.textSecondary,
      borderColor: PhoneKColors.border,
      selectedNavigation: PhoneKColors.navy,
      unselectedNavigation: PhoneKColors.textMuted,
      buttonForeground: Colors.white,
    );
  }

  static ThemeData _buildDarkTheme() {
    const scheme = ColorScheme.dark(
      primary: PhoneKColors.darkNavy,
      onPrimary: PhoneKColors.darkBackground,
      secondary: PhoneKColors.darkTrustBlue,
      onSecondary: PhoneKColors.darkBackground,
      tertiary: PhoneKColors.darkGold,
      surface: PhoneKColors.darkSurface,
      onSurface: PhoneKColors.darkTextPrimary,
      surfaceContainerLowest: PhoneKColors.darkBackground,
      surfaceContainerLow: PhoneKColors.darkSurface,
      surfaceContainer: PhoneKColors.darkSurfaceMuted,
      surfaceContainerHigh: PhoneKColors.darkSurfaceRaised,
      surfaceContainerHighest: PhoneKColors.darkSurfaceRaised,
      onSurfaceVariant: PhoneKColors.darkTextSecondary,
      outline: PhoneKColors.darkBorder,
      outlineVariant: PhoneKColors.darkBorder,
      error: PhoneKColors.darkDanger,
      onError: PhoneKColors.darkBackground,
    );

    return _baseTheme(
      scheme: scheme,
      scaffoldBackground: PhoneKColors.darkBackground,
      cardColor: PhoneKColors.darkSurface,
      inputFill: PhoneKColors.darkSurfaceMuted,
      primaryText: PhoneKColors.darkTextPrimary,
      secondaryText: PhoneKColors.darkTextSecondary,
      borderColor: PhoneKColors.darkBorder,
      selectedNavigation: PhoneKColors.darkNavy,
      unselectedNavigation: PhoneKColors.darkTextMuted,
      buttonForeground: PhoneKColors.darkBackground,
      brightness: Brightness.dark,
    );
  }

  static ThemeData _baseTheme({
    required ColorScheme scheme,
    required Color scaffoldBackground,
    required Color cardColor,
    required Color inputFill,
    required Color primaryText,
    required Color secondaryText,
    required Color borderColor,
    required Color selectedNavigation,
    required Color unselectedNavigation,
    required Color buttonForeground,
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(PhoneKRadius.md),
      borderSide: BorderSide(color: borderColor),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBackground,
      primaryColor: scheme.primary,
      fontFamily: PhoneKTypography.fontFamily,
      fontFamilyFallback: PhoneKTypography.fontFamilyFallback,
      textTheme: (isDark ? ThemeData.dark() : ThemeData.light()).textTheme.apply(
        bodyColor: primaryText,
        displayColor: primaryText,
        fontFamily: PhoneKTypography.fontFamily,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: cardColor,
        foregroundColor: primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: PhoneKTypography.sectionTitle.copyWith(color: primaryText),
        iconTheme: IconThemeData(color: selectedNavigation),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PhoneKRadius.lg),
          side: BorderSide(color: borderColor, width: isDark ? 0.6 : 0.8),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: cardColor,
        selectedItemColor: selectedNavigation,
        unselectedItemColor: unselectedNavigation,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
        elevation: isDark ? 0 : 8,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        indicatorColor: isDark
            ? PhoneKColors.darkSurfaceMuted
            : PhoneKColors.surfaceMuted,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? selectedNavigation
                : unselectedNavigation,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        constraints: const BoxConstraints(minHeight: PhoneKControlSize.inputHeight),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: PhoneKSpacing.lg,
          vertical: PhoneKSpacing.md,
        ),
        hintStyle: TextStyle(color: secondaryText, fontSize: 14),
        labelStyle: TextStyle(color: secondaryText, fontSize: 14),
        border: outline,
        enabledBorder: outline.copyWith(
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: outline.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: outline.copyWith(
          borderSide: BorderSide(color: isDark ? PhoneKColors.darkDanger : PhoneKColors.danger),
        ),
        focusedErrorBorder: outline.copyWith(
          borderSide: BorderSide(color: isDark ? PhoneKColors.darkDanger : PhoneKColors.danger, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, PhoneKControlSize.buttonHeight),
          backgroundColor: scheme.primary,
          foregroundColor: buttonForeground,
          disabledBackgroundColor: isDark
              ? PhoneKColors.darkSurfaceMuted
              : PhoneKColors.border,
          disabledForegroundColor: secondaryText,
          padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.lg),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PhoneKRadius.md),
          ),
          textStyle: PhoneKTypography.button,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, PhoneKControlSize.buttonHeight),
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.primary),
          padding: const EdgeInsets.symmetric(horizontal: PhoneKSpacing.lg),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PhoneKRadius.md),
          ),
          textStyle: PhoneKTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(PhoneKControlSize.minimumTapTarget,
              PhoneKControlSize.minimumTapTarget),
          foregroundColor: scheme.secondary,
          textStyle: PhoneKTypography.button,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(PhoneKControlSize.minimumTapTarget,
              PhoneKControlSize.minimumTapTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: inputFill,
        selectedColor: isDark
            ? PhoneKColors.darkSurfaceMuted
            : PhoneKColors.surfaceMuted,
        labelStyle: TextStyle(color: primaryText, fontSize: 12),
        secondaryLabelStyle: TextStyle(color: primaryText, fontSize: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PhoneKRadius.pill),
          side: BorderSide(color: borderColor),
        ),
        side: BorderSide(color: borderColor),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 0.8,
        space: PhoneKSpacing.lg,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? PhoneKColors.darkSurfaceRaised : PhoneKColors.navy,
        contentTextStyle: TextStyle(color: isDark ? PhoneKColors.darkTextPrimary : Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PhoneKRadius.md),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: inputFill,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.primary : secondaryText),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? scheme.primary.withValues(alpha: 0.25)
                : inputFill),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.secondary,
        textColor: primaryText,
        minLeadingWidth: PhoneKSpacing.xl,
      ),
      dividerColor: borderColor,
    );
  }
}
