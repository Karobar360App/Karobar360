import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/app/saeed_traders_app.dart';

void main() {
  testWidgets('web app opens the Drift-backed product page', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SaeedTradersApp()));
    await tester.pumpAndSettle();

    expect(find.text('Saeed Traders'), findsOneWidget);
    await tester.tap(find.text('Products / Stock'));
    await tester.pumpAndSettle();
    expect(find.text('Add product'), findsOneWidget);
    expect(find.text('No products yet'), findsOneWidget);
  }, skip: !kIsWeb);
}
