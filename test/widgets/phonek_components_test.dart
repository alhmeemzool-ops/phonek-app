import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonek_app/widgets/phonek_components.dart';
import 'package:phonek_app/theme/design_tokens.dart';
import 'package:phonek_app/theme/app_theme.dart';

void main() {
  test('light and dark themes preserve Trust First palette', () {
    expect(AppTheme.light.colorScheme.primary, PhoneKColors.navy);
    expect(AppTheme.dark.colorScheme.primary, PhoneKColors.darkNavy);
    expect(AppTheme.light.colorScheme.surface, PhoneKColors.surface);
    expect(AppTheme.dark.colorScheme.surface, PhoneKColors.darkSurface);
  });

  test('listing grid uses the shared mobile and tablet breakpoint', () {
    expect(PhoneKBreakpoints.listingColumns(390), 2);
    expect(PhoneKBreakpoints.listingColumns(768), 3);
    expect(PhoneKBreakpoints.listingColumns(600), 3);
  });

  testWidgets('primary button performs its action', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhoneKPrimaryButton(
            label: 'متابعة',
            onPressed: () => taps++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('متابعة'));
    expect(taps, 1);
  });

  testWidgets('primary button exposes a loading state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PhoneKPrimaryButton(
            label: 'جارٍ الحفظ',
            onPressed: null,
            loading: true,
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('empty state communicates the missing content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PhoneKEmptyState(
            icon: Icons.search_off,
            title: 'لا توجد نتائج',
            message: 'جرّب تغيير البحث.',
          ),
        ),
      ),
    );

    expect(find.text('لا توجد نتائج'), findsOneWidget);
    expect(find.text('جرّب تغيير البحث.'), findsOneWidget);
  });

  testWidgets('status chip renders its label', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PhoneKStatusChip(
            label: 'نشط',
            tone: PhoneKStatusTone.success,
          ),
        ),
      ),
    );

    expect(find.text('نشط'), findsOneWidget);
  });
}
