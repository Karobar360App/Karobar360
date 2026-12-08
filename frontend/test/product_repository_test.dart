import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/products/product_repository.dart';

void main() {
  late LocalDatabase database;
  late ProductRepository repository;

  setUp(() {
    database = LocalDatabase(NativeDatabase.memory());
    repository = ProductRepository(database);
  });

  tearDown(() async => database.close());

  ProductDraft draft({
    String name = 'Tea',
    String sku = 'TEA-1',
    String? barcode,
    int openingStock = 12000000,
    List<ProductUnitValue> units = const [
      ProductUnitValue(name: 'Carton', baseUnitsMicros: 12000000),
    ],
  }) => ProductDraft(
    name: name,
    sku: sku,
    barcode: barcode,
    category: 'Grocery',
    brand: null,
    description: null,
    purchasePricePaisa: 25000,
    sellingPricePaisa: 30000,
    minimumSellingPricePaisa: 28000,
    baseUnit: 'Piece',
    openingStockMicros: openingStock,
    minimumStockMicros: 2000000,
    isActive: true,
    units: units,
  );

  test(
    'saves products, exact prices, opening stock and per-product units',
    () async {
      await repository.save(draft());
      final records = await repository.watchProducts().first;

      expect(records, hasLength(1));
      expect(records.single.product.purchasePricePaisa, 25000);
      expect(records.single.product.openingStockMicros, 12000000);
      expect(records.single.units.single.name, 'Carton');
      expect(records.single.units.single.baseUnitsMicros, 12000000);
    },
  );

  test('rejects duplicate SKU case-insensitively', () async {
    await repository.save(draft());
    await expectLater(
      repository.save(draft(name: 'Tea 2', sku: 'tea-1')),
      throwsA(isA<ProductValidationException>()),
    );
  });

  test('rejects duplicate barcode case-insensitively', () async {
    await repository.save(draft(barcode: '0123456789'));
    await expectLater(
      repository.save(
        draft(name: 'Tea 2', sku: 'TEA-2', barcode: '0123456789'.toUpperCase()),
      ),
      throwsA(isA<ProductValidationException>()),
    );
  });

  test('preserves product creation timestamp on edits', () async {
    await repository.save(draft());
    final before = (await repository.watchProducts().first).single.product;
    await repository.save(draft(name: 'Tea Updated'), id: before.id);
    final after = (await repository.watchProducts().first).single.product;

    expect(after.createdAt, before.createdAt);
    expect(after.name, 'Tea Updated');
  });

  test('rejects changing opening stock during product edits', () async {
    await repository.save(draft());
    final record = (await repository.watchProducts().first).single;

    await expectLater(
      repository.save(draft(openingStock: 13000000), id: record.product.id),
      throwsA(isA<ProductValidationException>()),
    );
    expect(
      (await repository.watchProducts().first)
          .single
          .product
          .openingStockMicros,
      12000000,
    );
  });

  test('unit names are unique and conversions must be positive', () async {
    await expectLater(
      repository.save(
        draft(
          units: const [
            ProductUnitValue(name: 'Piece', baseUnitsMicros: 1000000),
          ],
        ),
      ),
      throwsA(isA<ProductValidationException>()),
    );
    await expectLater(
      repository.save(
        draft(
          units: const [ProductUnitValue(name: 'Carton', baseUnitsMicros: 0)],
        ),
      ),
      throwsA(isA<ProductValidationException>()),
    );
  });

  test(
    'scaled decimal parser rejects excess precision and malformed input',
    () {
      expect(parseScaled('125.50', scaleDigits: 2), 12550);
      expect(parseScaled('0.000001', scaleDigits: 6), 1);
      expect(parseScaled('1.001', scaleDigits: 2), isNull);
      expect(parseScaled('-1', scaleDigits: 2), isNull);
    },
  );
}
