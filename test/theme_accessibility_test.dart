import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonek_app/theme/app_theme.dart';
import 'package:phonek_app/theme/design_tokens.dart';

double _contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('PhoneK dark theme accessibility', () {
    test('uses stepped dark surfaces without pure black or white', () {
      final theme = AppTheme.dark;
      expect(PhoneKColors.darkBackground, isNot(const Color(0xFF000000)));
      expect(PhoneKColors.darkTextPrimary, isNot(const Color(0xFFFFFFFF)));
      expect(theme.scaffoldBackgroundColor, PhoneKColors.darkBackground);
      expect(theme.cardTheme.color, PhoneKColors.darkSurface);
      expect(theme.cardTheme.elevation, 0);
      expect(PhoneKColors.darkSurface.computeLuminance(),
          greaterThan(PhoneKColors.darkBackground.computeLuminance()));
      expect(PhoneKColors.darkSurfaceRaised.computeLuminance(),
          greaterThan(PhoneKColors.darkSurface.computeLuminance()));
    });

    test('all documented dark text and status pairs meet 4.5:1', () {
      const backgrounds = [
        PhoneKColors.darkBackground,
        PhoneKColors.darkSurface,
        PhoneKColors.darkSurfaceRaised,
      ];
      const textColors = [
        PhoneKColors.darkTextPrimary,
        PhoneKColors.darkTextSecondary,
        PhoneKColors.darkTextMuted,
      ];
      for (final foreground in textColors) {
        for (final background in backgrounds) {
          expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5));
        }
      }
      expect(_contrast(PhoneKColors.darkBackground, PhoneKColors.darkNavy),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(PhoneKColors.darkBackground, PhoneKColors.darkTrustBlue),
          greaterThanOrEqualTo(4.5));
      for (final foreground in [
        PhoneKColors.darkGold,
        PhoneKColors.darkSuccess,
        PhoneKColors.darkWarning,
        PhoneKColors.darkDanger,
        PhoneKColors.darkInfo,
      ]) {
        expect(_contrast(foreground, PhoneKColors.darkBackground),
            greaterThanOrEqualTo(4.5));
      }
    });
  });
}
