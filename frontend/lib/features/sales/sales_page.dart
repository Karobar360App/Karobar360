import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:printing/printing.dart';

import '../../core/localization/app_strings.dart';
import '../../core/database/local_database.dart';
import '../../core/database/database_providers.dart';
import '../../core/security/access_mode.dart';
import '../account_codes.dart';
import '../audit/owner_audit.dart';
import '../customers/customer_repository.dart';
import '../products/product_repository.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/smart_product_icon.dart';
import '../../shared/widgets/payment_due_date_picker.dart';
import '../../shared/widgets/quick_amount_chips.dart';
import '../../shared/widgets/pdf_actions.dart';
import '../../shared/widgets/udhaar_contact_actions.dart';
import '../settings/business_profile_repository.dart';
import 'invoice_pdf_service.dart';
import 'sales_repository.dart';
import 'visual_pos_counter.dart';

/// Which entry form the sales page opens from the sidebar.
enum SaleEntryMode { cash, credit }

class SalesPage extends ConsumerStatefulWidget {
  const SalesPage({
    required this.isUrdu,
    this.initialMode = SaleEntryMode.cash,
    this.startQuickSale = false,
    this.onQuickSaleLaunchHandled,
    super.key,
  });
  final bool isUrdu;
  final SaleEntryMode initialMode;
  final bool startQuickSale;
  final VoidCallback? onQuickSaleLaunchHandled;

  @override
  ConsumerState<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends ConsumerState<SalesPage> {
  final _search = TextEditingController();
  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  void initState() {
    super.initState();
    if (widget.startQuickSale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onQuickSaleLaunchHandled?.call();
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isCash = widget.initialMode == SaleEntryMode.cash;
    // The cash counter is a full split-screen POS: no modal, no empty form.
    if (isCash) return VisualPosCounter(isUrdu: isUrdu);
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: PageHeader(
              title: isCash
                  ? t('Visual POS Counter', 'بصری پی او ایس کاؤنٹر')
                  : t('Credit Ledger', 'ادھار اور کھاتہ'),
              subtitle: isCash
                  ? t(
                      'Make a cash bill and print the receipt in one go.',
                      'نقد بل بنائیں اور رسید فوراً پرنٹ کریں۔',
                    )
                  : t(
                      'Record a credit sale in the Credit Ledger.',
                      'گاہک کے کھاتے میں ادھار فروخت درج کریں۔',
                    ),
              action: FilledButton.icon(
                onPressed: () => _newOrder(context, ref),
                icon: const Icon(Icons.add),
                label: Text(t('+ New Credit Sale', '+ نئی ادھار فروخت')),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: t(
                  'Search account code, name, phone or city',
                  'اکاؤنٹ کوڈ، نام، فون یا شہر تلاش کریں',
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sectionTitle(
                    context,
                    t('Sales orders & deliveries', 'سیلز آرڈر اور ڈلیوری'),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _search,
                    builder: (context, value, _) => _OrdersList(
                      isUrdu: isUrdu,
                      query: value.text.trim().toLowerCase(),
                      embedded: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _sectionTitle(
                    context,
                    t('Invoices & returns', 'انوائس اور واپسی'),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _search,
                    builder: (context, value, _) => _InvoicesList(
                      isUrdu: isUrdu,
                      query: value.text.trim().toLowerCase(),
                      embedded: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _newOrder(BuildContext context, WidgetRef ref) async {
    try {
      final customers = await ref.read(customersProvider.future);
      final products = await ref.read(productsProvider.future);
      if (!context.mounted) return;
      final result = await showDialog<_PosResult>(
        context: context,
        builder: (_) => _OrderForm(
          isUrdu: isUrdu,
          customers: customers.where((c) => c.isActive).toList(),
          products: products.where((p) => p.product.isActive).toList(),
          repository: ref.read(salesRepositoryProvider),
          initialCustomerId: null,
          quickCash: false,
        ),
      );
      if (result == null || !context.mounted) return;
      final repository = ref.read(salesRepositoryProvider);
      final orderId = await repository.createOrder(
        result.draft,
        idempotencyKey: 'sales-order-${DateTime.now().microsecondsSinceEpoch}',
      );
      if (!result.postDelivery || !context.mounted) return;
      final orderItems = await repository.orderItems(orderId);
      await repository.postDelivery(
        DeliveryDraft(
          orderId: orderId,
          quantitiesByOrderItem: {
            for (final item in orderItems) item.id: item.quantityMicros,
          },
          cashReceivedPaisa: result.cashReceivedPaisa,
          dueDate: result.dueDate,
          notes: 'Udhaar sale',
        ),
        idempotencyKey:
            'udhaar-delivery-${DateTime.now().microsecondsSinceEpoch}',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('Credit sale saved', 'ادھار فروخت محفوظ ہو گئی')),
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
}

class CustomerSalesHistory extends ConsumerWidget {
  const CustomerSalesHistory({
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.isUrdu,
    this.accountCode = '',
    super.key,
  });
  final String customerId;
  final String customerName;
  final String? customerPhone;
  final bool isUrdu;
  final String accountCode;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoices = ref.watch(salesInvoicesProvider);
    final orders = ref.watch(salesOrdersProvider);
    final ledger = ref.watch(customerSalesLedgerProvider(customerId));
    final repo = ref.watch(salesRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<int>(
          future: repo.outstandingFor(customerId),
          builder: (context, snapshot) => Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(t('Customer ledger balance', 'باقی ادھار')),
                trailing: Text(_money(snapshot.data ?? 0, isUrdu)),
              ),
              if ((snapshot.data ?? 0) > 0)
                FutureBuilder<({DateTime? dueDate, String businessName})>(
                  future: _customerReminderDetails(repo),
                  builder: (context, details) {
                    if (!details.hasData) {
                      return const LinearProgressIndicator();
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: UdhaarContactActions(
                            name: customerName,
                            phone: customerPhone,
                            balancePaisa: snapshot.data!,
                            dueDate: details.data!.dueDate,
                            businessName: details.data!.businessName,
                            isUrdu: isUrdu,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => printCustomerKhataStatement(
                            context,
                            ref,
                            customerId: customerId,
                            customerName: customerName,
                            customerPhone: customerPhone,
                            accountCode: accountCode.isEmpty
                                ? customerId
                                : accountCode,
                            isUrdu: isUrdu,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: Text(
                            t(
                              'Print / share khata statement',
                              'کھاتہ گوشوارہ پرنٹ / شیئر کریں',
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
        FutureBuilder<int>(
          future: repo.advanceFor(customerId),
          builder: (context, snapshot) => ListTile(
            leading: const Icon(Icons.payments_outlined),
            title: Text(t('Customer advance / credit', 'گاہک کی پیشگی رقم')),
            trailing: Text(_money(snapshot.data ?? 0, isUrdu)),
          ),
        ),
        Text(
          t('Orders and invoices', 'آرڈر اور بل'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        orders.when(
          data: (all) => Column(
            children: [
              for (final order in all.where((o) => o.customerId == customerId))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.shopping_cart_outlined),
                  title: Text(order.number),
                  subtitle: Text(
                    '${_orderStatus(order.status, isUrdu)} · ${_date(order.orderedAt)}',
                  ),
                ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(AppStrings.of(context).errorMessage(error)),
        ),
        invoices.when(
          data: (all) => Column(
            children: [
              for (final invoice in all.where(
                (i) => i.customerId == customerId,
              ))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(invoice.number),
                  subtitle: Text(
                    [
                      _money(invoice.totalPaisa, isUrdu),
                      _date(invoice.invoicedAt),
                      if (invoice.dueDate != null)
                        '${t('Due', 'آخری تاریخ')}: ${_date(invoice.dueDate!.toLocal())}',
                    ].join(' · '),
                  ),
                ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(AppStrings.of(context).errorMessage(error)),
        ),
        Text(
          t('Collections and advance activity', 'وصولی اور پیشگی کی تفصیل'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        ledger.when(
          data: (rows) => Column(
            children: [
              for (final entry in rows)
                ListTile(
                  dense: true,
                  title: Text(_salesLedgerTitle(entry.sourceType, isUrdu)),
                  subtitle: Text(
                    '${entry.sourceId} · ${_date(entry.occurredAt)}',
                  ),
                  trailing: Text(
                    _money(
                      entry.receivableDeltaPaisa == 0
                          ? entry.advanceDeltaPaisa
                          : entry.receivableDeltaPaisa,
                      isUrdu,
                    ),
                  ),
                ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(AppStrings.of(context).errorMessage(error)),
        ),
      ],
    );
  }

  Future<({DateTime? dueDate, String businessName})> _customerReminderDetails(
    SalesRepository repository,
  ) async {
    final invoices =
        await (repository.db.select(repository.db.salesInvoices)
              ..where((row) => row.customerId.equals(customerId))
              ..where((row) => row.dueDate.isNotNull()))
            .get();
    final profile = await repository.db
        .select(repository.db.localBusinessProfile)
        .getSingleOrNull();
    final dueDates =
        invoices.map((row) => row.dueDate).whereType<DateTime>().toList()
          ..sort();
    return (dueDate: dueDates.firstOrNull, businessName: profile?.name ?? '');
  }
}

class _OrdersList extends ConsumerWidget {
  const _OrdersList({
    required this.isUrdu,
    required this.query,
    this.embedded = false,
  });
  final bool isUrdu;
  final String query;
  final bool embedded;
  String t(String en, String ur) => isUrdu ? ur : en;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customers = ref.watch(customersProvider).value ?? const <Customer>[];
    final customersById = {for (final c in customers) c.id: c};
    final codes = accountCodesById(
      customers.map((customer) => customer.id),
      prefix: 'C',
    );
    return ref
        .watch(salesOrdersProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              Center(child: Text(AppStrings.of(context).errorMessage(e))),
          data: (orders) => ListView(
            shrinkWrap: embedded,
            physics: embedded ? const NeverScrollableScrollPhysics() : null,
            padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(24),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(
                    t(
                      'Orders do not affect stock or revenue. Posting delivery creates the invoice.',
                      'آرڈر سے ذخیرے یا آمدن میں تبدیلی نہیں ہوتی؛ ترسیل درج کرنے پر بل بنتا ہے۔',
                    ),
                  ),
                ),
              ),
              for (final order in orders.where((order) {
                if (query.isEmpty) return true;
                final customer = customersById[order.customerId];
                return customer != null &&
                    [
                      codes[customer.id]!,
                      customer.shopName,
                      customer.contactName ?? '',
                      customer.phone ?? '',
                      customer.market ?? '',
                      customer.address ?? '',
                    ].any((value) => value.toLowerCase().contains(query));
              }))
                FutureBuilder<Customer?>(
                  future: ref
                      .read(salesRepositoryProvider)
                      .customer(order.customerId),
                  builder: (context, snapshot) => Card(
                    child: ListTile(
                      title: Text(
                        '${order.number} · ${codes[order.customerId] ?? ''} ${snapshot.data?.shopName ?? t('Shop', 'دکان')}',
                      ),
                      subtitle: Text(
                        '${_orderStatus(order.status, isUrdu)} · ${_date(order.orderedAt)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: t(
                              'Print / Share VIP Bill',
                              'وی آئی پی بل پرنٹ / شیئر کریں',
                            ),
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () => _printOrder(context, ref, order),
                          ),
                          if (order.status != 'delivered' &&
                              order.status != 'cancelled')
                            PopupMenuButton<String>(
                              tooltip: t('Order actions', 'آرڈر کے کام'),
                              onSelected: (action) {
                                if (action == 'deliver') {
                                  _deliver(context, ref, order, isUrdu);
                                } else if (action == 'confirm') {
                                  _confirm(context, ref, order);
                                } else if (action == 'cancel') {
                                  _cancel(context, ref, order, isUrdu);
                                }
                              },
                              itemBuilder: (_) => [
                                if (order.status == 'draft')
                                  PopupMenuItem(
                                    value: 'confirm',
                                    child: Text(
                                      t('Confirm order', 'آرڈر کی تصدیق کریں'),
                                    ),
                                  ),
                                if (order.status != 'draft')
                                  PopupMenuItem(
                                    value: 'deliver',
                                    child: Text(
                                      t('Post delivery', 'ڈلیوری پوسٹ کریں'),
                                    ),
                                  ),
                                PopupMenuItem(
                                  value: 'cancel',
                                  child: Text(
                                    t('Cancel order', 'آرڈر منسوخ کریں'),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (orders.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Text(
                      t('No sales orders yet.', 'ابھی کوئی سیلز آرڈر نہیں۔'),
                    ),
                  ),
                ),
            ],
          ),
        );
  }

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    SalesOrder order,
  ) async {
    try {
      await ref
          .read(salesRepositoryProvider)
          .confirmOrder(
            order.id,
            idempotencyKey:
                'confirm-order-${DateTime.now().microsecondsSinceEpoch}',
          );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    SalesOrder order,
    bool urdu,
  ) async {
    final reason = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(urdu ? 'آرڈر منسوخ کریں' : 'Cancel order'),
        content: TextField(
          controller: reason,
          decoration: InputDecoration(
            labelText: urdu ? 'منسوخی کی وجہ' : 'Reason (required)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(urdu ? 'واپس' : 'Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, reason.text),
            child: Text(urdu ? 'منسوخ کریں' : 'Cancel order'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (value == null) return;
    try {
      await ref
          .read(salesRepositoryProvider)
          .cancelOrder(
            order.id,
            reason: value,
            idempotencyKey:
                'cancel-order-${DateTime.now().microsecondsSinceEpoch}',
          );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }

  Future<void> _deliver(
    BuildContext context,
    WidgetRef ref,
    SalesOrder order,
    bool urdu,
  ) async {
    final repo = ref.read(salesRepositoryProvider);
    final items = await repo.orderItems(order.id);
    final products = await ref.read(productsProvider.future);
    if (!context.mounted) return;
    final available = items
        .where((i) => i.deliveredQuantityMicros < i.quantityMicros)
        .toList();
    final qtyControllers = [
      for (var i = 0; i < available.length; i++) TextEditingController(),
    ];
    final cash = TextEditingController();
    final deliveryPerson = TextEditingController();
    DateTime? dueDate;
    final form = await showDialog<DeliveryDraft>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          urdu ? 'جزوی / مکمل ڈلیوری' : 'Post partial or full delivery',
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < available.length; i++)
                  Builder(
                    builder: (_) {
                      final item = available[i];
                      final name =
                          products
                              .where((p) => p.product.id == item.productId)
                              .firstOrNull
                              ?.product
                              .name ??
                          item.productId;
                      final remain =
                          item.quantityMicros - item.deliveredQuantityMicros;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: qtyControllers[i],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  '$name · ${item.unitName} (${urdu ? 'باقی' : 'remaining'} ${_qty(remain)})',
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: cash,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: urdu ? 'وصول شدہ رقم (روپے)' : 'Cash Received',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: deliveryPerson,
                  decoration: InputDecoration(
                    labelText: urdu ? 'ڈلیوری کرنے والا' : 'Delivery person',
                  ),
                ),
                const SizedBox(height: 16),
                PaymentDueDatePicker(
                  isUrdu: urdu,
                  onChanged: (value) => dueDate = value,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(urdu ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final quantities = <String, int>{};
              for (var i = 0; i < available.length; i++) {
                final q = _scaled(qtyControllers[i].text, 6);
                if (q != null && q > 0) quantities[available[i].id] = q;
              }
              Navigator.pop(
                dialogContext,
                DeliveryDraft(
                  orderId: order.id,
                  quantitiesByOrderItem: quantities,
                  cashReceivedPaisa: _scaled(cash.text, 2) ?? 0,
                  deliveryPerson: deliveryPerson.text,
                  dueDate: dueDate,
                ),
              );
            },
            child: Text(urdu ? 'ڈلیوری پوسٹ' : 'Post delivery'),
          ),
        ],
      ),
    );
    for (final c in [...qtyControllers, cash, deliveryPerson]) {
      c.dispose();
    }
    if (form == null) return;
    try {
      final deliveryId = await repo.postDelivery(
        form,
        idempotencyKey: 'delivery-${DateTime.now().microsecondsSinceEpoch}',
      );
      final invoice =
          await (ref
                  .read(localDatabaseProvider)
                  .select(ref.read(localDatabaseProvider).salesInvoices)
                ..where((row) => row.deliveryId.equals(deliveryId)))
              .getSingleOrNull();
      if (invoice == null) {
        throw StateError('The posted invoice could not be found.');
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(urdu ? 'انوائس محفوظ ہو گئی۔' : 'Invoice posted.'),
            action: SnackBarAction(
              label: urdu ? 'واپس کریں' : 'Undo',
              onPressed: () =>
                  _undoPostedInvoice(context, ref, invoice.id, urdu),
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
}

class _InvoicesList extends ConsumerStatefulWidget {
  const _InvoicesList({
    required this.isUrdu,
    required this.query,
    this.embedded = false,
  });
  final bool isUrdu;
  final String query;
  final bool embedded;
  @override
  ConsumerState<_InvoicesList> createState() => _InvoicesListState();
}

class _InvoicesListState extends ConsumerState<_InvoicesList> {
  static const _pageStep = 50;
  int _limit = _pageStep;

  bool get isUrdu => widget.isUrdu;
  bool get embedded => widget.embedded;
  String get query => widget.query;

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider).value ?? const <Customer>[];
    final customersById = {for (final c in customers) c.id: c};
    final codes = accountCodesById(
      customers.map((customer) => customer.id),
      prefix: 'C',
    );
    final reversedInvoices =
        ref.watch(reversedSalesInvoiceIdsProvider).value ?? const <String>{};
    return ref
        .watch(salesInvoicesPageProvider(_limit))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              Center(child: Text(AppStrings.of(context).errorMessage(e))),
          data: (invoices) => ListView(
            shrinkWrap: embedded,
            physics: embedded ? const NeverScrollableScrollPhysics() : null,
            padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(24),
            children: [
              for (final invoice in invoices.where((invoice) {
                if (query.isEmpty) return true;
                final customer = customersById[invoice.customerId];
                return customer != null &&
                    [
                      codes[customer.id]!,
                      customer.shopName,
                      customer.contactName ?? '',
                      customer.phone ?? '',
                      customer.market ?? '',
                      customer.address ?? '',
                    ].any((value) => value.toLowerCase().contains(query));
              }))
                FutureBuilder<Customer?>(
                  future: ref
                      .read(salesRepositoryProvider)
                      .customer(invoice.customerId),
                  builder: (context, snapshot) => Card(
                    child: ListTile(
                      title: Text(
                        '${invoice.number} · ${codes[invoice.customerId] ?? ''} ${snapshot.data?.shopName ?? invoice.customerId}',
                      ),
                      subtitle: Text(
                        [
                          _money(invoice.totalPaisa, isUrdu),
                          _date(invoice.invoicedAt),
                          if (reversedInvoices.contains(invoice.id))
                            (isUrdu ? 'واپس کیا گیا' : 'Reversed'),
                          if (invoice.dueDate != null)
                            '${isUrdu ? 'آخری تاریخ' : 'Due'}: ${_date(invoice.dueDate!.toLocal())}',
                          isUrdu ? 'اس آلے میں محفوظ' : 'Saved on this device',
                        ].join(' · '),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: isUrdu
                                ? 'وی آئی پی بل پرنٹ / شیئر کریں'
                                : 'Print / Share VIP Bill',
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () =>
                                printSalesInvoice(context, ref, invoice),
                          ),
                          if (!ref.watch(cashierModeProvider))
                            IconButton(
                              tooltip: isUrdu
                                  ? 'انوائس کی فوری درستگی'
                                  : 'Quick Edit Invoice',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _quickEditInvoice(
                                context,
                                ref,
                                invoice,
                                isUrdu,
                              ),
                            ),
                          PopupMenuButton<String>(
                            onSelected: (choice) {
                              if (choice == 'payment') {
                                _payment(context, ref, invoice, isUrdu);
                              } else if (choice == 'return') {
                                _return(context, ref, invoice, isUrdu);
                              } else if (choice == 'undo') {
                                _undoPostedInvoice(
                                  context,
                                  ref,
                                  invoice.id,
                                  isUrdu,
                                );
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'payment',
                                child: Text(
                                  isUrdu ? 'وصولی درج کریں' : 'Record payment',
                                ),
                              ),
                              if (!ref.watch(cashierModeProvider))
                                PopupMenuItem(
                                  value: 'return',
                                  child: Text(
                                    isUrdu
                                        ? 'واپسی / تبدیلی'
                                        : 'Return / Exchange',
                                  ),
                                ),
                              if (!ref.watch(cashierModeProvider) &&
                                  !reversedInvoices.contains(invoice.id))
                                PopupMenuItem(
                                  value: 'undo',
                                  child: Text(
                                    isUrdu
                                        ? 'انوائس واپس کریں'
                                        : 'Undo invoice',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (invoices.length >= _limit)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _limit += _pageStep),
                      icon: const Icon(Icons.expand_more),
                      label: Text(
                        isUrdu ? 'مزید بل دکھائیں' : 'Load 50 more invoices',
                      ),
                    ),
                  ),
                ),
              if (invoices.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Text(
                      isUrdu ? 'ابھی کوئی انوائس نہیں۔' : 'No invoices yet.',
                    ),
                  ),
                ),
            ],
          ),
        );
  }

  Future<void> _payment(
    BuildContext context,
    WidgetRef ref,
    SalesInvoice invoice,
    bool urdu,
  ) async {
    final amount = TextEditingController();
    final value = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(urdu ? 'کسٹمر وصولی' : 'Customer payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: amount,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => Navigator.pop(c, _scaled(amount.text, 2)),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: urdu ? 'رقم (روپے)' : 'Amount',
              ),
            ),
            const SizedBox(height: 8),
            QuickAmountChips(
              controller: amount,
              language: urdu ? 'ur' : 'en',
              exactPaisa: invoice.totalPaisa > 0 ? invoice.totalPaisa : null,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(urdu ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, _scaled(amount.text, 2)),
            child: Text(urdu ? 'محفوظ' : 'Save'),
          ),
        ],
      ),
    );
    amount.dispose();
    if (value == null || value <= 0) return;
    try {
      final paymentId = await ref
          .read(salesRepositoryProvider)
          .recordPayment(
            customerId: invoice.customerId,
            amountPaisa: value,
            idempotencyKey: 'payment-${DateTime.now().microsecondsSinceEpoch}',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(urdu ? 'وصولی محفوظ ہو گئی۔' : 'Payment posted.'),
            action: SnackBarAction(
              label: urdu ? 'واپس کریں' : 'Undo',
              onPressed: () => _undoPayment(context, ref, paymentId, urdu),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(e))),
        );
      }
    }
  }

  Future<void> _quickEditInvoice(
    BuildContext context,
    WidgetRef ref,
    SalesInvoice invoice,
    bool urdu,
  ) async {
    final amount = TextEditingController(
      text: _money(invoice.cashReceivedPaisa),
    );
    final reason = TextEditingController(
      text: urdu ? 'فوری درستگی' : 'Quick edit',
    );
    final value = await showDialog<({int cashReceivedPaisa, String reason})>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(urdu ? 'انوائس کی فوری درستگی' : 'Quick Edit Invoice'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: urdu ? 'وصول شدہ رقم (روپے)' : 'Cash Received',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reason,
                decoration: InputDecoration(labelText: urdu ? 'وجہ' : 'Reason'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(urdu ? 'منسوخ' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = _parseMoney(amount.text);
              if (parsed == null || parsed < 0) return;
              Navigator.pop(c, (
                cashReceivedPaisa: parsed,
                reason: reason.text,
              ));
            },
            child: Text(urdu ? 'محفوظ کریں' : 'Save'),
          ),
        ],
      ),
    );
    amount.dispose();
    reason.dispose();
    if (value == null || !context.mounted) return;
    try {
      final profile = await ref.read(activeBusinessProfileProvider.future);
      if (!context.mounted) return;
      if (profile == null) {
        throw StateError('No active business profile found.');
      }
      final secret = await ref
          .read(businessProfileRepositoryProvider)
          .ensureDeviceSigningSecret(profile.id);
      await ref
          .read(salesRepositoryProvider)
          .quickEditInvoice(
            invoiceId: invoice.id,
            cashReceivedPaisa: value.cashReceivedPaisa,
            reason: value.reason,
            deviceSigningSecret: secret,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              urdu
                  ? 'انوائس میں درستگی محفوظ ہو گئی اور خفیہ مہر لگا دی گئی۔'
                  : 'Invoice edit saved and silently re-sealed.',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(e))),
        );
      }
    }
  }

  Future<void> _return(
    BuildContext context,
    WidgetRef ref,
    SalesInvoice invoice,
    bool urdu,
  ) async {
    final repo = ref.read(salesRepositoryProvider);
    final items = await repo.invoiceItems(invoice.id);
    final products = await ref.read(productsProvider.future);
    if (!context.mounted) return;
    final quantities = [
      for (var i = 0; i < items.length; i++) TextEditingController(),
    ];
    final reason = TextEditingController();
    var accepted = true;
    var refund = false;
    final result =
        await showDialog<
          ({
            List<SalesReturnLineDraft> lines,
            String reason,
            bool accepted,
            bool refund,
          })
        >(
          context: context,
          builder: (c) => StatefulBuilder(
            builder: (context, set) => AlertDialog(
              title: Text(urdu ? 'انوائس سے واپسی' : 'Return against invoice'),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        TextField(
                          controller: quantities[i],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                '${products.where((p) => p.product.id == items[i].productId).firstOrNull?.product.name ?? items[i].productId} · ${items[i].unitName}',
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        controller: reason,
                        decoration: InputDecoration(
                          labelText: urdu ? 'واپسی کی وجہ' : 'Return reason',
                        ),
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        value: accepted,
                        onChanged: (v) => set(() => accepted = v),
                        title: Text(
                          urdu
                              ? 'مال جسمانی طور پر وصول ہوا'
                              : 'Goods physically accepted',
                        ),
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        value: refund,
                        onChanged: (v) => set(() => refund = v),
                        title: Text(
                          urdu
                              ? 'نقد واپس کریں'
                              : 'Refund cash (otherwise shop credit)',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(urdu ? 'منسوخ' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, (
                    lines: [
                      for (var i = 0; i < items.length; i++)
                        if ((_scaled(quantities[i].text, 6) ?? 0) > 0)
                          SalesReturnLineDraft(
                            invoiceItemId: items[i].id,
                            quantityMicros: _scaled(quantities[i].text, 6)!,
                          ),
                    ],
                    reason: reason.text,
                    accepted: accepted,
                    refund: refund,
                  )),
                  child: Text(urdu ? 'واپسی پوسٹ' : 'Post return'),
                ),
              ],
            ),
          ),
        );
    for (final c in quantities) {
      c.dispose();
    }
    reason.dispose();
    if (result == null) return;
    try {
      await repo.postReturn(
        invoiceId: invoice.id,
        lines: result.lines,
        reason: result.reason,
        goodsAccepted: result.accepted,
        cashRefund: result.refund,
        idempotencyKey: 'return-${DateTime.now().microsecondsSinceEpoch}',
      );
      await logOwnerActivity(
        ref,
        action: 'return',
        entityType: 'sales_invoice',
        entityId: invoice.id,
        detail:
            '${result.refund ? 'Cash refund' : 'Khata credit'} return on '
            '${invoice.number}'
            '${ref.read(cashierModeProvider) ? ' in cashier mode' : ''}',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              urdu
                  ? 'واپسی درج ہو گئی۔ اسٹاک واپس اور کھاتہ کریڈٹ ہو گیا۔'
                  : 'Return posted. Stock restored and account credited.',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(e))),
        );
      }
    }
  }

  Future<void> _undoPayment(
    BuildContext context,
    WidgetRef ref,
    String paymentId,
    bool urdu,
  ) async {
    try {
      await ref
          .read(salesRepositoryProvider)
          .reversePayment(
            paymentId,
            reason: 'Immediate undo',
            idempotencyKey: 'payment-undo-$paymentId',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(urdu ? 'وصولی واپس کر دی گئی۔' : 'Payment reversed.'),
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
}

Future<void> _undoPostedInvoice(
  BuildContext context,
  WidgetRef ref,
  String invoiceId,
  bool urdu,
) async {
  try {
    await ref
        .read(salesRepositoryProvider)
        .reverseInvoice(
          invoiceId,
          reason: 'Immediate undo',
          idempotencyKey: 'invoice-undo-$invoiceId',
        );
    await logOwnerActivity(
      ref,
      action: 'void',
      entityType: 'sales_invoice',
      entityId: invoiceId,
      detail:
          'Invoice reversed (void) from All Bills'
          '${ref.read(cashierModeProvider) ? ' in cashier mode' : ''}',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(urdu ? 'انوائس واپس کر دی گئی۔' : 'Invoice reversed.'),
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

typedef _PosResult = ({
  SalesOrderDraft draft,
  String walkInName,
  String walkInPhone,
  int cashReceivedPaisa,
  DateTime? dueDate,
  bool postDelivery,
});

class _OrderForm extends ConsumerStatefulWidget {
  const _OrderForm({
    required this.isUrdu,
    required this.customers,
    required this.products,
    required this.repository,
    this.initialCustomerId,
    this.quickCash = false,
  });
  final bool isUrdu;
  final List<Customer> customers;
  final List<ProductRecord> products;
  final SalesRepository repository;
  final String? initialCustomerId;
  final bool quickCash;
  @override
  ConsumerState<_OrderForm> createState() => _OrderFormState();
}

class _OrderFormState extends ConsumerState<_OrderForm> {
  String? customerId;
  String _customerQuery = '';
  String _productQuery = '';
  final _customerSearch = TextEditingController();
  final _productSearch = TextEditingController();
  Timer? _searchDebounce;
  final discount = TextEditingController(text: '0');
  final cashReceived = TextEditingController(text: '0');
  final walkInName = TextEditingController();
  final walkInPhone = TextEditingController();
  final lines = <SalesLineDraft>[];
  DateTime? dueDate;
  bool _cashTouched = false;

  String t(String en, String ur) => widget.isUrdu ? ur : en;

  String? get _effectiveCustomerId =>
      widget.quickCash ? widget.initialCustomerId : customerId;

  int get _subtotalPaisa {
    var sum = 0;
    for (final line in lines) {
      final rate = line.ratePaisa ?? 0;
      sum +=
          ((line.quantityMicros * rate + quantityScale ~/ 2) ~/ quantityScale) -
          line.discountPaisa;
    }
    return sum;
  }

  int get _discountPaisa => _scaled(discount.text, 2) ?? 0;

  int get _grandPaisa {
    final grand = _subtotalPaisa - _discountPaisa;
    return grand < 0 ? 0 : grand;
  }

  String _plainRs(int paisa) =>
      '${paisa ~/ 100}.${(paisa % 100).abs().toString().padLeft(2, '0')}';

  void _syncCash() {
    if (widget.quickCash && !_cashTouched) {
      cashReceived.text = _plainRs(_grandPaisa);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void initState() {
    super.initState();
    customerId = widget.initialCustomerId;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _customerSearch.dispose();
    _productSearch.dispose();
    discount.dispose();
    cashReceived.dispose();
    walkInName.dispose();
    walkInPhone.dispose();
    super.dispose();
  }

  Future<void> _tapProduct(ProductRecord record) async {
    final effectiveCustomerId = _effectiveCustomerId;
    if (effectiveCustomerId == null) {
      _message(t('Select a customer first', 'پہلے گاہک منتخب کریں'));
      return;
    }
    final product = record.product;
    try {
      final quote = await CustomerRepository(widget.repository.db).resolvePrice(
        customerId: effectiveCustomerId,
        productId: product.id,
        unitName: product.baseUnit,
      );
      if (!mounted) return;
      setState(() {
        final index = lines.indexWhere(
          (line) =>
              line.productId == product.id && line.unitName == product.baseUnit,
        );
        if (index >= 0) {
          final old = lines[index];
          lines[index] = SalesLineDraft(
            productId: old.productId,
            unitName: old.unitName,
            unitFactorMicros: old.unitFactorMicros,
            quantityMicros: old.quantityMicros + quantityScale,
            ratePaisa: old.ratePaisa,
            discountPaisa: old.discountPaisa,
            customTag: old.customTag,
            customFields: old.customFields,
          );
        } else {
          lines.add(
            SalesLineDraft(
              productId: product.id,
              unitName: product.baseUnit,
              unitFactorMicros: quantityScale,
              quantityMicros: quantityScale,
              ratePaisa: quote.pricePaisa,
              customTag: product.customTag ?? '',
              customFields: _decodeCustomFields(product.customFieldsJson),
            ),
          );
        }
        _syncCash();
      });
      if (quote.isBelowMinimum && mounted) {
        _message(
          t(
            'Warning: rate is below the minimum price.',
            'تنبیہ: قیمت کم از کم قیمت سے کم ہے۔',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _message(AppStrings.of(context).errorMessage(error));
      }
    }
  }

  void _stepLine(int index, int delta) {
    setState(() {
      final old = lines[index];
      final newQty = old.quantityMicros + delta * quantityScale;
      if (newQty <= 0) {
        lines.removeAt(index);
      } else {
        lines[index] = SalesLineDraft(
          productId: old.productId,
          unitName: old.unitName,
          unitFactorMicros: old.unitFactorMicros,
          quantityMicros: newQty,
          ratePaisa: old.ratePaisa,
          discountPaisa: old.discountPaisa,
          customTag: old.customTag,
          customFields: old.customFields,
        );
      }
      _syncCash();
    });
  }

  void _submit({required bool asDraft}) {
    final effectiveCustomerId = _effectiveCustomerId;
    if (effectiveCustomerId == null) {
      _message(t('Select a customer first', 'پہلے گاہک منتخب کریں'));
      return;
    }
    if (lines.isEmpty) {
      _message(t('Add at least one item', 'کم از کم ایک آئٹم شامل کریں'));
      return;
    }
    if (discount.text.trim().isNotEmpty && _scaled(discount.text, 2) == null) {
      _message(t('Enter a valid discount', 'درست رعایت درج کریں'));
      return;
    }
    if (_discountPaisa > _subtotalPaisa) {
      _message(t('Discount is more than total', 'رعایت کل رقم سے زیادہ ہے'));
      return;
    }
    var cashPaisa = 0;
    if (!asDraft) {
      final parsed = _scaled(cashReceived.text, 2);
      if (parsed == null || parsed < 0) {
        _message(t('Enter Cash Received', 'وصول شدہ رقم درج کریں'));
        return;
      }
      if (parsed > _grandPaisa) {
        _message(
          t('Cash Received is more than Grand Total', 'رقم کل رقم سے زیادہ ہے'),
        );
        return;
      }
      cashPaisa = parsed;
    }
    Navigator.pop(context, (
      draft: SalesOrderDraft(
        customerId: effectiveCustomerId,
        lines: List<SalesLineDraft>.from(lines),
        discountPaisa: _discountPaisa,
        advancePaisa: 0,
        isDraft: asDraft,
      ),
      walkInName: walkInName.text.trim(),
      walkInPhone: walkInPhone.text.trim(),
      cashReceivedPaisa: cashPaisa,
      dueDate: asDraft ? null : dueDate,
      postDelivery: !asDraft,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final customerCodes = accountCodesById(
      widget.customers.map((customer) => customer.id),
      prefix: 'C',
    );
    final customerQuery = _customerQuery.trim().toLowerCase();
    final filteredCustomers = customerQuery.isEmpty
        ? widget.customers
        : widget.customers
              .where(
                (customer) => [
                  customerCodes[customer.id] ?? '',
                  customer.shopName,
                  customer.contactName ?? '',
                  customer.phone ?? '',
                  customer.market ?? '',
                ].any((value) => value.toLowerCase().contains(customerQuery)),
              )
              .toList();
    final selectedCustomer = widget.customers
        .where((customer) => customer.id == customerId)
        .firstOrNull;
    final productQuery = _productQuery.trim().toLowerCase();
    final filteredProducts = productQuery.isEmpty
        ? widget.products
        : widget.products
              .where(
                (record) => [
                  record.product.name,
                  record.product.sku,
                  record.product.barcode ?? '',
                  record.product.category ?? '',
                ].any((value) => value.toLowerCase().contains(productQuery)),
              )
              .toList();
    return AlertDialog(
      title: Text(
        widget.quickCash
            ? t('Quick Cash Bill', 'نقد بل')
            : t('Udhaar Sale', 'ادھار فروخت'),
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.quickCash) ...[
                ExpansionTile(
                  title: Text(
                    t('Walk-in customer · optional', 'نقد گاہک · اختیاری'),
                  ),
                  subtitle: Text(t('Walk-in Cash Customer', 'نقد گاہک')),
                  children: [
                    TextField(
                      controller: walkInName,
                      decoration: InputDecoration(
                        labelText: t(
                          'Customer name · optional',
                          'گاہک کا نام · اختیاری',
                        ),
                        hintText: t('Walk-in Cash Customer', 'نقد گاہک'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: walkInPhone,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: t('Phone · optional', 'فون · اختیاری'),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
                const SizedBox(height: 16),
              ] else ...[
                TextField(
                  controller: _customerSearch,
                  decoration: InputDecoration(
                    labelText: t('Search customer', 'گاہک تلاش کریں'),
                    hintText: t(
                      'Account code C-1001, name or phone',
                      'اکاؤنٹ کوڈ C-1001، نام یا فون',
                    ),
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(
                      const Duration(milliseconds: 200),
                      () {
                        if (mounted) setState(() => _customerQuery = value);
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),
                if (selectedCustomer != null)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      '${customerCodes[selectedCustomer.id] ?? ''} · ${selectedCustomer.shopName}',
                    ),
                    subtitle: Text(selectedCustomer.phone ?? ''),
                    trailing: IconButton(
                      tooltip: t('Clear', 'صاف کریں'),
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() {
                        customerId = null;
                        lines.clear();
                        _syncCash();
                      }),
                    ),
                  ),
                if (_customerQuery.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 180,
                    child: filteredCustomers.isEmpty
                        ? Text(t('No customer found', 'گاہک نہیں ملا'))
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filteredCustomers.length,
                            itemBuilder: (context, index) {
                              final customer = filteredCustomers[index];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  '${customerCodes[customer.id] ?? ''} · ${customer.shopName}',
                                ),
                                subtitle: Text(
                                  [
                                    if (customer.phone != null &&
                                        customer.phone!.isNotEmpty)
                                      customer.phone!,
                                    if (customer.market != null &&
                                        customer.market!.isNotEmpty)
                                      customer.market!,
                                  ].join(' · '),
                                ),
                                onTap: () => setState(() {
                                  customerId = customer.id;
                                  _customerQuery = '';
                                  _customerSearch.clear();
                                  lines.clear();
                                  _syncCash();
                                }),
                              );
                            },
                          ),
                  ),
                ],
                const SizedBox(height: 16),
              ],
              Text(
                t('Add Item', 'آئٹم شامل کریں'),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _productSearch,
                decoration: InputDecoration(
                  labelText: t('Search item', 'آئٹم تلاش کریں'),
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (value) {
                  _searchDebounce?.cancel();
                  _searchDebounce = Timer(
                    const Duration(milliseconds: 200),
                    () {
                      if (mounted) setState(() => _productQuery = value);
                    },
                  );
                },
              ),
              const SizedBox(height: 16),
              if (filteredProducts.isEmpty)
                Text(t('No items found', 'آئٹم نہیں ملا'))
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final record in filteredProducts)
                      SizedBox(
                        width: 168,
                        child: Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _tapProduct(record),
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
                                    '${_money(record.product.sellingPricePaisa, widget.isUrdu)} · ${record.product.baseUnit}',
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
                t('Cart', 'ٹوکری'),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              if (lines.isEmpty)
                Text(t('Tap an item above to add it', 'اوپر آئٹم پر ٹیپ کریں')),
              for (var i = 0; i < lines.length; i++)
                ListTile(
                  dense: true,
                  leading: SmartProductIcon(
                    name:
                        widget.products
                            .where((p) => p.product.id == lines[i].productId)
                            .firstOrNull
                            ?.product
                            .name ??
                        '',
                    category: widget.products
                        .where((p) => p.product.id == lines[i].productId)
                        .firstOrNull
                        ?.product
                        .category,
                    iconName: widget.products
                        .where((p) => p.product.id == lines[i].productId)
                        .firstOrNull
                        ?.product
                        .iconName,
                    size: 34,
                  ),
                  title: Text(
                    widget.products
                            .where((p) => p.product.id == lines[i].productId)
                            .firstOrNull
                            ?.product
                            .name ??
                        lines[i].productId,
                  ),
                  subtitle: Text(
                    '${lines[i].unitName} · ${_money(lines[i].ratePaisa ?? 0, widget.isUrdu)} × ${lines[i].quantityMicros ~/ quantityScale} = ${_money(((lines[i].quantityMicros * (lines[i].ratePaisa ?? 0) + quantityScale ~/ 2) ~/ quantityScale) - lines[i].discountPaisa, widget.isUrdu)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '-',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => _stepLine(i, -1),
                      ),
                      Text('${lines[i].quantityMicros ~/ quantityScale}'),
                      IconButton(
                        tooltip: '+',
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => _stepLine(i, 1),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: discount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: t('Discount', 'رعایت')),
                onChanged: (_) => _syncCash(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: cashReceived,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: widget.quickCash
                      ? t('Cash Received', 'وصول شدہ رقم')
                      : t('Paid Now', 'ابھی ادا شدہ رقم'),
                ),
                onChanged: (_) => _cashTouched = true,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Consumer(
                  builder: (context, ref2, _) => QuickAmountChips(
                    controller: cashReceived,
                    language: widget.isUrdu ? 'ur' : 'en',
                    currencyCode: ref2
                        .watch(activeBusinessProfileProvider)
                        .value
                        ?.currencyCode,
                    exactPaisa: _grandPaisa > 0 ? _grandPaisa : null,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Totals listen to the two money fields, so each keystroke
              // repaints only this card and never the whole POS dialog.
              ListenableBuilder(
                listenable: Listenable.merge([discount, cashReceived]),
                builder: (context, _) {
                  final remaining =
                      _grandPaisa - (_scaled(cashReceived.text, 2) ?? 0);
                  return Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${t('Subtotal', 'ذیلی کل')}: ${_money(_subtotalPaisa, widget.isUrdu)}',
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '${t('Discount', 'رعایت')}: ${_money(_discountPaisa, widget.isUrdu)}',
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '${t('Grand Total', 'کل رقم')}: ${_money(_grandPaisa, widget.isUrdu)}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (!widget.quickCash) ...[
                            const SizedBox(height: 16),
                            Text(
                              '${t('Remaining Udhaar', 'باقی ادھار')}: ${_money(remaining, widget.isUrdu)}',
                              style: TextStyle(
                                color: remaining > 0
                                    ? const Color(0xffb71c1c)
                                    : null,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (!widget.quickCash) ...[
                const SizedBox(height: 16),
                PaymentDueDatePicker(
                  isUrdu: widget.isUrdu,
                  onChanged: (value) => dueDate = value,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancel', 'منسوخ')),
        ),
        if (!widget.quickCash)
          OutlinedButton(
            onPressed: () => _submit(asDraft: true),
            child: Text(t('Save draft', 'مسودہ محفوظ کریں')),
          ),
        FilledButton(
          onPressed: () => _submit(asDraft: false),
          child: Text(
            widget.quickCash
                ? t('Complete & Print Receipt', 'بل مکمل کریں')
                : t('Save Udhaar Sale', 'ادھار فروخت محفوظ کریں'),
          ),
        ),
      ],
    );
  }
}

Map<String, String> _decodeCustomFields(String json) {
  try {
    final decoded = jsonDecode(json);
    if (decoded is Map<String, dynamic>) {
      return {
        for (final entry in decoded.entries)
          if (entry.value is String) entry.key: entry.value as String,
      };
    }
  } on FormatException {
    return const {};
  }
  return const {};
}

int? _scaled(String value, int digits) {
  final s = value.trim();
  if (s.isEmpty) return null;
  final negative = s.startsWith('-');
  final normalized = negative ? s.substring(1) : s;
  final parts = normalized.split('.');
  if (parts.length > 2 ||
      parts.any((p) => p.isNotEmpty && int.tryParse(p) == null)) {
    return null;
  }
  final scale = digits == 2 ? 100 : quantityScale;
  final whole = int.tryParse(parts.first.isEmpty ? '0' : parts.first);
  if (whole == null) return null;
  final fraction = parts.length == 1 ? '' : parts[1];
  if (fraction.length > digits) return null;
  final valueInt =
      whole * scale +
      (fraction.isEmpty ? 0 : int.parse(fraction.padRight(digits, '0')));
  return negative ? -valueInt : valueInt;
}

String _money(int paisa, [bool isUrdu = false]) =>
    '${isUrdu ? 'روپے' : 'Rs.'} ${paisa ~/ 100}.${(paisa % 100).abs().toString().padLeft(2, '0')}';
String _orderStatus(String status, bool isUrdu) {
  if (!isUrdu) return status;
  return switch (status) {
    'draft' => 'مسودہ',
    'confirmed' => 'تصدیق شدہ',
    'partially_delivered' => 'جزوی ترسیل',
    'delivered' => 'ترسیل شدہ',
    'cancelled' => 'منسوخ',
    _ => 'زیرِ عمل',
  };
}

String _salesLedgerTitle(String source, bool isUrdu) {
  if (!isUrdu) return source.replaceAll('_', ' ');
  return switch (source) {
    'sales_invoice' => 'فروخت',
    'sales_delivery' => 'سامان کی ترسیل',
    'customer_payment' => 'گاہک سے وصولی',
    'customer_advance' => 'گاہک کی پیشگی رقم',
    'sales_return' => 'فروخت کی واپسی',
    _ => 'دیگر لین دین',
  };
}

String _qty(int micros) =>
    '${micros ~/ quantityScale}.${(micros % quantityScale).abs().toString().padLeft(6, '0')}';
String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

enum _InvoiceOutput { a4, thermal, share }

Future<void> printSalesInvoice(
  BuildContext context,
  WidgetRef ref,
  SalesInvoice invoice,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final strings = AppStrings.of(context);
  final isUrdu = strings.isUrdu;
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (profile == null) throw StateError('No active business profile found.');
    final repository = ref.read(salesRepositoryProvider);
    final customer = await repository.customer(invoice.customerId);
    if (customer == null) throw StateError('Invoice customer was not found.');
    final items = await repository.invoiceItems(invoice.id);
    final products = await ref.read(productsProvider.future);
    final productNames = {
      for (final product in products) product.product.id: product.product.name,
    };
    final lines = [
      for (final item in items)
        InvoicePdfLine(
          productName: productNames[item.productId] ?? item.productId,
          quantityMicros: item.quantityMicros,
          unitName: item.unitName,
          ratePaisa: item.ratePaisa,
          discountPaisa: item.discountPaisa,
          customTag: item.customTag,
          customFields: _decodeCustomFields(item.customFieldsJson),
          serialOrImei: item.serialOrImei,
        ),
    ];
    await _chooseInvoiceOutput(
      navigator,
      profile,
      InvoicePdfDocument(
        title: isUrdu ? 'انوائس' : 'VIP INVOICE',
        number: invoice.number,
        issuedAt: invoice.invoicedAt,
        customerName: customer.shopName,
        customerAccountCode: accountCodeForId(
          (await ref.read(customersProvider.future)).map((row) => row.id),
          customer.id,
          prefix: 'C',
        ),
        customerPhone: customer.phone,
        lines: lines,
        subtotalPaisa: invoice.subtotalPaisa,
        discountPaisa: invoice.discountPaisa,
        totalPaisa: invoice.totalPaisa,
        paidPaisa: await repository.paidForInvoice(invoice.id),
        previousBalancePaisa: await repository.balanceBeforeInvoice(
          invoice.customerId,
          invoice.invoicedAt,
        ),
        remainingReceivablePaisa: await repository.outstandingFor(
          invoice.customerId,
        ),
        isUrdu: isUrdu,
      ),
    );
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.errorMessage(error))),
      );
    }
  }
}

/// Official stamped khata statement: unpaid invoices, exact date and time and
/// the current remaining balance, with 1-tap Print / Share.
Future<void> printCustomerKhataStatement(
  BuildContext context,
  WidgetRef ref, {
  required String customerId,
  required String customerName,
  required String? customerPhone,
  required String accountCode,
  required bool isUrdu,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final strings = AppStrings.of(context);
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (profile == null) throw StateError('No active business profile found.');
    final repository = ref.read(salesRepositoryProvider);
    final invoices =
        await (repository.db.select(repository.db.salesInvoices)
              ..where((row) => row.customerId.equals(customerId))
              ..orderBy([(row) => OrderingTerm.desc(row.invoicedAt)])
              ..limit(200))
            .get();
    final unpaid =
        <({String invoiceNumber, int amountPaisa, DateTime? dueDate})>[];
    for (final invoice in invoices) {
      final paid = await repository.paidForInvoice(invoice.id);
      final remaining =
          invoice.totalPaisa -
          invoice.cashReceivedPaisa -
          invoice.advanceAppliedPaisa -
          paid;
      if (remaining <= 0) continue;
      unpaid.add((
        invoiceNumber: invoice.number,
        amountPaisa: remaining,
        dueDate: invoice.dueDate,
      ));
    }
    final total = await repository.outstandingFor(customerId);
    final bytes = await const InvoicePdfService()
        .generateActiveDuesStatementPdf(
          profile,
          customerName: customerName,
          accountCode: accountCode,
          phone: customerPhone,
          unpaidInvoices: unpaid,
          totalBalancePaisa: total,
          isUrdu: isUrdu,
        );
    if (!context.mounted) return;
    await printOrSharePdf(
      context,
      bytes: bytes,
      filename: 'khata-$accountCode.pdf',
      isUrdu: isUrdu,
    );
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.errorMessage(error))),
      );
    }
  }
}

Future<void> _printOrder(
  BuildContext context,
  WidgetRef ref,
  SalesOrder order,
) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final strings = AppStrings.of(context);
  final isUrdu = strings.isUrdu;
  try {
    final profile = await ref.read(activeBusinessProfileProvider.future);
    if (profile == null) throw StateError('No active business profile found.');
    final repository = ref.read(salesRepositoryProvider);
    final customer = await repository.customer(order.customerId);
    if (customer == null) throw StateError('Order customer was not found.');
    final items = await repository.orderItems(order.id);
    final products = await ref.read(productsProvider.future);
    final productNames = {
      for (final product in products) product.product.id: product.product.name,
    };
    final lines = [
      for (final item in items)
        InvoicePdfLine(
          productName: productNames[item.productId] ?? item.productId,
          quantityMicros: item.quantityMicros,
          unitName: item.unitName,
          ratePaisa: item.ratePaisa,
          discountPaisa: item.discountPaisa,
          customTag: item.customTag,
          customFields: _decodeCustomFields(item.customFieldsJson),
          serialOrImei: item.serialOrImei,
        ),
    ];
    final subtotal = lines.fold<int>(
      0,
      (sum, line) => sum + line.totalPaisa + line.discountPaisa,
    );
    final discount = lines.fold<int>(
      0,
      (sum, line) => sum + line.discountPaisa,
    );
    await _chooseInvoiceOutput(
      navigator,
      profile,
      InvoicePdfDocument(
        title: isUrdu ? 'آرڈر کی رسید' : 'ORDER RECEIPT / PROFORMA',
        number: order.number,
        issuedAt: order.orderedAt,
        customerName: customer.shopName,
        customerAccountCode: accountCodeForId(
          (await ref.read(customersProvider.future)).map((row) => row.id),
          customer.id,
          prefix: 'C',
        ),
        customerPhone: customer.phone,
        lines: lines,
        subtotalPaisa: subtotal,
        discountPaisa: discount,
        totalPaisa: subtotal - discount,
        paidPaisa: await repository.advanceForOrder(order.id),
        previousBalancePaisa: await repository.outstandingFor(order.customerId),
        remainingReceivablePaisa: await repository.outstandingFor(
          order.customerId,
        ),
        khataCurrentBillPaisa: 0,
        isInvoice: false,
        isUrdu: isUrdu,
      ),
    );
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.errorMessage(error))),
      );
    }
  }
}

Future<void> _chooseInvoiceOutput(
  NavigatorState navigator,
  LocalBusinessProfileData profile,
  InvoicePdfDocument invoice,
) async {
  if (!navigator.mounted) return;
  final isUrdu = Localizations.localeOf(navigator.context).languageCode == 'ur';
  final output = await showDialog<_InvoiceOutput>(
    context: navigator.context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(isUrdu ? 'بل پرنٹ یا شیئر کریں' : 'Print / Share VIP Bill'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, _InvoiceOutput.a4),
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(
              isUrdu ? 'اے فور مہر والا انوائس' : 'A4 Stamped Invoice',
            ),
            subtitle: Text(
              isUrdu ? 'مکمل بل، کیو آر اور مہر' : 'Full bill, QR and stamp',
            ),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, _InvoiceOutput.thermal),
          child: ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(
              isUrdu ? '۸۰ ملی میٹر تھرمل رسید' : '80 mm Thermal Shop Receipt',
            ),
            subtitle: Text(
              isUrdu
                  ? 'چھوٹی رسید، کیو آر اور مہر'
                  : 'Narrow receipt, QR and stamp',
            ),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, _InvoiceOutput.share),
          child: Text(isUrdu ? 'پی ڈی ایف شیئر کریں' : 'Share PDF'),
        ),
      ],
    ),
  );
  if (output == null) return;

  final thermal = output == _InvoiceOutput.thermal;
  final bytes = await const InvoicePdfService().generate(
    profile,
    invoice,
    thermal: thermal,
  );
  final filename = '${invoice.number}.pdf';
  if (output == _InvoiceOutput.share) {
    if (!await Printing.sharePdf(bytes: bytes, filename: filename)) {
      throw StateError('The PDF could not be shared.');
    }
  } else {
    if (!await Printing.layoutPdf(
      name: filename,
      onLayout: (_) async => bytes,
    )) {
      throw StateError('The PDF could not be sent to the printer.');
    }
  }
}

int? _parseMoney(String? input) {
  final value = input?.trim() ?? '';
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  return int.tryParse(parts.first)! * 100 +
      (parts.length > 1 ? int.tryParse(parts[1].padRight(2, '0')) ?? 0 : 0);
}
