import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/customers/customer_repository.dart';

void main() {
  late LocalDatabase database;
  late CustomerRepository repository;

  setUp(() {
    database = LocalDatabase(NativeDatabase.memory());
    repository = CustomerRepository(database);
  });
  tearDown(() async => database.close());

  Future<String> addProduct() async {
    final now = DateTime.now().toUtc();
    const productId = 'product-tea';
    await database
        .into(database.products)
        .insert(
          ProductsCompanion.insert(
            id: productId,
            name: 'Tea',
            sku: 'TEA',
            category: const Value('Grocery'),
            purchasePricePaisa: 10000,
            sellingPricePaisa: 20000,
            minimumSellingPricePaisa: const Value(19000),
            baseUnit: 'Piece',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await database
        .into(database.productUnits)
        .insert(
          ProductUnitsCompanion.insert(
            id: 'tea-carton',
            productId: productId,
            name: 'Carton',
            baseUnitsMicros: 12000000,
          ),
        );
    return productId;
  }

  CustomerDraft draft({
    String name = 'Al-Rehman Store',
    int? credit = 2500000,
    bool active = true,
  }) => CustomerDraft(
    shopName: name,
    contactName: 'Ali',
    phone: '03001234567',
    address: 'Main Road',
    market: 'Lahore Market',
    creditLimitPaisa: credit,
    notes: 'Call after noon',
    isActive: active,
  );

  test('persists customer profile fields, credit limit and status', () async {
    await repository.save(draft());
    final customer = (await repository.watchCustomers().first).single;
    expect(customer.shopName, 'Al-Rehman Store');
    expect(customer.contactName, 'Ali');
    expect(customer.phone, '03001234567');
    expect(customer.address, 'Main Road');
    expect(customer.market, 'Lahore Market');
    expect(customer.creditLimitPaisa, 2500000);
    expect(customer.notes, 'Call after noon');
    expect(customer.isActive, isTrue);

    await repository.save(
      draft(name: 'Al-Rehman Store', credit: null, active: false),
      id: customer.id,
    );
    final updated = (await repository.watchCustomers().first).single;
    expect(updated.createdAt, customer.createdAt);
    expect(updated.creditLimitPaisa, isNull);
    expect(updated.isActive, isFalse);
  });

  test('validates required shop name and nonnegative credit limit', () async {
    await expectLater(
      repository.save(draft(name: '  ')),
      throwsA(isA<CustomerValidationException>()),
    );
    await expectLater(
      repository.save(draft(credit: -1)),
      throwsA(isA<CustomerValidationException>()),
    );
    expect(await repository.watchCustomers().first, isEmpty);
  });

  test(
    'resolves default, category, product and unit price precedence',
    () async {
      final productId = await addProduct();
      await repository.save(draft());
      final customer = (await repository.watchCustomers().first).single;

      final defaultBase = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );
      expect(defaultBase.pricePaisa, 20000);
      expect(defaultBase.source, PriceSource.productDefault);
      expect(defaultBase.isBelowMinimum, isFalse);
      final defaultCarton = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Carton',
      );
      expect(defaultCarton.pricePaisa, 240000);

      await repository.setCategoryRate(
        customerId: customer.id,
        category: 'Grocery',
        pricePaisa: 18000,
      );
      final categoryQuote = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );
      expect(categoryQuote.pricePaisa, 18000);
      expect(categoryQuote.source, PriceSource.customerCategory);
      expect(categoryQuote.isBelowMinimum, isTrue);

      await repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
        pricePaisa: 21000,
      );
      final productQuote = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );
      expect(productQuote.pricePaisa, 21000);
      expect(productQuote.source, PriceSource.customerUnit);
      final baseRateCarton = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Carton',
      );
      expect(baseRateCarton.pricePaisa, 252000);
      expect(baseRateCarton.source, PriceSource.customerProduct);

      await repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
        pricePaisa: null,
      );
      final fallback = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );
      expect(fallback.pricePaisa, 18000);
      expect(fallback.source, PriceSource.customerCategory);

      await repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Carton',
        pricePaisa: 255500,
      );
      final exactUnit = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Carton',
      );
      expect(exactUnit.pricePaisa, 255500);
      expect(exactUnit.minimumPricePaisa, 228000);
      expect(exactUnit.isBelowMinimum, isFalse);
      expect(exactUnit.source, PriceSource.customerUnit);

      final versions = await repository
          .watchProductPriceVersions(customer.id)
          .first;
      expect(versions, hasLength(3));
    },
  );

  test(
    'keeps price quote snapshots and prevents deleting referenced customer/product',
    () async {
      final productId = await addProduct();
      await repository.save(draft());
      final customer = (await repository.watchCustomers().first).single;
      await repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
        pricePaisa: 20500,
      );
      final oldQuote = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );
      await repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
        pricePaisa: 21500,
      );
      final newQuote = await repository.resolvePrice(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
      );

      expect(oldQuote.pricePaisa, 20500);
      expect(newQuote.pricePaisa, 21500);
      expect(
        await repository.watchProductPriceVersions(customer.id).first,
        hasLength(2),
      );
      await expectLater(
        (database.delete(
          database.customers,
        )..where((row) => row.id.equals(customer.id))).go(),
        throwsA(anything),
      );
      await (database.delete(
        database.productUnits,
      )..where((row) => row.productId.equals(productId))).go();
      await expectLater(
        (database.delete(
          database.products,
        )..where((row) => row.id.equals(productId))).go(),
        throwsA(anything),
      );
    },
  );

  test('rejects rates for unknown product units and negative prices', () async {
    final productId = await addProduct();
    await repository.save(draft());
    final customer = (await repository.watchCustomers().first).single;
    await expectLater(
      repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Bag',
        pricePaisa: 10,
      ),
      throwsA(isA<CustomerValidationException>()),
    );
    await expectLater(
      repository.setProductRate(
        customerId: customer.id,
        productId: productId,
        unitName: 'Piece',
        pricePaisa: -1,
      ),
      throwsA(isA<CustomerValidationException>()),
    );
  });
}
