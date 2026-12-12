import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:saeed_traders/app/karobar360_app.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/core/database/database_providers.dart';
import 'package:saeed_traders/features/settings/business_profile_repository.dart';

final List<LocalDatabase> _widgetDatabases = [];
final List<ProviderContainer> _widgetContainers = [];

Future<void> pumpApp(WidgetTester tester, {bool withProfile = true}) async {
  final database = LocalDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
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
    UncontrolledProviderScope(
      container: container,
      child: const Karobar360App(),
    ),
  );
}

Future<void> _enableProMode(WidgetTester tester) async {
  final sw = find.byKey(const Key('shell-pro-tools'));
  if (sw.evaluate().isNotEmpty) {
    await tester.ensureVisible(sw);
    await tester.tap(sw);
    await tester.pumpAndSettle();
  }
}

void _useWideScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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

  testWidgets('first startup opens the welcome landing and registers a shop', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester, withProfile: false);
    await tester.pumpAndSettle();

    expect(find.text('Register Your Business'), findsOneWidget);
    expect(find.text('Karobar360'), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome-register-business')));
    await tester.pumpAndSettle();
    expect(find.text('Set up your shop'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('business-name')),
      'First Shop',
    );
    await tester.enterText(
      find.byKey(const Key('business-owner')),
      'First Owner',
    );
    await tester.ensureVisible(
      find.byKey(const Key('business-onboarding-save')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('business-onboarding-save')));
    await tester.pumpAndSettle();

    expect(find.text('First Shop'), findsWidgets);
    expect(find.text('POS Counter'), findsWidgets);
  });

  testWidgets('dashboard uses the active business identity', (tester) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.text('Test Shop'), findsWidgets);
    expect(find.text('POS Counter'), findsWidgets);
    expect(find.text('Credit Sale'), findsWidgets);
  });

  testWidgets('language control switches the app to Urdu RTL', (tester) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();

    final urduAction = find.text('بصری پی او ایس کاؤنٹر');
    expect(urduAction, findsWidgets);
    expect(
      Directionality.of(tester.element(urduAction.first)),
      TextDirection.rtl,
    );
  });

  testWidgets('phone layout opens the drawer and selects a module', (
    tester,
  ) async {
    _usePhoneScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);

    await tester.tap(find.text('Customers').last);
    await tester.pumpAndSettle();
    expect(find.text('Credit Ledger'), findsWidgets);
  });

  testWidgets('wide layout uses a rail with all ten destinations', (
    tester,
  ) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    for (final label in const [
      'Dashboard',
      'POS Counter',
      'Credit Ledger',
      'Payments In',
      'Stock & Items',
      'Reports & Settings',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Purchases'), findsNothing);
    expect(find.text('Suppliers'), findsNothing);

    await _enableProMode(tester);
    for (final label in const ['Purchases', 'Suppliers']) {
      expect(find.text(label), findsWidgets, reason: label);
    }

    await tester.tap(find.text('Credit Ledger').last);
    await tester.pumpAndSettle();
    expect(find.text('Credit Ledger'), findsWidgets);
  });

  testWidgets('stock destination opens the product manager', (tester) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stock & Items'));
    await tester.pumpAndSettle();

    expect(find.text('No products yet'), findsOneWidget);
    expect(find.text('+ Add Product'), findsOneWidget);
  });

  testWidgets('purchases destination shows open orders and receipts', (
    tester,
  ) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await _enableProMode(tester);
    await tester.tap(find.text('Purchases'));
    await tester.pumpAndSettle();

    expect(find.text('+ New Purchase'), findsOneWidget);
    expect(find.text('Open purchase orders'), findsOneWidget);
    expect(find.text('No open purchase orders'), findsOneWidget);
    expect(find.text('No purchases recorded yet'), findsOneWidget);
  });

  testWidgets('wasooli destination shows galla closing and shop expenses', (
    tester,
  ) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payments In').first);
    await tester.pumpAndSettle();

    expect(find.text('Payments In'), findsWidgets);
    expect(find.text('+ Record Payment'), findsOneWidget);
    expect(find.text('Expected Cash in Drawer'), findsOneWidget);
    expect(find.text('Shop Expenses (Rozana Kharcha)'), findsOneWidget);
    expect(find.text('Payment entries'), findsOneWidget);
  });

  testWidgets('visual POS counter shows the hold bill queue', (tester) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('POS Counter').first);
    await tester.pumpAndSettle();

    expect(find.text('Hold Bill'), findsOneWidget);
    expect(find.text('Live Cart & Receipt'), findsOneWidget);
    expect(find.text('Grand Total'), findsOneWidget);
  });

  testWidgets('udhaar destination shows orders and invoices sections', (
    tester,
  ) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit Ledger').first);
    await tester.pumpAndSettle();

    expect(find.text('+ New Credit Sale'), findsOneWidget);
    expect(find.text('Sales orders & deliveries'), findsOneWidget);
    expect(find.text('Invoices & returns'), findsOneWidget);
    expect(find.text('No invoices yet.'), findsOneWidget);
  });

  testWidgets('settings edits and persists the offline workspace profile', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reports & Settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('business-name')), findsOneWidget);
    expect(find.text('100-Year Vault Backup & Restore'), findsWidgets);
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

  testWidgets('customer form saves a shop with a credit limit', (tester) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await _enableProMode(tester);
    await tester.tap(find.text('Credit Ledger').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Customer'));
    await tester.pumpAndSettle();

    expect(find.text('Add shop'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Naeem General Store',
    );
    await tester.tap(find.text('More Details (Optional)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(1), 'Naeem');
    await tester.enterText(find.byType(TextFormField).at(2), '03001112222');
    await tester.enterText(find.byType(TextFormField).at(3), 'Market Road');
    await tester.enterText(find.byType(TextFormField).at(4), 'Akbari Mandi');
    await tester.enterText(find.byType(TextFormField).at(5), '25000.50');
    await tester.tap(find.text('Save shop'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Naeem General Store'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Naeem General');
    await tester.pumpAndSettle();
    expect(find.textContaining('Naeem General Store'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'zzz-no-match');
    await tester.pumpAndSettle();
    expect(find.text('No shops found'), findsOneWidget);
  });

  testWidgets('supplier form saves an individual supplier', (tester) async {
    _useWideScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await _enableProMode(tester);
    await tester.ensureVisible(find.text('Suppliers').last);
    await tester.tap(find.text('Suppliers').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Supplier'));
    await tester.pumpAndSettle();

    expect(find.text('Add supplier'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'City Wholesalers',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'Hassan');
    await tester.enterText(find.byType(TextFormField).at(2), '03009998877');
    await tester.enterText(find.byType(TextFormField).at(3), 'Warehouse Road');
    await tester.enterText(find.byType(TextFormField).at(4), 'Akbari Mandi');
    await tester.tap(find.text('Save supplier'));
    await tester.pumpAndSettle();

    expect(find.textContaining('City Wholesalers'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'City Whole');
    await tester.pumpAndSettle();
    expect(find.textContaining('City Wholesalers'), findsWidgets);
  });

  testWidgets('POS shows retail and wholesale switch with barcode scan', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('POS Counter').first);
    await tester.pumpAndSettle();

    expect(find.text('Retail'), findsOneWidget);
    expect(find.text('Wholesale'), findsOneWidget);
    await tester.tap(find.text('Wholesale'));
    await tester.pumpAndSettle();
    expect(find.text('Holsale rate'), findsOneWidget);
    expect(find.byTooltip('Scan Barcode'), findsOneWidget);
  });

  testWidgets('product form captures wholesale rate and pack size', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stock & Items'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Product'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More Options (Optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Wholesale Price (optional)'), findsOneWidget);
    expect(find.text('Full pack size (units per box)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Order Low Stock'), findsOneWidget);
  });

  testWidgets('settings saves a payment QR value for bills', (tester) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reports & Settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    final qrField = find.byKey(const Key('settings-payment-qr'));
    expect(qrField, findsOneWidget);
    await tester.enterText(qrField, 'raast@tests');
    await tester.pumpAndSettle();
    expect(
      find.text('This is the payment QR. Scan it to test.'),
      findsOneWidget,
    );
  });

  testWidgets('Urdu layout keeps module screens right to left', (tester) async {
    _usePhoneScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ادھار کھاتہ').last);
    await tester.pumpAndSettle();

    final title = find.text('ادھار اور کھاتہ');
    expect(title, findsWidgets);
    expect(Directionality.of(tester.element(title.first)), TextDirection.rtl);
  });
  testWidgets(
    'simple mode hides pro tools and quick start explains first steps',
    (tester) async {
      _useTallScreen(tester);
      await pumpApp(tester);
      await tester.pumpAndSettle();

      expect(find.text('Purchases'), findsNothing);
      expect(find.text('Suppliers'), findsNothing);
      expect(find.byKey(const Key('quick-start-card')), findsOneWidget);
      expect(find.text('1. Add your first item'), findsOneWidget);
      expect(find.text('2. Create your first bill'), findsOneWidget);
      expect(find.text('3. Record a credit/payment'), findsOneWidget);
      expect(find.text('Try Sample Store'), findsOneWidget);
    },
  );

  testWidgets('add customer form collapses optional fields by default', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await _enableProMode(tester);
    await tester.tap(find.text('Credit Ledger').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Customer'));
    await tester.pumpAndSettle();

    expect(find.text('Customer Name *'), findsOneWidget);
    expect(find.text('Phone Number'), findsOneWidget);
    expect(find.text('More Details (Optional)'), findsOneWidget);
    expect(find.text('Credit Limit (optional)'), findsNothing);
    await tester.tap(find.text('More Details (Optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Credit Limit (optional)'), findsOneWidget);
  });

  testWidgets('add item form collapses optional fields by default', (
    tester,
  ) async {
    _useTallScreen(tester);
    await pumpApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stock & Items').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add Product'));
    await tester.pumpAndSettle();

    expect(find.text('Item Name *'), findsOneWidget);
    expect(find.text('Sale Price (Rs) *'), findsOneWidget);
    expect(find.text('More Options (Optional)'), findsOneWidget);
    expect(find.text('Wholesale Price (optional)'), findsNothing);
    await tester.tap(find.text('More Options (Optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Wholesale Price (optional)'), findsOneWidget);
  });
}
