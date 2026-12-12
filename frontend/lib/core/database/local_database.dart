import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'local_database.g.dart';

const quantityScale = 1000000;
const paisaPerRupee = 100;

/// Local device signing secret used to compute SHA-256 tamper seals on every
/// saved financial record. The secret is generated once per workspace and
/// persisted in the business profile preferences; any edit recomputes the
/// seal silently while external raw-SQLite tampering breaks it.
final _tamperSealRegex = RegExp(r'^[a-f0-9]{64}$');

/// Canonical, key-ordered JSON fingerprint of a record's sealed fields plus
/// the workspace device signing secret.
String computeTamperSeal({
  required String deviceSigningSecret,
  required Map<String, dynamic> fields,
}) {
  final cleaned = <String, dynamic>{};
  for (final key in fields.keys.toList()..sort()) {
    final value = fields[key];
    if (value == null) continue;
    cleaned[key] = value;
  }
  final canonical = jsonEncode(cleaned);
  final bytes = utf8.encode('$deviceSigningSecret|$canonical');
  return sha256.convert(bytes).toString();
}

bool isValidTamperSeal(String? seal) =>
    seal != null && _tamperSealRegex.hasMatch(seal);

/// Single local workspace profile. Hosted accounts and memberships live in
/// PostgreSQL; this row holds the offline workspace's editable branding.
class LocalBusinessProfile extends Table {
  TextColumn get id => text()();
  TextColumn get businessId => text().unique()();
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get address => text().nullable()();
  BlobColumn get logoData => blob().nullable()();
  BlobColumn get stampData => blob().nullable()();
  IntColumn get brandColorArgb => integer().nullable()();
  TextColumn get currencyCode => text().withDefault(const Constant('PKR'))();
  TextColumn get timezone =>
      text().withDefault(const Constant('Asia/Karachi'))();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get preferencesJson => text().withDefault(const Constant('{}'))();
  BoolColumn get onboardingComplete =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_products_name', columns: {#name})
@TableIndex(name: 'idx_products_sku', columns: {#sku})
@TableIndex(name: 'idx_products_category', columns: {#category})
@TableIndex(name: 'idx_products_brand', columns: {#brand})
@TableIndex(name: 'idx_products_minimum_stock', columns: {#minimumStockMicros})
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  TextColumn get sku => text().withLength(min: 1, max: 64).unique()();
  TextColumn get barcode => text().nullable().unique()();
  TextColumn get category => text().nullable()();
  TextColumn get brand => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get iconName => text().nullable()();
  BoolColumn get isService => boolean().withDefault(const Constant(false))();
  TextColumn get customTag => text().nullable()();
  TextColumn get customFieldsJson => text().withDefault(const Constant('{}'))();
  IntColumn get purchasePricePaisa => integer()();
  IntColumn get sellingPricePaisa => integer()();
  /// Optional wholesale rate per base unit for Holsale / carton buyers.
  IntColumn get wholesalePricePaisa => integer().nullable()();
  /// Base units inside one full pack or carton. 0 disables pack selling.
  IntColumn get packSizeMicros => integer().withDefault(const Constant(0))();
  IntColumn get minimumSellingPricePaisa => integer().nullable()();
  TextColumn get baseUnit => text().withLength(min: 1, max: 40)();
  IntColumn get openingStockMicros =>
      integer().withDefault(const Constant(0))();
  IntColumn get minimumStockMicros =>
      integer().withDefault(const Constant(0))();
  /// Optional shelf life for Kiryana, pharmacy and electronics batches.
  DateTimeColumn get expiryDate => dateTime().nullable()();
  /// Optional serial number / IMEI for serial-tracked items.
  TextColumn get serialOrImei => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ProductUnits extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get baseUnitsMicros => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Suppliers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  TextColumn get contactName =>
      text().nullable().withLength(min: 1, max: 160)();
  TextColumn get phone => text().nullable().withLength(min: 1, max: 40)();
  TextColumn get address => text().nullable()();
  TextColumn get market => text().nullable().withLength(min: 1, max: 120)();
  TextColumn get notes => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Customers extends Table {
  TextColumn get id => text()();
  TextColumn get shopName => text().withLength(min: 1, max: 160)();
  TextColumn get contactName =>
      text().nullable().withLength(min: 1, max: 160)();
  TextColumn get phone => text().nullable().withLength(min: 1, max: 40)();
  TextColumn get address => text().nullable()();
  TextColumn get market => text().nullable().withLength(min: 1, max: 120)();
  TextColumn get notes => text().nullable()();
  IntColumn get creditLimitPaisa => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Immutable customer price versions. `unitKey` is normalized lowercase and
/// uses the product base-unit name or an additional unit's name.
class CustomerProductPrices extends Table {
  TextColumn get id => text()();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitKey => text().withLength(min: 1, max: 40)();
  IntColumn get pricePaisa => integer().nullable()();
  DateTimeColumn get recordedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Immutable category-level customer rates, used after product/unit overrides.
class CustomerCategoryPrices extends Table {
  TextColumn get id => text()();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get categoryKey => text().withLength(min: 1, max: 120)();
  IntColumn get pricePaisa => integer().nullable()();
  DateTimeColumn get recordedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Append-only inventory events. Quantities use the product base unit at 1e-6.
@TableIndex(name: 'idx_stock_movements_product', columns: {#productId})
@TableIndex(
  name: 'idx_stock_movements_product_occurred',
  columns: {#productId, #occurredAt},
)
class StockMovements extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get sourceType => text()();
  TextColumn get sourceId => text()();
  TextColumn get sourceLineId => text().withDefault(const Constant(''))();
  IntColumn get quantityDeltaMicros => integer()();
  IntColumn get valueDeltaPaisa => integer()();
  IntColumn get averageCostPaisaPerUnitMicros => integer()();
  TextColumn get reason => text().nullable()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get occurredAt => dateTime()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {sourceType, sourceId, sourceLineId},
  ];
}

class JournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get sourceType => text()();
  TextColumn get sourceId => text()();
  TextColumn get reversalOfId => text().nullable().references(
    JournalEntries,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get reason => text().nullable()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get occurredAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {sourceType, sourceId},
  ];
}

class JournalLines extends Table {
  TextColumn get id => text()();
  TextColumn get journalId =>
      text().references(JournalEntries, #id, onDelete: KeyAction.restrict)();
  TextColumn get accountCode => text()();
  IntColumn get debitPaisa => integer().withDefault(const Constant(0))();
  IntColumn get creditPaisa => integer().withDefault(const Constant(0))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class AuditEvents extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get action => text()();
  TextColumn get reason => text().nullable()();
  TextColumn get snapshotJson => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
}

class IdempotencyRecords extends Table {
  TextColumn get key => text()();
  TextColumn get operation => text()();
  TextColumn get fingerprint => text()();
  TextColumn get resultId => text()();
  DateTimeColumn get occurredAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {key};
}

class PurchaseOrders extends Table {
  TextColumn get id => text()();
  TextColumn get number => text().unique()();
  TextColumn get supplierId =>
      text().references(Suppliers, #id, onDelete: KeyAction.restrict)();
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get orderedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PurchaseOrderItems extends Table {
  TextColumn get id => text()();
  TextColumn get orderId =>
      text().references(PurchaseOrders, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitName => text()();
  IntColumn get unitFactorMicros => integer()();
  IntColumn get quantityMicros => integer()();
  IntColumn get ratePaisa => integer()();
  IntColumn get receivedQuantityMicros =>
      integer().withDefault(const Constant(0))();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PurchaseReceipts extends Table {
  TextColumn get id => text()();
  TextColumn get supplierId =>
      text().references(Suppliers, #id, onDelete: KeyAction.restrict)();
  TextColumn get orderId => text().nullable().references(
    PurchaseOrders,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get invoiceNumber => text()();
  IntColumn get totalPaisa => integer()();
  IntColumn get freightPaisa => integer()();
  IntColumn get discountPaisa => integer()();
  IntColumn get cashPaidPaisa => integer()();
  IntColumn get advancesAppliedPaisa => integer()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get receivedAt => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {supplierId, invoiceNumber},
  ];
}

class PurchaseReceiptItems extends Table {
  TextColumn get id => text()();
  TextColumn get receiptId =>
      text().references(PurchaseReceipts, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitName => text()();
  IntColumn get unitFactorMicros => integer()();
  IntColumn get quantityMicros => integer()();
  IntColumn get baseQuantityMicros => integer()();
  IntColumn get ratePaisa => integer()();
  IntColumn get discountPaisa => integer()();
  IntColumn get freightAllocatedPaisa => integer()();
  IntColumn get capitalizedCostPaisa => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SupplierLedgerEntries extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get supplierId =>
      text().references(Suppliers, #id, onDelete: KeyAction.restrict)();
  TextColumn get sourceType => text()();
  TextColumn get sourceId => text()();
  IntColumn get payableDeltaPaisa => integer().withDefault(const Constant(0))();
  IntColumn get advanceDeltaPaisa => integer().withDefault(const Constant(0))();
  DateTimeColumn get occurredAt => dateTime()();
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {sourceType, sourceId},
  ];
}

class PurchaseReturns extends Table {
  TextColumn get id => text()();
  TextColumn get supplierId =>
      text().references(Suppliers, #id, onDelete: KeyAction.restrict)();
  TextColumn get receiptId =>
      text().references(PurchaseReceipts, #id, onDelete: KeyAction.restrict)();
  TextColumn get reason => text()();
  IntColumn get creditPaisa => integer()();
  BoolColumn get cashRefund => boolean().withDefault(const Constant(false))();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get returnedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PurchaseReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get returnId =>
      text().references(PurchaseReturns, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  IntColumn get quantityMicros => integer()();
  IntColumn get costPaisa => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class StockAdjustments extends Table {
  TextColumn get id => text()();
  TextColumn get reason => text()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get adjustedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class StockAdjustmentItems extends Table {
  TextColumn get id => text()();
  TextColumn get adjustmentId =>
      text().references(StockAdjustments, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  IntColumn get quantityDeltaMicros => integer()();
  IntColumn get valueDeltaPaisa => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesOrders extends Table {
  TextColumn get id => text()();
  TextColumn get number => text().unique()();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get status => text().withDefault(const Constant('confirmed'))();
  IntColumn get discountPaisa => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get orderedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesOrderItems extends Table {
  TextColumn get id => text()();
  TextColumn get orderId =>
      text().references(SalesOrders, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitName => text()();
  IntColumn get unitFactorMicros => integer()();
  IntColumn get quantityMicros => integer()();
  IntColumn get deliveredQuantityMicros =>
      integer().withDefault(const Constant(0))();
  IntColumn get ratePaisa => integer()();
  IntColumn get discountPaisa => integer().withDefault(const Constant(0))();
  IntColumn get minimumPricePaisa => integer().nullable()();
  TextColumn get customTag => text().nullable()();
  TextColumn get customFieldsJson => text().withDefault(const Constant('{}'))();
  /// Serial number / IMEI captured on this sale line.
  TextColumn get serialOrImei => text().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesDeliveries extends Table {
  TextColumn get id => text()();
  TextColumn get number => text().unique()();
  TextColumn get orderId =>
      text().references(SalesOrders, #id, onDelete: KeyAction.restrict)();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get deliveryPerson => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get deliveredAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesInvoices extends Table {
  TextColumn get id => text()();
  TextColumn get number => text().unique()();
  TextColumn get deliveryId => text().unique().references(
    SalesDeliveries,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get orderId =>
      text().references(SalesOrders, #id, onDelete: KeyAction.restrict)();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  IntColumn get subtotalPaisa => integer()();
  IntColumn get discountPaisa => integer()();
  IntColumn get totalPaisa => integer()();
  IntColumn get cashReceivedPaisa => integer()();
  IntColumn get advanceAppliedPaisa => integer()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get invoicedAt => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesInvoiceItems extends Table {
  TextColumn get id => text()();
  TextColumn get invoiceId =>
      text().references(SalesInvoices, #id, onDelete: KeyAction.restrict)();
  TextColumn get orderItemId =>
      text().references(SalesOrderItems, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  TextColumn get unitName => text()();
  IntColumn get unitFactorMicros => integer()();
  IntColumn get quantityMicros => integer()();
  IntColumn get baseQuantityMicros => integer()();
  IntColumn get ratePaisa => integer()();
  IntColumn get discountPaisa => integer()();
  IntColumn get costSnapshotPaisa => integer()();
  TextColumn get customTag => text().nullable()();
  TextColumn get customFieldsJson => text().withDefault(const Constant('{}'))();
  /// Serial number / IMEI copied from the delivered sale line.
  TextColumn get serialOrImei => text().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CustomerLedgerEntries extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get sourceType => text()();
  TextColumn get sourceId => text()();
  IntColumn get receivableDeltaPaisa =>
      integer().withDefault(const Constant(0))();
  IntColumn get advanceDeltaPaisa => integer().withDefault(const Constant(0))();
  DateTimeColumn get occurredAt => dateTime()();
  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {sourceType, sourceId},
  ];
}

class SalesReturns extends Table {
  TextColumn get id => text()();
  TextColumn get number => text().unique()();
  TextColumn get invoiceId =>
      text().references(SalesInvoices, #id, onDelete: KeyAction.restrict)();
  TextColumn get customerId =>
      text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get reason => text()();
  BoolColumn get cashRefund => boolean()();
  BoolColumn get goodsAccepted => boolean()();
  IntColumn get creditPaisa => integer()();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get returnedAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SalesReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get returnId =>
      text().references(SalesReturns, #id, onDelete: KeyAction.restrict)();
  TextColumn get invoiceItemId =>
      text().references(SalesInvoiceItems, #id, onDelete: KeyAction.restrict)();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.restrict)();
  IntColumn get quantityMicros => integer()();
  IntColumn get baseQuantityMicros => integer()();
  IntColumn get creditPaisa => integer()();
  IntColumn get costSnapshotPaisa => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Named cash, bank and wallet accounts. Balances are derived from journals.
class FinancialAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get kind => text()();
  TextColumn get ledgerCode => text().unique()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Append-only financial events; corrections are linked reversal rows.
class FinancialEntries extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get accountId => text().nullable().references(
    FinancialAccounts,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get partyType => text().nullable()();
  TextColumn get partyId => text().nullable()();
  IntColumn get amountPaisa => integer()();
  IntColumn get appliedPaisa => integer().withDefault(const Constant(0))();
  TextColumn get method => text().nullable()();
  TextColumn get reference => text().nullable()();
  TextColumn get category => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get reversalOfId => text().nullable().references(
    FinancialEntries,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get validationState =>
      text().withDefault(const Constant('pending_server_validation'))();
  DateTimeColumn get occurredAt => dateTime()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

class PaymentAllocations extends Table {
  TextColumn get id => text()();
  TextColumn get entryId =>
      text().references(FinancialEntries, #id, onDelete: KeyAction.restrict)();
  TextColumn get invoiceId => text().nullable().references(
    SalesInvoices,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get receiptId => text().nullable().references(
    PurchaseReceipts,
    #id,
    onDelete: KeyAction.restrict,
  )();
  IntColumn get amountPaisa => integer()();
  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    LocalBusinessProfile,
    Products,
    ProductUnits,
    Suppliers,
    Customers,
    CustomerProductPrices,
    CustomerCategoryPrices,
    StockMovements,
    JournalEntries,
    JournalLines,
    AuditEvents,
    IdempotencyRecords,
    PurchaseOrders,
    PurchaseOrderItems,
    PurchaseReceipts,
    PurchaseReceiptItems,
    SupplierLedgerEntries,
    PurchaseReturns,
    PurchaseReturnItems,
    StockAdjustments,
    StockAdjustmentItems,
    SalesOrders,
    SalesOrderItems,
    SalesDeliveries,
    SalesInvoices,
    SalesInvoiceItems,
    CustomerLedgerEntries,
    SalesReturns,
    SalesReturnItems,
    FinancialAccounts,
    FinancialEntries,
    PaymentAllocations,
  ],
)
class LocalDatabase extends _$LocalDatabase {
  LocalDatabase([QueryExecutor? executor]) : this._(executor, 'saeed_traders');

  LocalDatabase.named(String name) : this._(null, name);

  LocalDatabase._(QueryExecutor? executor, String name)
    : super(
        executor ??
            driftDatabase(
              name: name,
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ),
      );

  @override
  int get schemaVersion => 16;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createInventoryIndexes();
      final now = DateTime.now().toUtc();
      await into(localBusinessProfile).insert(
        LocalBusinessProfileCompanion.insert(
          id: 'current',
          businessId: 'local-unregistered-business',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await into(financialAccounts).insert(
        FinancialAccountsCompanion.insert(
          id: 'default-cash',
          name: 'Cash',
          kind: 'cash',
          ledgerCode: 'cash',
          createdAt: DateTime.now().toUtc(),
        ),
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(suppliers);
        await m.createTable(customers);
        await m.createTable(customerProductPrices);
        await m.createTable(customerCategoryPrices);
      }
      if (from < 3) {
        await m.createTable(stockMovements);
        await m.createTable(journalEntries);
        await m.createTable(journalLines);
        await m.createTable(auditEvents);
        await m.createTable(idempotencyRecords);
        await m.createTable(purchaseOrders);
        await m.createTable(purchaseOrderItems);
        await m.createTable(purchaseReceipts);
        await m.createTable(purchaseReceiptItems);
        await m.createTable(supplierLedgerEntries);
        await m.createTable(purchaseReturns);
        await m.createTable(purchaseReturnItems);
        await m.createTable(stockAdjustments);
        await m.createTable(stockAdjustmentItems);
        final existingProducts = await select(products).get();
        for (final product in existingProducts) {
          if (product.openingStockMicros <= 0) continue;
          final movementId = 'migration-opening-${product.id}';
          final journalId = 'migration-opening-${product.id}';
          final value =
              ((BigInt.from(product.openingStockMicros) *
                              BigInt.from(product.purchasePricePaisa) +
                          BigInt.from(quantityScale ~/ 2)) ~/
                      BigInt.from(quantityScale))
                  .toInt();
          await into(stockMovements).insert(
            StockMovementsCompanion.insert(
              id: movementId,
              productId: product.id,
              sourceType: 'opening_stock',
              sourceId: product.id,
              quantityDeltaMicros: product.openingStockMicros,
              valueDeltaPaisa: value,
              averageCostPaisaPerUnitMicros:
                  product.purchasePricePaisa * quantityScale,
              reason: const Value('Opening stock migrated from product record'),
              occurredAt: product.createdAt,
            ),
          );
          await into(journalEntries).insert(
            JournalEntriesCompanion.insert(
              id: journalId,
              sourceType: 'opening_stock',
              sourceId: product.id,
              occurredAt: product.createdAt,
            ),
          );
          await into(journalLines).insert(
            JournalLinesCompanion.insert(
              id: '$journalId-inventory',
              journalId: journalId,
              accountCode: 'inventory',
              debitPaisa: Value(value),
            ),
          );
          await into(auditEvents).insert(
            AuditEventsCompanion.insert(
              id: 'migration-opening-audit-${product.id}',
              entityType: 'stock',
              entityId: product.id,
              action: 'opening_stock_migrated',
              reason: const Value(
                'Opening quantity valued at the recorded purchase price during v3 migration',
              ),
              occurredAt: product.createdAt,
            ),
          );
          await into(journalLines).insert(
            JournalLinesCompanion.insert(
              id: '$journalId-equity',
              journalId: journalId,
              accountCode: 'opening_equity',
              creditPaisa: Value(value),
            ),
          );
        }
      }
      if (from >= 3 && from < 4) {
        await m.addColumn(purchaseReturns, purchaseReturns.cashRefund);
      }
      if (from < 5) {
        await m.createTable(salesOrders);
        await m.createTable(salesOrderItems);
        await m.createTable(salesDeliveries);
        await m.createTable(salesInvoices);
        await m.createTable(salesInvoiceItems);
        await m.createTable(customerLedgerEntries);
        await m.createTable(salesReturns);
        await m.createTable(salesReturnItems);
      }
      if (from < 6) {
        await m.createTable(financialAccounts);
        await m.createTable(financialEntries);
        await m.createTable(paymentAllocations);
        final cashAccount = await (select(
          financialAccounts,
        )..where((a) => a.id.equals('default-cash'))).getSingleOrNull();
        if (cashAccount == null) {
          await into(financialAccounts).insert(
            FinancialAccountsCompanion.insert(
              id: 'default-cash',
              name: 'Cash',
              kind: 'cash',
              ledgerCode: 'cash',
              createdAt: DateTime.utc(2000),
            ),
          );
        }
      }
      if (from < 7) {
        final existing = await customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
          variables: const [Variable<String>('local_business_profile')],
        ).get();
        if (existing.isEmpty) {
          await m.createTable(localBusinessProfile);
        }
        final profile = await (select(
          localBusinessProfile,
        )..where((row) => row.id.equals('current'))).getSingleOrNull();
        if (profile == null) {
          final now = DateTime.now().toUtc();
          await into(localBusinessProfile).insert(
            LocalBusinessProfileCompanion.insert(
              id: 'current',
              businessId: 'legacy-local-business',
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      }
      if (from < 8) {
        await customStatement(
          "UPDATE local_business_profile SET name = '', business_id = 'legacy-local-business', onboarding_complete = 0, updated_at = ? WHERE id = 'current' AND business_id = 'legacy-saeed-traders' AND name = 'Saeed Traders' AND address IS NULL AND logo_data IS NULL AND stamp_data IS NULL AND brand_color_argb IS NULL AND preferences_json = '{}'",
          [DateTime.now().toUtc().millisecondsSinceEpoch],
        );
      }
      if (from < 9) {
        await _addColumnIfMissing(m, products, products.iconName);
      }
      if (from < 10) {
        await _addColumnIfMissing(m, salesInvoices, salesInvoices.dueDate);
        await _addColumnIfMissing(
          m,
          purchaseReceipts,
          purchaseReceipts.dueDate,
        );
      }
      if (from < 11) {
        await _addColumnIfMissing(m, products, products.isService);
        await _addColumnIfMissing(m, products, products.customTag);
        await _addColumnIfMissing(m, products, products.customFieldsJson);
        await _addColumnIfMissing(
          m,
          salesOrderItems,
          salesOrderItems.customTag,
        );
        await _addColumnIfMissing(
          m,
          salesOrderItems,
          salesOrderItems.customFieldsJson,
        );
        await _addColumnIfMissing(
          m,
          salesInvoiceItems,
          salesInvoiceItems.customTag,
        );
        await _addColumnIfMissing(
          m,
          salesInvoiceItems,
          salesInvoiceItems.customFieldsJson,
        );
      }
      if (from < 12) {
        await _createInventoryIndexes();
      }
      if (from < 13) {
        await customStatement(
          'ALTER TABLE sales_invoices ADD COLUMN tamper_seal TEXT',
        );
        await customStatement(
          'ALTER TABLE financial_entries ADD COLUMN tamper_seal TEXT',
        );
        await _createInventoryIndexes();
      }
      if (from < 14) {
        await _createInventoryIndexes();
      }
      if (from < 15) {
        await _addColumnIfMissing(m, products, products.expiryDate);
        await _addColumnIfMissing(m, products, products.serialOrImei);
        await _addColumnIfMissing(
          m,
          salesOrderItems,
          salesOrderItems.serialOrImei,
        );
        await _addColumnIfMissing(
          m,
          salesInvoiceItems,
          salesInvoiceItems.serialOrImei,
        );
      }
      if (from < 16) {
        await _addColumnIfMissing(
          m,
          products,
          products.wholesalePricePaisa,
        );
        await _addColumnIfMissing(m, products, products.packSizeMicros);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA synchronous = FULL');
      // 10M+ row workspaces: keep the page cache warm, map the file and use
      // memory for temporary B-trees so list and report queries stay fast.
      await customStatement('PRAGMA cache_size = -32000');
      await customStatement('PRAGMA temp_store = MEMORY');
      await customStatement('PRAGMA mmap_size = 268435456');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );

  /// Adds a column only when the table does not have it yet. Legacy profile
  /// databases can already contain newer columns, and a duplicate `ALTER`
  /// would break the upgrade.
  Future<void> _addColumnIfMissing<T extends Object>(
    Migrator m,
    TableInfo<Table, T> table,
    GeneratedColumn<T> column,
  ) async {
    final rows = await customSelect(
      'PRAGMA table_info(${table.actualTableName})',
    ).get();
    if (rows.any((row) => row.read<String>('name') == column.name)) return;
    await m.addColumn(table, column);
  }

  /// Catalog indexes keep 5,000+ SKU name/code/category/brand searches and
  /// per-product stock aggregates fast on existing local databases.
  /// Live stock itself stays derived from append-only stock movements, so
  /// there is deliberately no denormalized current-stock column to drift.
  Future<void> _createInventoryIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_name ON products (name)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_sku ON products (sku)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_category ON products (category)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_brand ON products (brand)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_minimum_stock ON products (minimum_stock_micros)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_stock_movements_product ON stock_movements (product_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_stock_movements_product_occurred ON stock_movements (product_id, occurred_at)',
    );

    /// Composite indexes keep lookups across 10,000,000+ records (50+ years of
    /// invoices, receipts, customers, suppliers and ledger entries) under 50ms:
    /// sale invoices by customer/date/number, purchase receipts by
    /// supplier/invoice number, journal lines by account code and financial
    /// entries by occurrence date.
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoices_customer ON sales_invoices (customer_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoices_invoiced_at ON sales_invoices (invoiced_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoices_number ON sales_invoices (number)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_purchase_receipts_supplier ON purchase_receipts (supplier_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_purchase_receipts_invoice_number ON purchase_receipts (invoice_number)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_journal_lines_account_code ON journal_lines (account_code)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_financial_entries_occurred_at ON financial_entries (occurred_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoices_invoiced_at_id '
      'ON sales_invoices (invoiced_at, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_customers_created_at ON customers (created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_suppliers_created_at ON suppliers (created_at)',
    );

    /// Each SQLite file holds exactly one business workspace, so the business
    /// scope is the file itself and every list index leads with the owner or
    /// activity column instead of a repeated business_id. The indexes below
    /// cover `(customer, date)`, `(party, date)` and `(active, created)` reads
    /// used by list pages, khata views and reminder queries on 10M+ rows.
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoices_customer_invoiced_at '
      'ON sales_invoices (customer_id, invoiced_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_orders_customer_ordered_at '
      'ON sales_orders (customer_id, ordered_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_customer_ledger_customer_occurred_at '
      'ON customer_ledger_entries (customer_id, occurred_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_customer_ledger_occurred_at '
      'ON customer_ledger_entries (occurred_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_financial_entries_party_occurred_at '
      'ON financial_entries (party_id, occurred_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_financial_entries_kind_occurred_at '
      'ON financial_entries (kind, occurred_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_purchase_receipts_supplier_received_at '
      'ON purchase_receipts (supplier_id, received_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_customers_active_created_at '
      'ON customers (is_active, created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_products_active_created_at '
      'ON products (is_active, created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_suppliers_active_created_at '
      'ON suppliers (is_active, created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sales_invoice_items_invoice '
      'ON sales_invoice_items (invoice_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_payment_allocations_entry '
      'ON payment_allocations (entry_id)',
    );
  }

  /// Recomputes the SHA-256 tamper seal of every sales invoice and financial
  /// entry using the workspace device signing secret and compares it with the
  /// stored seal. External edits through raw SQLite editors produce a
  /// mismatch, which the Settings & Security screen surfaces as a tamper
  /// alert. Authorized edits made through the app recompute their seal and
  /// never appear here.
  Future<({int total, int valid, List<String> mismatched})> verifyTamperSeals({
    required String deviceSigningSecret,
  }) async {
    final mismatched = <String>[];
    var total = 0;

    final invoiceRows = await customSelect(
      '''SELECT id, number, customer_id, subtotal_paisa, discount_paisa,
         total_paisa, cash_received_paisa, advance_applied_paisa,
         invoiced_at, due_date, tamper_seal FROM sales_invoices''',
    ).get();
    total += invoiceRows.length;
    for (final row in invoiceRows) {
      final expected = computeTamperSeal(
        deviceSigningSecret: deviceSigningSecret,
        fields: {
          'id': row.read<String>('id'),
          'number': row.read<String>('number'),
          'customer_id': row.read<String>('customer_id'),
          'subtotal_paisa': row.read<int>('subtotal_paisa'),
          'discount_paisa': row.read<int>('discount_paisa'),
          'total_paisa': row.read<int>('total_paisa'),
          'cash_received_paisa': row.read<int>('cash_received_paisa'),
          'advance_applied_paisa': row.read<int>('advance_applied_paisa'),
          'invoiced_at_ms': row.read<int>('invoiced_at'),
          'due_date_ms': row.readNullable<int>('due_date'),
        },
      );
      final stored = row.readNullable<String>('tamper_seal');
      if (!isValidTamperSeal(stored) || stored != expected) {
        mismatched.add(row.read<String>('id'));
      }
    }

    final entryRows = await customSelect(
      '''SELECT id, kind, amount_paisa, applied_paisa, method, reference,
         category, notes, occurred_at, tamper_seal FROM financial_entries''',
    ).get();
    total += entryRows.length;
    for (final row in entryRows) {
      final expected = computeTamperSeal(
        deviceSigningSecret: deviceSigningSecret,
        fields: {
          'id': row.read<String>('id'),
          'kind': row.read<String>('kind'),
          'amount_paisa': row.read<int>('amount_paisa'),
          'applied_paisa': row.read<int>('applied_paisa'),
          'method': row.readNullable<String>('method'),
          'reference': row.readNullable<String>('reference'),
          'category': row.readNullable<String>('category'),
          'notes': row.readNullable<String>('notes'),
          'occurred_at_ms': row.read<int>('occurred_at'),
        },
      );
      final stored = row.readNullable<String>('tamper_seal');
      if (!isValidTamperSeal(stored) || stored != expected) {
        mismatched.add(row.read<String>('id'));
      }
    }

    return (
      total: total,
      valid: total - mismatched.length,
      mismatched: mismatched,
    );
  }
}
