import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business_type.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../core/search/phonetic.dart';
import '../../core/theme/app_theme.dart';
import '../../core/security/access_mode.dart';
import '../audit/owner_audit.dart';
import '../customers/customer_repository.dart';
import '../products/product_repository.dart';
import '../purchases/purchase_repository.dart';
import '../settings/business_profile_repository.dart';
import '../../shared/widgets/payment_qr.dart';
import 'held_bills.dart';
import 'pos_quick_add.dart';
import 'sales_page.dart';
import 'sales_repository.dart';

class _CartLine {
  _CartLine({
    required this.productId,
    required this.name,
    required this.category,
    required this.unitName,
    required this.ratePaisa,
    this.quantityMicros = quantityScale,
    this.custom = false,
    this.serial,
  });

  final String productId;
  final String name;
  final String? category;
  final String unitName;
  int ratePaisa;
  int quantityMicros;
  final bool custom;
  String? serial;

  int get linePaisa =>
      ((BigInt.from(quantityMicros) * BigInt.from(ratePaisa) +
                  BigInt.from(quantityScale ~/ 2)) ~/
              BigInt.from(quantityScale))
          .toInt();

  HeldBillLine toHeld() => HeldBillLine(
    productId: productId,
    name: name,
    category: category,
    unitName: unitName,
    ratePaisa: ratePaisa,
    quantityMicros: quantityMicros,
    custom: custom,
    serial: serial,
  );
}

/// World-class split-screen POS counter: a visual product grid on the left and
/// a live cart / receipt panel on the right.
class VisualPosCounter extends ConsumerStatefulWidget {
  const VisualPosCounter({required this.isUrdu, super.key});

  final bool isUrdu;

  @override
  ConsumerState<VisualPosCounter> createState() => _VisualPosCounterState();
}

class _VisualPosCounterState extends ConsumerState<VisualPosCounter> {
  final _search = TextEditingController();
  final _customName = TextEditingController();
  final _customPrice = TextEditingController();
  final _discount = TextEditingController();
  final _cash = TextEditingController();
  final _digital = TextEditingController();
  final List<_CartLine> _lines = [];
  String? _category;
  String? _customerId;
  String _digitalMethod = 'jazzcash';
  bool _saving = false;

  /// Retail or Holsale (wholesale) counter mode.
  bool _wholesale = false;

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  void dispose() {
    _search.dispose();
    _customName.dispose();
    _customPrice.dispose();
    _discount.dispose();
    _cash.dispose();
    _digital.dispose();
    super.dispose();
  }

  int get _subtotalPaisa =>
      _lines.fold<int>(0, (sum, line) => sum + line.linePaisa);

  int get _discountPaisa => parseScaled(_discount.text, scaleDigits: 2) ?? 0;

  int get _grandPaisa {
    final value = _subtotalPaisa - _discountPaisa;
    return value < 0 ? 0 : value;
  }

  int get _cashPaisa => parseScaled(_cash.text, scaleDigits: 2) ?? 0;

  int get _digitalPaisa => parseScaled(_digital.text, scaleDigits: 2) ?? 0;

  int get _receivedPaisa => _cashPaisa + _digitalPaisa;

  int get _udhaarPaisa {
    final value = _grandPaisa - _receivedPaisa;
    return value < 0 ? 0 : value;
  }

  String _money(int paisa) =>
      '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(paisa, scaleDigits: 2)}';

  void _message(String value) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(value)));

  int _rateFor(Product product) => _wholesale
      ? (product.wholesalePricePaisa ?? product.sellingPricePaisa)
      : product.sellingPricePaisa;

  void _addProduct(
    ProductRecord record, {
    int quantityMicros = quantityScale,
    bool fullPack = false,
  }) {
    final product = record.product;
    final pack = product.packSizeMicros;
    final quantity = fullPack && pack > 0 ? pack : quantityMicros;
    setState(() {
      final index = _lines.indexWhere((line) => line.productId == product.id);
      if (index >= 0) {
        _lines[index].quantityMicros += quantity;
        _lines[index].ratePaisa = _rateFor(product);
      } else {
        _lines.add(
          _CartLine(
            productId: product.id,
            name: product.name,
            category: product.category,
            unitName: product.baseUnit,
            ratePaisa: _rateFor(product),
            quantityMicros: quantity,
          ),
        );
      }
    });
  }

  /// Switches every cart line between Retail and Wholesale rates.
  void _setWholesaleMode(bool value, List<ProductRecord> products) {
    setState(() {
      _wholesale = value;
      for (final line in _lines) {
        if (line.custom) continue;
        final product = products
            .where((record) => record.product.id == line.productId)
            .firstOrNull
            ?.product;
        if (product != null) line.ratePaisa = _rateFor(product);
      }
    });
  }

  /// Scan / USB barcode entry: type or scan a code and add it at once.
  Future<void> _scanBarcode(List<ProductRecord> products) async {
    final controller = TextEditingController();
    try {
      final code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(t('Scan Barcode', 'بارکوڈ اسکین')),
          content: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.go,
            onSubmitted: (value) => Navigator.pop(dialogContext, value),
            decoration: InputDecoration(
              labelText: t(
                'Barcode / item code (USB scanner or type)',
                'بارکوڈ / آئٹم کوڈ (یو ایس بی اسکینر یا ٹائپ)',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(t('Cancel', 'منسوخ')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(t('Add to cart', 'ٹوکری میں شامل کریں')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      _search.text = (code ?? '').trim();
      if (_search.text.isNotEmpty) _submitSearch(products);
    } finally {
      controller.dispose();
    }
  }

  /// Barcode / SKU fast entry: `Enter` in the search box adds an exact code
  /// match at once and bumps its quantity when the item is already in the cart.
  void _submitSearch(List<ProductRecord> products) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return;
    final match = products
        .where((record) => record.product.isActive)
        .where(
          (record) =>
              (record.product.barcode ?? '').trim().toLowerCase() == query ||
              record.product.sku.trim().toLowerCase() == query,
        )
        .firstOrNull;
    if (match == null) {
      _message(
        t(
          'No exact barcode or item code match.',
          'اس بارکوڈ یا آئٹم کوڈ کا کوئی میچ نہیں ملا۔',
        ),
      );
      return;
    }
    _addProduct(match);
    _search.clear();
  }

  Future<void> _addCustomItem() async {
    final name = _customName.text.trim();
    final price = parseScaled(_customPrice.text, scaleDigits: 2);
    if (name.isEmpty || price == null || price <= 0) {
      _message(
        t(
          'Enter a custom item name and price.',
          'اپنی شے کا نام اور قیمت درج کریں۔',
        ),
      );
      return;
    }
    final db = ref.read(localDatabaseProvider);
    try {
      final existing = await (db.select(
        db.products,
      )..where((row) => row.name.equals(name))).getSingleOrNull();
      var productId = existing?.id;
      var unitName = existing?.baseUnit ?? 'pcs';
      if (existing == null) {
        // Unlisted items are saved as a service product: it is billable at
        // once and never moves stock.
        final baseSku = name
            .toUpperCase()
            .replaceAll(RegExp(r'[^A-Z0-9]'), '')
            .padRight(6, 'X')
            .substring(0, 6);
        await ref
            .read(productRepositoryProvider)
            .save(
              ProductDraft(
                name: name,
                sku:
                    'CUS-$baseSku-${DateTime.now().microsecondsSinceEpoch % 100000}',
                barcode: null,
                category: 'Custom',
                brand: null,
                description: null,
                purchasePricePaisa: 0,
                sellingPricePaisa: price,
                minimumSellingPricePaisa: null,
                baseUnit: 'pcs',
                openingStockMicros: 0,
                minimumStockMicros: 0,
                isActive: true,
                units: const [],
                isService: true,
              ),
            );
        productId = (await (db.select(
          db.products,
        )..where((row) => row.name.equals(name))).getSingleOrNull())?.id;
        unitName = 'pcs';
      }
      if (productId == null) {
        throw StateError('The custom item could not be saved.');
      }
      if (!mounted) return;
      setState(() {
        final index = _lines.indexWhere((line) => line.productId == productId);
        if (index >= 0) {
          _lines[index].quantityMicros += quantityScale;
        } else {
          _lines.add(
            _CartLine(
              productId: productId!,
              name: name,
              category: 'Custom',
              unitName: unitName,
              ratePaisa: existing?.sellingPricePaisa ?? price,
              custom: true,
            ),
          );
        }
        _customName.clear();
        _customPrice.clear();
      });
    } catch (error) {
      if (mounted) _message(AppStrings.of(context).errorMessage(error));
    }
  }

  Future<String> _walkInCustomerId() async {
    final db = ref.read(localDatabaseProvider);
    final name = isUrdu ? 'نقد گاہک' : 'Walk-in Cash Customer';
    final existing =
        await (db.select(db.customers)
              ..where((row) => row.isActive.equals(true))
              ..where((row) => row.shopName.equals(name)))
            .getSingleOrNull();
    if (existing != null) return existing.id;
    await CustomerRepository(db).save(
      CustomerDraft(
        shopName: name,
        contactName: null,
        phone: null,
        address: null,
        market: null,
        creditLimitPaisa: null,
        notes: 'Walk-in cash sale',
        isActive: true,
      ),
    );
    final created = await (db.select(
      db.customers,
    )..where((row) => row.shopName.equals(name))).getSingle();
    return created.id;
  }

  Future<void> _holdBill() async {
    if (_lines.isEmpty) {
      _message(
        t('Add at least one item to the cart.', 'ٹوکری میں ایک شے شامل کریں۔'),
      );
      return;
    }
    final customers = ref.read(customersProvider).value ?? const <Customer>[];
    final customerName = customers
        .where((customer) => customer.id == _customerId)
        .firstOrNull
        ?.shopName;
    final now = DateTime.now();
    final bill = HeldBill(
      id: 'held-${now.microsecondsSinceEpoch}',
      heldAt: now,
      lines: [for (final line in _lines) line.toHeld()],
      customerId: _customerId,
      discountPaisa: _discountPaisa,
      label: customerName ?? t('Walk-in', 'نقد گاہک'),
    );
    try {
      await HeldBillRepository(ref.read(localDatabaseProvider)).save(bill);
      if (!mounted) return;
      setState(_clearCart);
      ref.read(heldBillsRevisionProvider.notifier).bump();
      _message(
        t(
          'Bill held. Serve the next customer.',
          'بل ہولڈ ہو گیا۔ اگلے گاہک کی خدمت کریں۔',
        ),
      );
    } catch (error) {
      if (mounted) _message(AppStrings.of(context).errorMessage(error));
    }
  }

  void _clearCart() {
    _lines.clear();
    _discount.clear();
    _cash.clear();
    _digital.clear();
    _customerId = null;
  }

  Future<void> _openHeldBills() async {
    final bills = ref.read(heldBillsProvider).value ?? const <HeldBill>[];
    if (bills.isEmpty) return;
    final selected = await showDialog<HeldBill>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(
          t('Held Bills (${bills.length})', 'ہولڈ بل (${bills.length})'),
        ),
        children: [
          for (final bill in bills)
            ListTile(
              leading: const Icon(Icons.pause_circle_outline),
              title: Text(
                bill.label.isEmpty ? t('Walk-in', 'نقد گاہک') : bill.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${bill.itemCount} ${t('items', 'اشیاء')} · '
                '${_money(bill.totalPaisa - bill.discountPaisa)} · '
                '${TimeOfDay.fromDateTime(bill.heldAt).format(context)}',
              ),
              onTap: () => Navigator.pop(dialogContext, bill),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    if (_lines.isNotEmpty) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(t('Resume held bill?', 'ہولڈ بل دوبارہ کھولیں؟')),
          content: Text(
            t(
              'The current cart will be cleared.',
              'موجودہ ٹوکری صاف ہو جائے گی۔',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(t('Cancel', 'منسوخ')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(t('Resume', 'کھولیں')),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    try {
      await HeldBillRepository(
        ref.read(localDatabaseProvider),
      ).remove(selected.id);
      ref.read(heldBillsRevisionProvider.notifier).bump();
    } catch (_) {
      // A held bill that cannot be removed is still resumable.
    }
    if (!mounted) return;
    setState(() {
      _lines
        ..clear()
        ..addAll([
          for (final line in selected.lines)
            _CartLine(
              productId: line.productId,
              name: line.name,
              category: line.category,
              unitName: line.unitName,
              ratePaisa: line.ratePaisa,
              quantityMicros: line.quantityMicros,
              custom: line.custom,
              serial: line.serial,
            ),
        ]);
      _customerId = selected.customerId;
      _discount.text = selected.discountPaisa == 0
          ? ''
          : formatScaled(selected.discountPaisa, scaleDigits: 2);
      _cash.clear();
      _digital.clear();
    });
  }

  /// Serial / IMEI note for one sale line; it prints on the invoice PDF.
  Future<void> _editSerial(_CartLine line) async {
    final controller = TextEditingController(text: line.serial ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('Serial / IMEI', 'سیریل / آئی ایم ای آئی')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t(
              'Serial number / IMEI (optional)',
              'سیریل نمبر / آئی ایم ای آئی (اختیاری)',
            ),
          ),
          onSubmitted: (text) => Navigator.pop(dialogContext, text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('Cancel', 'منسوخ')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(t('Save', 'محفوظ')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    setState(() => line.serial = value.trim().isEmpty ? null : value.trim());
  }

  Future<void> _complete() async {
    if (_lines.isEmpty) {
      _message(
        t('Add at least one item to the cart.', 'ٹوکری میں ایک شے شامل کریں۔'),
      );
      return;
    }
    if (_discountPaisa > _subtotalPaisa) {
      _message(t('Discount is more than the bill.', 'رعایت بل سے زیادہ ہے۔'));
      return;
    }
    if (_receivedPaisa > _grandPaisa) {
      _message(
        t(
          'Received payment is more than the bill.',
          'موصول رقم بل سے زیادہ ہے۔',
        ),
      );
      return;
    }
    if (_udhaarPaisa > 0 && _customerId == null) {
      _message(
        t(
          'Select the customer for the udhaar part.',
          'ادھار والے حصے کے لیے گاہک منتخب کریں۔',
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final repository = ref.read(salesRepositoryProvider);
      final customerId = _customerId ?? await _walkInCustomerId();
      final orderId = await repository.createOrder(
        SalesOrderDraft(
          customerId: customerId,
          lines: [
            for (final line in _lines)
              SalesLineDraft(
                productId: line.productId,
                unitName: line.unitName,
                unitFactorMicros: quantityScale,
                quantityMicros: line.quantityMicros,
                ratePaisa: line.ratePaisa,
                serialOrImei: line.serial,
              ),
          ],
          discountPaisa: _discountPaisa,
        ),
        idempotencyKey: 'pos-order-${DateTime.now().microsecondsSinceEpoch}',
      );
      final discountPaisa = _discountPaisa;
      final cashierMode = ref.read(cashierModeProvider);
      final items = await repository.orderItems(orderId);
      final deliveryId = await repository.postDelivery(
        DeliveryDraft(
          orderId: orderId,
          quantitiesByOrderItem: {
            for (final item in items) item.id: item.quantityMicros,
          },
          cashReceivedPaisa: _cashPaisa,
          digitalReceivedPaisa: _digitalPaisa,
          digitalMethod: _digitalPaisa > 0 ? _digitalMethod : null,
          notes: _udhaarPaisa > 0
              ? 'Split payment / partial udhaar (POS)'
              : 'Cash sale (POS)',
        ),
        idempotencyKey: 'pos-delivery-${DateTime.now().microsecondsSinceEpoch}',
      );
      final db = ref.read(localDatabaseProvider);
      final invoice = await (db.select(
        db.salesInvoices,
      )..where((row) => row.deliveryId.equals(deliveryId))).getSingleOrNull();
      if (!mounted) return;
      setState(() {
        _lines.clear();
        _discount.clear();
        _cash.clear();
        _digital.clear();
        _customerId = null;
      });
      if (discountPaisa > 0) {
        await logOwnerActivity(
          ref,
          action: 'discount',
          entityType: 'sales_invoice',
          entityId: invoice?.id ?? orderId,
          amountPaisa: discountPaisa,
          detail:
              'Discount Rs. ${formatScaled(discountPaisa, scaleDigits: 2)} on '
              '${invoice?.number ?? orderId}'
              '${cashierMode ? ' (cashier mode)' : ''}',
        );
      }
      if (invoice != null && mounted) {
        await printSalesInvoice(context, ref, invoice);
      }
    } catch (error) {
      if (mounted) _message(AppStrings.of(context).errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products =
        ref.watch(productsProvider).value ?? const <ProductRecord>[];
    final inventory =
        ref.watch(inventorySummaryProvider).value ?? const <InventoryBalance>[];
    final customers = ref.watch(customersProvider).value ?? const <Customer>[];
    final balances =
        ref.watch(customerBalancesProvider).value ?? const <String, int>{};
    final heldCount = ref.watch(heldBillsProvider).value?.length ?? 0;
    final quickAddId = ref.watch(posQuickAddProvider);
    if (quickAddId != null) {
      final match = products
          .where((record) => record.product.id == quickAddId)
          .firstOrNull;
      if (match != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _addProduct(match);
          ref.read(posQuickAddProvider.notifier).clear();
        });
      }
    }
    final type = businessTypeFromPreferences(
      ref.watch(activeBusinessProfileProvider).value?.preferencesJson ?? '{}',
    );
    final stockById = {
      for (final row in inventory) row.product.id: row.quantityMicros,
    };
    final creditWarning = _creditWarning(customers, balances);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heldCount > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ActionChip(
                  avatar: const Icon(
                    Icons.pause_circle_outline,
                    size: 18,
                    color: AppTheme.amber,
                  ),
                  label: Text(
                    t('Held Bills ($heldCount)', 'ہولڈ بل ($heldCount)'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: _openHeldBills,
                ),
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final grid = _productPane(context, products, stockById, type);
                final cart = _cartPane(context, customers, creditWarning);
                if (!wide) {
                  return Column(
                    children: [
                      Expanded(flex: 3, child: grid),
                      const SizedBox(height: 12),
                      Expanded(flex: 2, child: cart),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 62, child: grid),
                    const SizedBox(width: 16),
                    Expanded(flex: 38, child: cart),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Red warning when a credit sale would cross the customer's max udhaar.
  String? _creditWarning(List<Customer> customers, Map<String, int> balances) {
    if (_customerId == null || _udhaarPaisa <= 0) return null;
    final customer = customers
        .where((row) => row.id == _customerId)
        .firstOrNull;
    final limit = customer?.creditLimitPaisa;
    if (customer == null || limit == null) return null;
    final projected = (balances[customer.id] ?? 0) + _udhaarPaisa;
    if (projected <= limit) return null;
    return t(
      'Udhaar limit crossed for ${customer.shopName}. '
          'Limit ${_money(limit)}, after this bill ${_money(projected)}.',
      '${customer.shopName} کی ادھار حد سے تجاوز۔ '
          'حد ${_money(limit)}، اس بل کے بعد ${_money(projected)}۔',
    );
  }

  Widget _productPane(
    BuildContext context,
    List<ProductRecord> products,
    Map<String, int> stockById,
    BusinessTypePreset type,
  ) {
    final active = products.where((record) => record.product.isActive).toList();
    final categories = <String>{
      for (final record in active)
        if ((record.product.category ?? '').trim().isNotEmpty)
          record.product.category!.trim(),
    }.toList()..sort();
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _search,
      builder: (context, value, _) {
        final query = value.text.trim();
        final visible = active.where((record) {
          final product = record.product;
          if (_category != null &&
              (product.category ?? '').trim().toLowerCase() !=
                  _category!.toLowerCase()) {
            return false;
          }
          if (query.isEmpty) return true;
          return phoneticMatchesAny([
            product.name,
            product.sku,
            product.barcode ?? '',
            product.brand ?? '',
            product.category ?? '',
          ], query);
        }).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _submitSearch(active),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: t('Scan Barcode', 'بارکوڈ اسکین'),
                  onPressed: () => _scanBarcode(active),
                  icon: const Icon(Icons.qr_code_scanner, size: 20),
                ),
                hintText: t(
                  'Search (chini, cheeni) or scan barcode',
                  'تلاش (چینی، چینی) یا بارکوڈ اسکین کریں',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(t('Retail', 'پرچون')),
                      icon: const Icon(Icons.storefront_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(t('Wholesale', 'ہول سیل')),
                      icon: const Icon(Icons.warehouse_outlined, size: 16),
                    ),
                  ],
                  selected: {_wholesale},
                  onSelectionChanged: (selection) =>
                      _setWholesaleMode(selection.first, active),
                ),
                const SizedBox(width: 8),
                if (_wholesale)
                  Text(
                    t('Holsale rate', 'ہول سیل ریٹ'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.amber,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t('All', 'سب')),
                      selected: _category == null,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                  ),
                  for (final category in categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(categoryIconFor(type, category), size: 16),
                        label: Text(category),
                        selected: _category == category,
                        onSelected: (_) => setState(() => _category = category),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(t('No items found.', 'کوئی شے نہیں ملی۔')),
                    )
                  : GridView.builder(
                      padding: EdgeInsets.zero,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 210,
                            mainAxisExtent: 158,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final record = visible[index];
                        final stock = stockById[record.product.id] ?? 0;
                        return _ProductTile(
                          record: record,
                          stockMicros: stock,
                          type: type,
                          isUrdu: isUrdu,
                          money: _money,
                          ratePaisa: _rateFor(record.product),
                          wholesale: _wholesale,
                          onTap: () => _addProduct(record),
                          onAddPack: record.product.packSizeMicros > 0
                              ? () => _addProduct(record, fullPack: true)
                              : null,
                        );
                      },
                    ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: TextField(
                        controller: _customName,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: t('Quick custom item', 'فوری نئی شے'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _customPrice,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: t('Rs. price', 'روپے قیمت'),
                        ),
                        onSubmitted: (_) => _addCustomItem(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _addCustomItem,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(t('+ Add', '+ شامل')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _cartPane(
    BuildContext context,
    List<Customer> customers,
    String? creditWarning,
  ) {
    final activeCustomers = customers.where((c) => c.isActive).toList();
    final knownCustomer = activeCustomers.any((c) => c.id == _customerId);
    final selectedCustomer = knownCustomer ? _customerId : null;
    final paymentQr = paymentQrValueFromPreferences(
      ref.watch(activeBusinessProfileProvider).value?.preferencesJson,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Live Cart & Receipt', 'زندہ ٹوکری اور رسید'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_lines.isNotEmpty)
                  IconButton(
                    tooltip: t('Clear cart', 'ٹوکری صاف کریں'),
                    onPressed: () => setState(_lines.clear),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                  ),
              ],
            ),
            if (paymentQr.isNotEmpty) ...[
              const SizedBox(height: 8),
              ScanToPayBadge(value: paymentQr, isUrdu: isUrdu),
            ],
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey(selectedCustomer ?? 'walk-in'),
              initialValue: selectedCustomer ?? 'walk-in',
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: t('Customer', 'گاہک'),
              ),
              items: [
                DropdownMenuItem(
                  value: 'walk-in',
                  child: Text(t('Walk-in Cash', 'نقد گاہک')),
                ),
                for (final customer in activeCustomers)
                  DropdownMenuItem(
                    value: customer.id,
                    child: Text(
                      customer.shopName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(
                () => _customerId = value == 'walk-in' ? null : value,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _lines.isEmpty
                  ? Center(
                      child: Text(
                        t(
                          'Tap a product to add it to the cart.',
                          'ٹوکری میں شامل کرنے کے لیے شے پر ٹیپ کریں۔',
                        ),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      itemCount: _lines.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final line = _lines[index];
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.slateSunken,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${_money(line.ratePaisa)} · ${line.unitName}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                    if (line.serial?.trim().isNotEmpty ?? false)
                                      Text(
                                        '${t('Serial', 'سیریل')}: ${line.serial!.trim()}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.amber,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: t(
                                  'Serial / IMEI',
                                  'سیریل / آئی ایم ای آئی',
                                ),
                                onPressed: () => _editSerial(line),
                                icon: Icon(
                                  Icons.qr_code_2,
                                  size: 18,
                                  color:
                                      (line.serial?.trim().isNotEmpty ?? false)
                                      ? AppTheme.amber
                                      : null,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  line.quantityMicros -= quantityScale;
                                  if (line.quantityMicros <= 0) {
                                    _lines.removeAt(index);
                                  }
                                }),
                                icon: const Icon(
                                  Icons.remove_circle_outline,
                                  size: 20,
                                ),
                              ),
                              Text(
                                formatScaled(
                                  line.quantityMicros,
                                  scaleDigits: 6,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(
                                  () => line.quantityMicros += quantityScale,
                                ),
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  size: 20,
                                ),
                              ),
                              SizedBox(
                                width: 74,
                                child: Text(
                                  _money(line.linePaisa),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _discount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                isDense: true,
                labelText: t('Discount (Rs.)', 'رعایت (روپے)'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cash,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.payments_outlined, size: 18),
                      labelText: t('Cash', 'نقد'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _digital,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.smartphone, size: 18),
                      labelText: t('JazzCash / Bank', 'جاز کیش / بینک'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _digitalMethod,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                labelText: t('Digital method', 'ڈیجیٹل طریقہ'),
              ),
              items: [
                DropdownMenuItem(
                  value: 'jazzcash',
                  child: Text(t('JazzCash', 'جاز کیش')),
                ),
                DropdownMenuItem(
                  value: 'easypaisa',
                  child: Text(t('EasyPaisa', 'ایزی پیسہ')),
                ),
                DropdownMenuItem(
                  value: 'bank',
                  child: Text(t('Bank transfer', 'بینک ٹرانسفر')),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _digitalMethod = value ?? 'jazzcash'),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(t('Grand Total', 'کل رقم')),
                Text(
                  _money(_grandPaisa),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  t('Remaining Udhaar', 'باقی ادھار'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  _money(_udhaarPaisa),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _udhaarPaisa > 0
                        ? AppTheme.crimson
                        : AppTheme.emerald,
                  ),
                ),
              ],
            ),
            if (creditWarning != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.crimson.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.crimson.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppTheme.crimson,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        creditWarning,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.crimson,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving || _lines.isEmpty ? null : _holdBill,
                    icon: const Icon(Icons.pause_circle_outline, size: 18),
                    label: Text(t('Hold Bill', 'بل ہولڈ کریں')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _complete,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: _udhaarPaisa > 0
                          ? AppTheme.amber
                          : AppTheme.emerald,
                      foregroundColor: const Color(0xFF04120C),
                    ),
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(
                      t(
                        'Complete & Stamped PDF',
                        'مکمل اور مہر والی پی ڈی ایف',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.record,
    required this.stockMicros,
    required this.type,
    required this.isUrdu,
    required this.money,
    required this.onTap,
    this.ratePaisa,
    this.wholesale = false,
    this.onAddPack,
  });

  final ProductRecord record;
  final int stockMicros;
  final BusinessTypePreset type;
  final bool isUrdu;
  final String Function(int paisa) money;
  final VoidCallback onTap;
  final int? ratePaisa;
  final bool wholesale;
  final VoidCallback? onAddPack;

  @override
  Widget build(BuildContext context) {
    final product = record.product;
    final inStock = stockMicros > 0 || product.isService;
    final stockColor = inStock ? AppTheme.emerald : AppTheme.crimson;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: stockColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: stockColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      categoryIconFor(type, product.category),
                      size: 20,
                      color: stockColor,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: stockColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: stockColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      product.isService
                          ? (isUrdu ? 'سروس' : 'Service')
                          : '${formatScaled(stockMicros, scaleDigits: 6)} ${product.baseUnit}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: stockColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      money(ratePaisa ?? product.sellingPricePaisa),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: wholesale ? AppTheme.amber : AppTheme.emerald,
                      ),
                    ),
                  ),
                  if (onAddPack != null)
                    Tooltip(
                      message: isUrdu
                          ? 'پورا پیک / کارٹن'
                          : 'Sell full pack / carton',
                      child: InkWell(
                        onTap: onAddPack,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.amber.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppTheme.amber.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            isUrdu ? 'پیک' : 'PACK',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.amber,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
