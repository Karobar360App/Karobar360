import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saeed_traders/core/database/local_database.dart';
import 'package:saeed_traders/features/suppliers/supplier_repository.dart';

void main() {
  late LocalDatabase database;
  late SupplierRepository repository;

  setUp(() {
    database = LocalDatabase(NativeDatabase.memory());
    repository = SupplierRepository(database);
  });
  tearDown(() async => database.close());

  SupplierDraft draft({
    String name = 'City Wholesalers',
    bool active = true,
    String phone = '03009876543',
  }) => SupplierDraft(
    name: name,
    contactName: 'Hassan',
    phone: phone,
    address: 'Warehouse Road',
    market: 'Akbari Mandi',
    notes: 'Morning delivery',
    isActive: active,
  );

  test('persists supplier profile fields and status', () async {
    await repository.save(draft());
    final supplier = (await repository.watchSuppliers().first).single;
    expect(supplier.name, 'City Wholesalers');
    expect(supplier.contactName, 'Hassan');
    expect(supplier.phone, '03009876543');
    expect(supplier.address, 'Warehouse Road');
    expect(supplier.market, 'Akbari Mandi');
    expect(supplier.notes, 'Morning delivery');
    expect(supplier.isActive, isTrue);
    await repository.save(
      draft(name: 'City Wholesale Updated', active: false),
      id: supplier.id,
    );
    final updated = (await repository.watchSuppliers().first).single;
    expect(updated.createdAt, supplier.createdAt);
    expect(updated.isActive, isFalse);
  });

  test('requires supplier name and enforces text limits', () async {
    await expectLater(
      repository.save(draft(name: ' ')),
      throwsA(isA<SupplierValidationException>()),
    );
    await expectLater(
      repository.save(draft(phone: List.filled(41, 'x').join())),
      throwsA(isA<SupplierValidationException>()),
    );
    expect(await repository.watchSuppliers().first, isEmpty);
  });
}
