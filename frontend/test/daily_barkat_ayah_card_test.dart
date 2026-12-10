import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/shared/widgets/daily_barkat_ayah_card.dart';

void main() {
  testWidgets('hidden Islamic content leaves only the Gregorian date strip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DailyBarkatAyahCard(
            isUrdu: false,
            showIslamicContent: false,
            onHide: _noop,
          ),
        ),
      ),
    );

    expect(find.byType(Card), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off), findsNothing);
    expect(find.textContaining('AH'), findsNothing);
    expect(find.textContaining('Daily Barkat'), findsNothing);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('visible Islamic content has a working hide button', (
    tester,
  ) async {
    var hidePressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyBarkatAyahCard(
            isUrdu: false,
            showIslamicContent: true,
            onHide: () => hidePressed = true,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_off));
    expect(hidePressed, isTrue);
  });
}

void _noop() {}
