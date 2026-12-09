import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:saeed_traders/app/app_destination.dart';
import 'package:saeed_traders/app/saeed_traders_app.dart';
import 'package:saeed_traders/core/localization/app_strings.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/core/database/database_providers.dart';
import 'package:saeed_traders/features/settings/business_profile_repository.dart';

final List<LocalDatabase> _widgetDatabases = [];
final List<ProviderContainer> _widgetContainers = [];

Future<void> pumpApp(WidgetTester tester, {bool withProfile = true}) async {
  final database = LocalDatabase(
    DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
  );
  if (withProfile) {
    await BusinessProfileRepository(database).save(
      const BusinessProfileDraft(
        name: 'Test Shop',
        ownerName: 'Test Owner',
        address: null,
        city: 'Karachi',
        phone: null,
        tagline: null,
        currencyCode: 'PKR',
        timezone: 'Asia/Karachi',
        language: 'en',
        preferencesJson: '{}',
        logoData: null,
        stampData: null,
        brandColorArgb: 0xff047857,
      ),
    );
  }
  final container = ProviderContainer(
    overrides: [
      localDatabaseProvider.overrideWithValue(database),
      profileRegistryDatabaseProvider.overrideWithValue(database),
    ],
  );
  _widgetDatabases.add(database);
  _widgetContainers.add(container);
  addTearDown(() async {
    _widgetContainers.remove(container);
    container.dispose();
    _widgetDatabases.remove(database);
    await database.close();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const SaeedTradersApp()),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  tearDownAll(() async {
    for (final container in _widgetContainers) {
      container.dispose();
    }
    for (final database in _widgetDatabases) {
      await database.close();
    }
  });

  testWidgets('first startup opens offline business onboarding', (tester) async {
    await pumpApp(tester, withProfile: false);
    await tester.pumpAndSettle();
    expect(find.text('Set up your business'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('business-name')), 'First Shop');
    await tester.enterText(find.byKey(const Key('business-owner')), 'First Owner');
    await tester.ensureVisible(find.byKey(const Key('business-onboarding-save')));
    await tester.tap(find.byKey(const Key('business-onboarding-save')));
    await tester.pumpAndSettle();

    expect(find.text('No business records yet'), findsOneWidget);
    expect(find.text('First Shop'), findsWidgets);
  });

  testWidgets('dashboard uses the active business identity', (tester) async {
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.text('Test Shop'), findsWidgets);
    expect(find.text('No business records yet'), findsOneWidget);
    expect(find.text('Rs. 0'), findsNothing);
  });

  testWidgets('language control switches the app to Urdu RTL', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();

    expect(find.text('ابھی کوئی کاروباری ریکارڈ موجود نہیں'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('ابھی کوئی کاروباری ریکارڈ موجود نہیں'))),
      TextDirection.rtl,
    );
  });

  testWidgets('mobile navigation opens the drawer and selects a module', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDrawer), findsOneWidget);

    await tester.tap(find.text('Customers').last);
    await tester.pumpAndSettle();
    expect(find.text('Shops / Customers'), findsOneWidget);
  });

  testWidgets('wide navigation uses a rail and selects a module', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('Customers'));
    await tester.pumpAndSettle();
    expect(find.text('Shops / Customers'), findsOneWidget);
  });

  testWidgets('products destination opens the product manager', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Products / Stock'));
    await tester.pumpAndSettle();
    expect(find.text('No products yet'), findsOneWidget);
    expect(find.text('Add product'), findsOneWidget);

    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('purchase destination exposes orders and local-only status', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Purchases'));
    await tester.pumpAndSettle();
    expect(find.text('New order'), findsOneWidget);
    expect(find.text('Record receipt'), findsOneWidget);
    expect(find.text('Purchases are saved on this device'), findsOneWidget);
  });

  testWidgets('payments navigation exposes khata cashbook and expenses tabs', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payments'));
    await tester.pumpAndSettle();
    expect(find.text('Receive from customer'), findsOneWidget);
    expect(find.text('Pay supplier'), findsOneWidget);

    await tester.tap(find.text('Khata').last);
    await tester.pumpAndSettle();
    expect(find.text('Choose a party to view its ledger'), findsOneWidget);

    await tester.tap(find.text('Cashbook'));
    await tester.pumpAndSettle();
    expect(find.text('Add account'), findsOneWidget);

    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Record expense'), findsOneWidget);
  });

  testWidgets('business settings edit and persist the offline workspace profile', (tester) async {
    tester.view.physicalSize = const Size(1280, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Set up your business'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('business-name')), 'Test Shop');
    await tester.ensureVisible(find.byKey(const Key('business-profile-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('business-profile-save')));
    await tester.pumpAndSettle();
    expect(find.text('Business profile saved on this device.'), findsOneWidget);
    expect(
      await _widgetDatabases.last
          .select(_widgetDatabases.last.localBusinessProfile)
          .getSingle()
          .then((profile) => profile.name),
      'Test Shop',
    );
  });

  testWidgets('sales destination exposes orders, delivery, and invoice history', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sales'));
    await tester.pumpAndSettle();
    expect(find.text('New order'), findsOneWidget);
    expect(find.text('No sales orders yet.'), findsOneWidget);
    await tester.tap(find.text('Invoices / Returns'));
    await tester.pumpAndSettle();
    expect(find.text('No invoices yet.'), findsOneWidget);
  });

  testWidgets('shop form saves a real profile with a credit limit', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add shop'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Naeem General Store');
    await tester.enterText(find.byType(TextFormField).at(1), 'Naeem');
    await tester.enterText(find.byType(TextFormField).at(2), '03001112222');
    await tester.enterText(find.byType(TextFormField).at(3), 'Market Road');
    await tester.enterText(find.byType(TextFormField).at(4), 'Akbari Mandi');
    await tester.enterText(find.byType(TextFormField).at(5), '25000.50');
    await tester.tap(find.text('Save shop'));
    await tester.pumpAndSettle();
    expect(find.text('Naeem General Store'), findsOneWidget);
    await tester.tap(find.text('Naeem General Store'));
    await tester.pumpAndSettle();
    expect(find.text('Naeem'), findsOneWidget);
    expect(find.text('Rs. 25000.5'), findsOneWidget);
    expect(find.text('Orders and invoices'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Naeem Grocery');
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.text('Save shop'));
    await tester.pumpAndSettle();
    expect(find.text('No shops found'), findsOneWidget);
    await tester.tap(find.text('Inactive'));
    await tester.pumpAndSettle();
    expect(find.text('Naeem Grocery'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Akbari Mandi');
    await tester.pumpAndSettle();
    expect(find.text('Naeem Grocery'), findsOneWidget);
  });

  testWidgets('supplier form saves and opens an individual profile', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suppliers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add supplier'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'City Wholesalers');
    await tester.enterText(find.byType(TextFormField).at(1), 'Hassan');
    await tester.enterText(find.byType(TextFormField).at(2), '03009998877');
    await tester.enterText(find.byType(TextFormField).at(3), 'Warehouse Road');
    await tester.enterText(find.byType(TextFormField).at(4), 'Akbari Mandi');
    await tester.tap(find.text('Save supplier'));
    await tester.pumpAndSettle();
    expect(find.text('City Wholesalers'), findsOneWidget);
    await tester.tap(find.text('City Wholesalers'));
    await tester.pumpAndSettle();
    expect(find.text('Supplier profile'), findsOneWidget);
    expect(find.text('Hassan'), findsOneWidget);
    expect(find.text('Supplier ledger'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'City Wholesale Ltd');
    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.text('Save supplier'));
    await tester.pumpAndSettle();
    expect(find.text('No suppliers found'), findsOneWidget);
    await tester.tap(find.text('Inactive'));
    await tester.pumpAndSettle();
    expect(find.text('City Wholesale Ltd'), findsOneWidget);
  });

  testWidgets('supplier and shop modules inherit Urdu RTL layout', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.local_shipping_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('\u{0627}\u{0631}\u{062f}\u{0648}'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    final supplierTitle = AppStrings(const Locale('ur')).destinationTitle(AppDestination.suppliers);
    expect(find.text(supplierTitle), findsWidgets);
    expect(Directionality.of(tester.element(find.text(supplierTitle).first)), TextDirection.rtl);
    await tester.tap(find.byIcon(Icons.people_outline));
    await tester.pumpAndSettle();
    final customerTitle = AppStrings(const Locale('ur')).destinationTitle(AppDestination.customers);
    expect(find.text(customerTitle), findsWidgets);
    expect(Directionality.of(tester.element(find.text(customerTitle).first)), TextDirection.rtl);
  });
}
