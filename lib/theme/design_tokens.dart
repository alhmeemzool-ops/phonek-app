import 'package:flutter/material.dart';

/// PhoneK Trust First design tokens.
///
/// Keep visual values centralized here. Feature widgets should consume these
/// tokens instead of introducing one-off colors, spacing, or radii.
abstract final class PhoneKColors {
  static const navy = Color(0xFF142B3A);
  static const trustBlue = Color(0xFF23617A);
  static const gold = Color(0xFFD5A928);

  static const background = Color(0xFFF6F7F8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFEEF1F3);
  static const border = Color(0xFFDCE2E6);

  static const textPrimary = Color(0xFF17232D);
  static const textSecondary = Color(0xFF52616B);
  static const textMuted = Color(0xFF65737D);

  static const success = Color(0xFF21845A);
  static const warning = Color(0xFFB7791F);
  static const danger = Color(0xFFC43D3D);
  static const info = Color(0xFF236A9A);

  static const darkBackground = Color(0xFF101820);
  static const darkSurface = Color(0xFF1B2933);
  static const darkSurfaceMuted = Color(0xFF263641);
  static const darkBorder = Color(0xFF354651);
  static const darkTextPrimary = Color(0xFFF3F5F6);
  static const darkTextSecondary = Color(0xFFB6C1C8);
}

abstract final class PhoneKSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
}

abstract final class PhoneKRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

abstract final class PhoneKControlSize {
  static const double buttonHeight = 48;
  static const double inputHeight = 52;
  static const double minimumTapTarget = 48;
}

abstract final class PhoneKTypography {
  static const String fontFamily = 'Arial';
  static const List<String> fontFamilyFallback = [
    'Noto Sans Arabic',
    'Tahoma',
    'sans-serif',
  ];

  static const TextStyle pageTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );
  static const TextStyle sectionTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );
  static const TextStyle cardTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const TextStyle helper = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
  static const TextStyle price = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );
  static const TextStyle button = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
}

abstract final class PhoneKBreakpoints {
  static const double tablet = 600;
  static const double desktop = 1024;

  static int listingColumns(double width) => width >= tablet ? 3 : 2;
}

abstract final class PhoneKGridMetrics {
  static const double homeMobileAspectRatio = 0.62;
  static const double homeWideAspectRatio = 0.78;
  static const double myListingsMobileAspectRatio = 0.62;
  static const double myListingsWideAspectRatio = 0.72;
}
