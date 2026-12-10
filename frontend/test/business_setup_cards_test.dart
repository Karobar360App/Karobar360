import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/features/settings/business_onboarding_screen.dart';

void main() {
  testWidgets('business onboarding cards fit a narrow phone layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: BusinessOnboardingScreen(isUrdu: false, isInitial: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shop Identity'), findsOneWidget);
    expect(find.text('Live Logo, Official Stamp & Theme'), findsOneWidget);
    expect(find.text('Tailor to Your Business'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('business-name')),
      'Corner Shop',
    );
    await tester.pumpAndSettle();
    expect(find.text('Corner Shop'), findsWidgets);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
