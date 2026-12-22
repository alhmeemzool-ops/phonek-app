import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phonek_app/widgets/auction_money_tear_effect.dart';

void main() {
  testWidgets('money tear effect paints and finishes exactly once', (tester) async {
    var finishedCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 640,
              child: AuctionMoneyTearEffect(
                onFinished: () => finishedCount++,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(AuctionMoneyTearEffect),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(finishedCount, 0);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 450));
    expect(finishedCount, 0);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 500));
    expect(finishedCount, 1);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(finishedCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('money tear effect does not block underlying controls', (tester) async {
    var taps = 0;
    var finishedCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: ElevatedButton(
                  onPressed: () => taps++,
                  child: const Text('Underlying action'),
                ),
              ),
              Positioned.fill(
                child: AuctionMoneyTearEffect(
                  onFinished: () => finishedCount++,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Underlying action'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
