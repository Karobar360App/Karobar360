import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/app_lock_service.dart';
import '../../features/account_codes.dart';
import '../../features/products/product_repository.dart';
import '../../features/products/products_page.dart';
import '../../features/suppliers/supplier_repository.dart';
import '../../core/database/database_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../shared/widgets/smart_product_icon.dart';
import '../../shared/widgets/payment_due_date_picker.dart';
import '../settings/business_profile_repository.dart';
import 'purchase_repository.dart';

class PurchasesPage extends ConsumerStatefulWidget {
  const PurchasesPage({required this.isUrdu, super.key});
  final bool isUrdu;
  @override
  ConsumerState<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends ConsumerState<PurchasesPage> {
  final _search = TextEditingController();
  String _query = '';
  bool get ur => widget.isUrdu;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider);
    final products = ref.watch(productsProvider);
    final supplierRows = suppliers.value ?? const <Supplier>[];
    final suppliersById = {
      for (final supplier in supplierRows) supplier.id: supplier,
    };
    final accountCodes = accountCodesById(
      supplierRows.map((supplier) => supplier.id),
      prefix: 'S',
    );
    final title = ur ? 'خریداری' : 'Purchases';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                ur
                    ? 'خریداری مقامی طور پر محفوظ ہے'
                    : 'Purchases are saved on this device',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              FilledButton.icon(
                onPressed: () => _newOrder(
                  context,
                  suppliers.value ?? const [],
                  products.value ?? const [],
                ),
                icon: const Icon(Icons.playlist_add),
                label: Text(ur ? 'آرڈر بنائیں' : 'New order'),
              ),
              FilledButton.icon(
                onPressed: () => _newReceipt(
                  context,
                  suppliers.value ?? const [],
                  products.value ?? const [],
                ),
                icon: const Icon(Icons.add),
                label: Text(ur ? 'رسید درج کریں' : 'Record receipt'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: ur
                  ? 'اکاؤنٹ کوڈ، نام، فون یا شہر تلاش کریں'
                  : 'Search account code, name, phone or city',
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 104,
            child: StreamBuilder<List<PurchaseOrder>>(
              stream: ref
                  .watch(localDatabaseProvider)
                  .select(ref.watch(localDatabaseProvider).purchaseOrders)
                  .watch(),
              builder: (context, snapshot) {
                final orders = (snapshot.data ?? const <PurchaseOrder>[])
                    .where((order) => order.status != 'received')
                    .where((order) {
                      if (_query.isEmpty) return true;
                      final supplier = suppliersById[order.supplierId];
                      return supplier != null &&
                          [
                            accountCodes[supplier.id] ?? '',
                            supplier.name,
                            supplier.contactName ?? '',
                            supplier.phone ?? '',
                            supplier.market ?? '',
                            supplier.address ?? '',
                          ].any(
                            (value) => value.toLowerCase().contains(_query),
                          );
                    })
                    .toList();
                if (orders.isEmpty) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      ur ? 'کھلے خریداری آرڈر نہیں' : 'No open purchase orders',
                    ),
                  );
                }
                return ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final order in orders)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: const Icon(Icons.inventory),
                          label: Text(
                            '${order.number} · ${ur ? 'وصول کریں' : 'Receive goods'}',
                          ),
                          onPressed: () => _newReceipt(
                            context,
                            suppliers.value ?? const [],
                            products.value ?? const [],
                            order: order,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: StreamBuilder<List<PurchaseReceipt>>(
              stream: ref
                  .watch(localDatabaseProvider)
                  .select(ref.watch(localDatabaseProvider).purchaseReceipts)
                  .watch(),
              builder: (context, snapshot) {
                final receipts = (snapshot.data ?? const <PurchaseReceipt>[])
                    .where((receipt) {
                      if (_query.isEmpty) return true;
                      final supplier = suppliersById[receipt.supplierId];
                      if (supplier == null) return false;
                      return [
                        accountCodes[supplier.id] ?? '',
                        supplier.name,
                        supplier.contactName ?? '',
                        supplier.phone ?? '',
                        supplier.market ?? '',
                        supplier.address ?? '',
                      ].any((value) => value.toLowerCase().contains(_query));
                    })
                    .toList();
                if (receipts.isEmpty) {
                  return Center(
                    child: Text(
                      ur
                          ? 'ابھی کوئی خریداری محفوظ نہیں'
                          : 'No purchases recorded yet',
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: receipts.length,
                  itemBuilder: (context, index) {
                    final receipt = receipts[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long),
                        title: Text(
                          '${receipt.invoiceNumber} · ${accountCodes[receipt.supplierId] ?? ''} ${suppliersById[receipt.supplierId]?.name ?? ''}',
                        ),
                        subtitle: Text(
                          [
                            '${ur ? 'کل' : 'Total'}: ${_money(receipt.totalPaisa, ur)}',
                            if (receipt.dueDate != null)
                              '${ur ? 'آخری تاریخ' : 'Due'}: ${_date(receipt.dueDate!.toLocal())}',
                            ur ? 'اس آلے میں محفوظ' : 'Saved on this device',
                          ].join(' · '),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_date(receipt.receivedAt)),
                            IconButton(
                              tooltip: ur ? 'واپس کریں' : 'Undo receipt',
                              icon: const Icon(Icons.undo),
                              onPressed: () => _undoReceipt(context, receipt),
                            ),
                            IconButton(
                              tooltip: ur
                                  ? 'واپسی درج کریں'
                                  : 'Purchase return',
                              icon: const Icon(
                                Icons.assignment_return_outlined,
                              ),
                              onPressed: () => _returnReceipt(
                                context,
                                receipt,
                                products.value ?? const [],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _undoReceipt(
    BuildContext context,
    PurchaseReceipt receipt,
  ) async {
    try {
      final profile = await ref.read(activeBusinessProfileProvider.future);
      if (!context.mounted) return;
      if (profile == null) {
        throw StateError('No active business profile found.');
      }
      final authorized = await AppLockService.authorize(
        context,
        repository: ref.read(businessProfileRepositoryProvider),
        profile: profile,
        isUrdu: ur,
      );
      if (!authorized || !context.mounted) return;
      await ref
          .read(purchaseRepositoryProvider)
          .reverseReceipt(
            receipt.id,
            reason: 'Immediate undo',
            idempotencyKey: 'receipt-undo-${receipt.id}',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ur ? 'خریداری واپس کر دی گئی۔' : 'Purchase receipt reversed.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _newOrder(
    BuildContext context,
    List<Supplier> suppliers,
    List<ProductRecord> products,
  ) async {
    if (suppliers.isEmpty || products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ur
                ? 'پہلے سپلائر اور مصنوعات شامل کریں'
                : 'Add a supplier and product first',
          ),
        ),
      );
      return;
    }
    final supplierCodes = accountCodesById(
      suppliers.map((supplier) => supplier.id),
      prefix: 'S',
    );
    final quantity = TextEditingController(text: '1');
    final rate = TextEditingController(
      text: _rupees(products.first.product.purchasePricePaisa),
    );
    Supplier? supplier = suppliers.first;
    ProductRecord? product = products.first;
    var selectedUnit = product.product.baseUnit;
    var selectedFactor = quantityScale;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(ur ? 'خریداری کا آرڈر' : 'Purchase order'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Supplier>(
                  initialValue: supplier,
                  decoration: InputDecoration(
                    labelText: ur ? 'سپلائر' : 'Supplier',
                  ),
                  items: suppliers
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text('${supplierCodes[s.id]} · ${s.name}'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDialogState(() => supplier = v),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<ProductRecord>(
                  initialValue: product,
                  decoration: InputDecoration(
                    labelText: ur ? 'مصنوعہ' : 'Product',
                  ),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SmartProductIcon(
                                name: p.product.name,
                                category: p.product.category,
                                iconName: p.product.iconName,
                                size: 30,
                              ),
                              const SizedBox(width: 8),
                              Text(p.product.name),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDialogState(() {
                    product = v;
                    if (v != null) {
                      selectedUnit = v.product.baseUnit;
                      selectedFactor = quantityScale;
                      rate.text = _rupees(v.product.purchasePricePaisa);
                    }
                  }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('order-unit-$selectedUnit'),
                  initialValue: selectedUnit,
                  decoration: InputDecoration(labelText: ur ? 'اکائی' : 'Unit'),
                  items: product == null
                      ? const []
                      : _unitOptions(product!)
                            .map(
                              (unit) => DropdownMenuItem(
                                value: unit.name,
                                child: Text(unit.name),
                              ),
                            )
                            .toList(),
                  onChanged: (value) => setDialogState(() {
                    selectedUnit = value ?? selectedUnit;
                    selectedFactor = _unitOptions(
                      product!,
                    ).firstWhere((unit) => unit.name == selectedUnit).factor;
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: ur ? 'آرڈر مقدار' : 'Ordered quantity',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: ur
                        ? 'متوقع فی اکائی قیمت (روپے)'
                        : 'Expected unit rate (PKR)',
                  ),
                ),
                Text(
                  ur
                      ? 'آرڈر اسٹاک میں اضافہ نہیں کرتا'
                      : 'An order does not increase stock.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(ur ? 'منسوخ' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(ur ? 'آرڈر محفوظ کریں' : 'Save order'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || supplier == null || product == null) return;
    try {
      final quantityMicros = parseScaled(quantity.text, scaleDigits: 6);
      final ratePaisa = parseScaled(rate.text, scaleDigits: 2);
      if (quantityMicros == null || ratePaisa == null) {
        throw const PurchaseValidationException(
          'Enter a valid quantity and rate.',
        );
      }
      await ref
          .read(purchaseRepositoryProvider)
          .createOrder(
            PurchaseOrderDraft(
              supplierId: supplier!.id,
              lines: [
                PurchaseLineDraft(
                  productId: product!.product.id,
                  unitName: selectedUnit,
                  unitFactorMicros: selectedFactor,
                  quantityMicros: quantityMicros,
                  ratePaisa: ratePaisa,
                ),
              ],
            ),
          );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _newReceipt(
    BuildContext context,
    List<Supplier> suppliers,
    List<ProductRecord> products, {
    PurchaseOrder? order,
  }) async {
    if (suppliers.isEmpty || products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ur
                ? 'پہلے سپلائر اور مصنوعات شامل کریں'
                : 'Add a supplier and product first',
          ),
        ),
      );
      return;
    }
    final orderItems = order == null
        ? <PurchaseOrderItem>[]
        : (await (ref
                      .read(localDatabaseProvider)
                      .select(
                        ref.read(localDatabaseProvider).purchaseOrderItems,
                      )
                    ..where((item) => item.orderId.equals(order.id)))
                  .get())
              .where(
                (item) => item.receivedQuantityMicros < item.quantityMicros,
              )
              .toList();
    if (!context.mounted) return;
    if (order != null && orderItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ur
                ? 'آرڈر مکمل موصول ہوچکا ہے'
                : 'This order is already fully received',
          ),
        ),
      );
      return;
    }
    final supplierCodes = accountCodesById(
      suppliers.map((supplier) => supplier.id),
      prefix: 'S',
    );
    final candidateProducts = order == null
        ? products
        : products
              .where(
                (product) => orderItems.any(
                  (item) => item.productId == product.product.id,
                ),
              )
              .toList();
    if (candidateProducts.isEmpty) return;
    Supplier? supplier = order == null
        ? suppliers.first
        : suppliers.firstWhere((s) => s.id == order.supplierId);
    final invoice = TextEditingController(
      text: 'PUR-${DateTime.now().millisecondsSinceEpoch}',
    );
    final purchaseSearch = TextEditingController();
    var purchaseQuery = '';
    final freight = TextEditingController(text: '0');
    final cash = TextEditingController(text: '0');
    final discount = TextEditingController(text: '0');
    DateTime? dueDate;
    final cart =
        <
          ({
            ProductRecord product,
            String unitName,
            int unitFactorMicros,
            int quantityMicros,
            int ratePaisa,
            PurchaseOrderItem? orderItem,
          })
        >[
          for (final item in orderItems)
            (
              product: candidateProducts.firstWhere(
                (p) => p.product.id == item.productId,
              ),
              unitName: item.unitName,
              unitFactorMicros: item.unitFactorMicros,
              quantityMicros: item.quantityMicros - item.receivedQuantityMicros,
              ratePaisa: item.ratePaisa,
              orderItem: item,
            ),
        ];
    int cartTotalPaisa() => cart.fold<int>(
      0,
      (sum, line) =>
          sum +
          ((line.quantityMicros * line.ratePaisa + quantityScale ~/ 2) ~/
              quantityScale),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final query = purchaseQuery.trim().toLowerCase();
          final visibleProducts = query.isEmpty
              ? candidateProducts
              : candidateProducts
                    .where(
                      (record) => [
                        record.product.name,
                        record.product.sku,
                        record.product.category ?? '',
                      ].any((v) => v.toLowerCase().contains(query)),
                    )
                    .toList();
          final freightPaisa = parseScaled(freight.text, scaleDigits: 2) ?? 0;
          final discountPaisa = parseScaled(discount.text, scaleDigits: 2) ?? 0;
          final cashPaisa = parseScaled(cash.text, scaleDigits: 2) ?? 0;
          final grandPaisa = cartTotalPaisa() - discountPaisa + freightPaisa;
          final remainingPaisa = grandPaisa - cashPaisa;
          void tapAdd(ProductRecord record) {
            setDialogState(() {
              final index = cart.indexWhere(
                (line) => line.product.product.id == record.product.id,
              );
              if (index >= 0) {
                final old = cart[index];
                cart[index] = (
                  product: old.product,
                  unitName: old.unitName,
                  unitFactorMicros: old.unitFactorMicros,
                  quantityMicros: old.quantityMicros + quantityScale,
                  ratePaisa: old.ratePaisa,
                  orderItem: old.orderItem,
                );
                return;
              }
              if (order != null) {
                final orderItem = orderItems
                    .where((i) => i.productId == record.product.id)
                    .firstOrNull;
                if (orderItem == null) return;
                cart.add((
                  product: record,
                  unitName: orderItem.unitName,
                  unitFactorMicros: orderItem.unitFactorMicros,
                  quantityMicros: quantityScale,
                  ratePaisa: orderItem.ratePaisa,
                  orderItem: orderItem,
                ));
              } else {
                cart.add((
                  product: record,
                  unitName: record.product.baseUnit,
                  unitFactorMicros: quantityScale,
                  quantityMicros: quantityScale,
                  ratePaisa: record.product.purchasePricePaisa,
                  orderItem: null,
                ));
              }
            });
          }

          void stepLine(int index, int delta) {
            setDialogState(() {
              final old = cart[index];
              final newQty = old.quantityMicros + delta * quantityScale;
              if (newQty <= 0) {
                cart.removeAt(index);
              } else {
                cart[index] = (
                  product: old.product,
                  unitName: old.unitName,
                  unitFactorMicros: old.unitFactorMicros,
                  quantityMicros: newQty,
                  ratePaisa: old.ratePaisa,
                  orderItem: old.orderItem,
                );
              }
            });
          }

          return AlertDialog(
            title: Text(
              ur ? 'خریداری درج کریں' : 'Purchase Entry / خریداری درج کریں',
            ),
            content: SizedBox(
              width: 640,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<Supplier>(
                      initialValue: supplier,
                      decoration: InputDecoration(
                        labelText: ur ? 'سپلائر' : 'Supplier',
                      ),
                      items: suppliers
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text('${supplierCodes[s.id]} · ${s.name}'),
                            ),
                          )
                          .toList(),
                      onChanged: order == null
                          ? (value) => setDialogState(() => supplier = value)
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: invoice,
                      decoration: InputDecoration(
                        labelText: ur ? 'انوائس نمبر' : 'Invoice number',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: purchaseSearch,
                      decoration: InputDecoration(
                        labelText: ur
                            ? 'آئٹم تلاش کریں'
                            : 'Search item / آئٹم تلاش کریں',
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (value) =>
                          setDialogState(() => purchaseQuery = value),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      ur ? 'آئٹم شامل کریں' : 'Add Item / آئٹم شامل کریں',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (visibleProducts.isEmpty)
                      Text(ur ? 'آئٹم نہیں ملا' : 'No items found')
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final record in visibleProducts)
                            SizedBox(
                              width: 168,
                              child: Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => tapAdd(record),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SmartProductIcon(
                                          name: record.product.name,
                                          category: record.product.category,
                                          iconName: record.product.iconName,
                                          size: 36,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          record.product.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${_money(record.product.purchasePricePaisa, ur)} · ${record.product.baseUnit}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    Text(
                      ur ? 'ٹوکری' : 'Cart / ٹوکری',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (cart.isEmpty)
                      Text(
                        ur
                            ? 'اوپر آئٹم پر ٹیپ کریں'
                            : 'Tap an item above to add it',
                      ),
                    for (var i = 0; i < cart.length; i++)
                      ListTile(
                        dense: true,
                        title: Text(cart[i].product.product.name),
                        subtitle: Text(
                          '${cart[i].unitName} · ${_money(cart[i].ratePaisa, ur)} × ${cart[i].quantityMicros ~/ quantityScale} = ${_money(((cart[i].quantityMicros * cart[i].ratePaisa + quantityScale ~/ 2) ~/ quantityScale), ur)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '-',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => stepLine(i, -1),
                            ),
                            Text('${cart[i].quantityMicros ~/ quantityScale}'),
                            IconButton(
                              tooltip: '+',
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () => stepLine(i, 1),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: freight,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: ur
                            ? 'کرایہ / لوڈنگ (روپے)'
                            : 'Freight / کرایہ (Rs.)',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: discount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: ur
                            ? 'رعایت (روپے)'
                            : 'Discount / رعایت (Rs.)',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: cash,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: ur
                            ? 'ابھی ادا شدہ رقم (روپے)'
                            : 'Paid Now / ابھی ادا شدہ رقم (Rs.)',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${ur ? 'کل خریداری' : 'Purchase Total'}: ${_money(grandPaisa < 0 ? 0 : grandPaisa, ur)}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '${ur ? 'باقی ادائیگی' : 'Remaining to Pay / باقی ادائیگی'}: ${_money(remainingPaisa, ur)}',
                              style: TextStyle(
                                color: remainingPaisa > 0
                                    ? const Color(0xffb71c1c)
                                    : null,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    PaymentDueDatePicker(
                      isUrdu: ur,
                      onChanged: (value) => dueDate = value,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      ur
                          ? 'صرف موصولہ مال اسٹاک میں شامل ہوگا'
                          : 'Only goods received are added to stock.',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(ur ? 'منسوخ' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(
                  ur
                      ? 'خریداری محفوظ کریں'
                      : 'Save Purchase / خریداری محفوظ کریں',
                ),
              ),
            ],
          );
        },
      ),
    );
    if (saved != true || supplier == null || !mounted) {
      return;
    }
    if (cart.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ur ? 'کم از کم ایک آئٹم شامل کریں' : 'Add at least one item',
          ),
        ),
      );
      return;
    }
    try {
      final freightPaisa = parseScaled(freight.text, scaleDigits: 2);
      final cashPaisa = parseScaled(cash.text, scaleDigits: 2);
      final discountPaisa = parseScaled(discount.text, scaleDigits: 2);
      if (freightPaisa == null ||
          cashPaisa == null ||
          discountPaisa == null ||
          freightPaisa < 0 ||
          cashPaisa < 0 ||
          discountPaisa < 0) {
        throw const PurchaseValidationException(
          'Enter valid freight, discount and paid amounts.',
        );
      }
      for (final line in cart) {
        final orderItem = line.orderItem;
        if (orderItem != null) {
          final remaining =
              orderItem.quantityMicros - orderItem.receivedQuantityMicros;
          if (line.quantityMicros > remaining) {
            throw const PurchaseValidationException(
              'Received quantity is more than the ordered quantity.',
            );
          }
        }
      }
      final receiptId = await ref
          .read(purchaseRepositoryProvider)
          .postReceipt(
            PurchaseReceiptDraft(
              supplierId: supplier!.id,
              invoiceNumber: invoice.text.trim().isEmpty
                  ? 'PUR-${DateTime.now().millisecondsSinceEpoch}'
                  : invoice.text.trim(),
              orderId: order?.id,
              lines: [
                for (final line in cart)
                  PurchaseLineDraft(
                    productId: line.product.product.id,
                    unitName: line.unitName,
                    unitFactorMicros: line.unitFactorMicros,
                    quantityMicros: line.quantityMicros,
                    ratePaisa: line.ratePaisa,
                  ),
              ],
              freightPaisa: freightPaisa,
              discountPaisa: discountPaisa,
              cashPaidPaisa: cashPaisa,
              dueDate: dueDate,
            ),
            idempotencyKey: 'ui-${DateTime.now().microsecondsSinceEpoch}',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ur ? 'خریداری محفوظ ہو گئی۔' : 'Purchase posted.'),
            action: SnackBarAction(
              label: ur ? 'واپس کریں' : 'Undo',
              onPressed: () async {
                final receipt =
                    await (ref
                            .read(localDatabaseProvider)
                            .select(
                              ref.read(localDatabaseProvider).purchaseReceipts,
                            )
                          ..where((row) => row.id.equals(receiptId)))
                        .getSingleOrNull();
                if (receipt != null && context.mounted) {
                  await _undoReceipt(context, receipt);
                }
              },
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _returnReceipt(
    BuildContext context,
    PurchaseReceipt receipt,
    List<ProductRecord> products,
  ) async {
    final db = ref.read(localDatabaseProvider);
    final items = await (db.select(
      db.purchaseReceiptItems,
    )..where((item) => item.receiptId.equals(receipt.id))).get();
    if (items.isEmpty || !context.mounted) return;
    PurchaseReceiptItem? item = items.first;
    final quantity = TextEditingController();
    final reason = TextEditingController();
    var cashRefund =
        receipt.cashPaidPaisa > 0 &&
        receipt.totalPaisa == receipt.cashPaidPaisa;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(ur ? 'خریداری واپسی' : 'Purchase return'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<PurchaseReceiptItem>(
                initialValue: item,
                decoration: InputDecoration(
                  labelText: ur ? 'مصنوعہ' : 'Product',
                ),
                items: items.map((row) {
                  final product = products
                      .where(
                        (candidate) => candidate.product.id == row.productId,
                      )
                      .firstOrNull;
                  final name = product?.product.name ?? row.productId;
                  return DropdownMenuItem(
                    value: row,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SmartProductIcon(
                          name: name,
                          category: product?.product.category,
                          iconName: product?.product.iconName,
                          size: 30,
                        ),
                        const SizedBox(width: 8),
                        Text('$name · ${row.unitName}'),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (value) => setDialogState(() => item = value),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: quantity,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: ur ? 'واپسی مقدار' : 'Return quantity (base unit)',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reason,
                decoration: InputDecoration(
                  labelText: ur ? 'وجہ لازمی' : 'Reason (required)',
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                value: cashRefund,
                onChanged: (value) => setDialogState(() => cashRefund = value),
                title: Text(ur ? 'نقد رقم واپس ملی' : 'Cash refund received'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(ur ? 'منسوخ' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(ur ? 'واپسی محفوظ کریں' : 'Post return'),
            ),
          ],
        ),
      ),
    );
    if (result != true || item == null || !context.mounted) return;
    final quantityMicros = parseScaled(quantity.text, scaleDigits: 6);
    if (quantityMicros == null || quantityMicros <= 0) return;
    try {
      final profile = await ref.read(activeBusinessProfileProvider.future);
      if (!context.mounted) return;
      if (profile == null) {
        throw StateError('No active business profile found.');
      }
      final authorized = await AppLockService.authorize(
        context,
        repository: ref.read(businessProfileRepositoryProvider),
        profile: profile,
        isUrdu: ur,
      );
      if (!authorized || !context.mounted) return;
      await ref
          .read(purchaseRepositoryProvider)
          .postPurchaseReturn(
            receiptId: receipt.id,
            lines: [
              (productId: item!.productId, quantityMicros: quantityMicros),
            ],
            reason: reason.text,
            idempotencyKey:
                'return-ui-${DateTime.now().microsecondsSinceEpoch}',
            cashRefund: cashRefund,
          );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}

class InventoryPage extends ConsumerWidget {
  const InventoryPage({required this.isUrdu, super.key});
  final bool isUrdu;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inventory = ref.watch(inventorySummaryProvider);
    return inventory.when(
      data: (items) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.isEmpty ? 1 : items.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isUrdu ? 'موجودہ دستیاب سامان' : 'Current local stock',
                    ),
                    if (items.isEmpty) ...[
                      const SizedBox(height: 16),
                      Text(isUrdu ? 'کوئی اسٹاک نہیں' : 'No stock recorded'),
                    ],
                  ],
                ),
              ),
            );
          }
          final row = items[index - 1];
          final isOut = !row.product.isService && row.quantityMicros <= 0;
          final isLow =
              !row.product.isService &&
              !isOut &&
              row.quantityMicros <= row.product.minimumStockMicros;
          return Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isOut || isLow
                    ? const Color(0xffc62828)
                    : Theme.of(context).colorScheme.outlineVariant,
                width: isOut || isLow ? 1.8 : 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SmartProductIcon(
                        name: row.product.name,
                        category: row.product.category,
                        iconName: row.product.iconName,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.product.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '${isUrdu ? 'مقدار' : 'Quantity'}: ${_quantity(row.quantityMicros)} ${row.product.baseUnit}  ·  ${isUrdu ? 'مالیت' : 'Value'}: ${_money(row.valuePaisa, isUrdu)}',
                            ),
                            if (!row.product.isService) ...[
                              const SizedBox(height: 16),
                              Text(
                                '${isUrdu ? 'آج کی فروخت' : 'Sold Today'}: ${_quantity(row.soldTodayMicros)} ${row.product.baseUnit}  ·  ${isUrdu ? 'باقی اسٹاک' : 'Remaining Stock / باقی اسٹاک'}: ${_quantity(row.quantityMicros)} ${row.product.baseUnit}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: isOut || isLow
                                      ? const Color(0xffc62828)
                                      : null,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (isOut || isLow)
                        Chip(
                          avatar: const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                          ),
                          label: Text(
                            isOut
                                ? (isUrdu ? 'ختم اسٹاک' : 'OUT OF STOCK / ختم')
                                : (isUrdu
                                      ? 'ختم ہونے والا'
                                      : 'LOW STOCK / ختم ہونے والا'),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (!row.product.isService && row.product.isActive)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => showQuickRestock(
                              context,
                              ref,
                              row.product,
                              row.quantityMicros,
                              isUrdu,
                            ),
                            icon: const Icon(Icons.add),
                            label: Text(
                              isUrdu
                                  ? 'نیا مال شامل کریں +'
                                  : '+ Restock / نیا مال شامل کریں',
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: isUrdu
                            ? 'اسٹاک گنتی درست کریں'
                            : 'Reconcile stock',
                        icon: const Icon(Icons.tune),
                        onPressed: () => _reconcile(context, ref, row),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) =>
          Center(child: Text(AppStrings.of(context).errorMessage(error))),
    );
  }

  Future<void> _reconcile(
    BuildContext context,
    WidgetRef ref,
    InventoryBalance row,
  ) async {
    final counted = TextEditingController(text: _quantity(row.quantityMicros));
    final reason = TextEditingController();
    final unitCost = TextEditingController(
      text: row.product.purchasePricePaisa.toString(),
    );
    var damaged = false;
    final result =
        await showDialog<({int? quantity, String reason, bool damaged})>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(
                isUrdu ? 'اسٹاک کی گنتی' : 'Physical stock reconciliation',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: counted,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: isUrdu
                          ? 'حقیقی مقدار'
                          : 'Counted quantity (${row.product.baseUnit})',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: reason,
                    decoration: InputDecoration(
                      labelText: isUrdu ? 'وجہ لازمی' : 'Reason (required)',
                    ),
                  ),
                  if (row.quantityMicros == 0)
                    TextField(
                      controller: unitCost,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: isUrdu
                            ? 'فی اکائی لاگت (پیسہ)'
                            : 'Unit cost in paisa (for opening stock)',
                      ),
                    ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    value: damaged,
                    onChanged: (v) =>
                        setDialogState(() => damaged = v ?? false),
                    title: Text(isUrdu ? 'خراب مال' : 'Damaged stock'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, (
                    quantity: parseScaled(counted.text, scaleDigits: 6),
                    reason: reason.text,
                    damaged: damaged,
                  )),
                  child: Text(isUrdu ? 'محفوظ کریں' : 'Reconcile'),
                ),
              ],
            ),
          ),
        );
    if (result?.quantity == null) return;
    try {
      final delta = result!.quantity! - row.quantityMicros;
      await ref
          .read(purchaseRepositoryProvider)
          .adjustStock(
            productId: row.product.id,
            quantityDeltaMicros: delta,
            reason: result.reason,
            damaged: result.damaged,
            unitCostPaisa: int.tryParse(unitCost.text),
            idempotencyKey:
                'stock-count-${DateTime.now().microsecondsSinceEpoch}',
          );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}

class StockAndProductsPage extends StatelessWidget {
  const StockAndProductsPage({
    required this.isUrdu,
    this.lowStockOnly = false,
    super.key,
  });
  final bool isUrdu;
  final bool lowStockOnly;
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: 1,
    child: Column(
      children: [
        TabBar(
          tabs: [
            Tab(text: isUrdu ? 'اسٹاک' : 'Stock'),
            Tab(text: isUrdu ? 'مصنوعات' : 'Products'),
            Tab(text: isUrdu ? 'خریداری' : 'Purchases'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              InventoryPage(isUrdu: isUrdu),
              ProductsPage(isUrdu: isUrdu, lowStockOnly: lowStockOnly),
              PurchasesPage(isUrdu: isUrdu),
            ],
          ),
        ),
      ],
    ),
  );
}

String _money(int paisa, [bool isUrdu = false]) =>
    '${isUrdu ? 'روپے' : 'PKR'} ${(paisa ~/ 100)}.${(paisa % 100).abs().toString().padLeft(2, '0')}';
String _rupees(int paisa) =>
    '${paisa ~/ 100}.${(paisa % 100).abs().toString().padLeft(2, '0')}';
String _quantity(int micros) =>
    '${micros ~/ 1000000}.${(micros % 1000000).abs().toString().padLeft(6, '0')}';
String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

List<({String name, int factor})> _unitOptions(ProductRecord product) => [
  (name: product.product.baseUnit, factor: quantityScale),
  for (final unit in product.units)
    (name: unit.name, factor: unit.baseUnitsMicros),
];
