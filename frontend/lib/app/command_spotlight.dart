import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/database/local_database.dart';
import '../core/security/access_mode.dart';
import '../core/theme/app_theme.dart';
import '../features/customers/customer_repository.dart';
import '../features/products/product_repository.dart';
import '../features/sales/pos_quick_add.dart';
import '../features/sales/sales_page.dart';
import '../features/sales/sales_repository.dart';

/// Instant global search. Works across customers, products, invoices and the
/// four most used quick actions.
Future<void> showCommandSpotlight(
  BuildContext context,
  WidgetRef ref, {
  required bool isUrdu,
  required VoidCallback onNewCashBill,
  required VoidCallback onNewUdhaar,
  required VoidCallback onRecordWasooli,
  required VoidCallback onGallaClosing,
  required VoidCallback onOpenCustomers,
}) {
  final rootContext = context;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _CommandSpotlight(
      isUrdu: isUrdu,
      onNewCashBill: () {
        Navigator.pop(dialogContext);
        onNewCashBill();
      },
      onNewUdhaar: () {
        Navigator.pop(dialogContext);
        onNewUdhaar();
      },
      onRecordWasooli: () {
        Navigator.pop(dialogContext);
        onRecordWasooli();
      },
      onGallaClosing: () {
        Navigator.pop(dialogContext);
        onGallaClosing();
      },
      onOpenCustomers: () {
        Navigator.pop(dialogContext);
        onOpenCustomers();
      },
      onAddProductToCart: (productId) {
        Navigator.pop(dialogContext);
        ref.read(posQuickAddProvider.notifier).request(productId);
        onNewCashBill();
      },
      onOpenInvoice: (invoice) {
        Navigator.pop(dialogContext);
        printSalesInvoice(rootContext, ref, invoice);
      },
    ),
  );
}

class _CommandSpotlight extends ConsumerStatefulWidget {
  const _CommandSpotlight({
    required this.isUrdu,
    required this.onNewCashBill,
    required this.onNewUdhaar,
    required this.onRecordWasooli,
    required this.onGallaClosing,
    required this.onOpenCustomers,
    required this.onAddProductToCart,
    required this.onOpenInvoice,
  });

  final bool isUrdu;
  final VoidCallback onNewCashBill;
  final VoidCallback onNewUdhaar;
  final VoidCallback onRecordWasooli;
  final VoidCallback onGallaClosing;
  final VoidCallback onOpenCustomers;
  final ValueChanged<String> onAddProductToCart;
  final ValueChanged<SalesInvoice> onOpenInvoice;

  @override
  ConsumerState<_CommandSpotlight> createState() => _CommandSpotlightState();
}

class _CommandSpotlightState extends ConsumerState<_CommandSpotlight> {
  final _controller = TextEditingController();

  bool get isUrdu => widget.isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _launch(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // A missing phone or contact app never blocks the spotlight.
    }
  }

  Future<void> _call(Customer customer) async {
    final phone = customer.phone?.trim() ?? '';
    if (phone.isEmpty) return;
    await _launch(Uri(scheme: 'tel', path: phone));
  }

  Future<void> _whatsapp(Customer customer) async {
    var number = (customer.phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (number.isEmpty) return;
    if (number.startsWith('00')) number = number.substring(2);
    if (number.startsWith('0')) number = '92${number.substring(1)}';
    if (number.length == 10 && number.startsWith('3')) number = '92$number';
    await _launch(Uri.https('wa.me', '/$number'));
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim().toLowerCase();
    final customers =
        ref.watch(customersProvider).value ?? const <Customer>[];
    final products =
        ref.watch(productsProvider).value ?? const <ProductRecord>[];
    final invoices =
        ref.watch(salesInvoicesPageProvider(100)).value ??
        const <SalesInvoice>[];
    final cashier = ref.watch(cashierModeProvider);
    final actions = <({String label, IconData icon, String hint, VoidCallback onTap})>[
      (
        label: t('New Cash Bill', 'نئی نقد بل'),
        icon: Icons.point_of_sale_outlined,
        hint: t('Open the POS counter', 'پی او ایس کاؤنٹر کھولیں'),
        onTap: widget.onNewCashBill,
      ),
      (
        label: t('New Udhaar Sale', 'نئی ادھار فروخت'),
        icon: Icons.request_quote_outlined,
        hint: t('Record khata credit', 'کھاتے میں ادھار'),
        onTap: widget.onNewUdhaar,
      ),
      (
        label: t('Record Wasooli', 'وصولی درج کریں'),
        icon: Icons.call_received,
        hint: t('Take a customer payment', 'گاہک سے رقم وصول کریں'),
        onTap: widget.onRecordWasooli,
      ),
      if (!cashier)
        (
          label: t('Nightly Galla Closing', 'روزانہ گلا بند'),
          icon: Icons.lock_clock_outlined,
          hint: t(
            'Cash drawer closing & PDF',
            'نقد دراز کا حساب اور پی ڈی ایف',
          ),
          onTap: widget.onGallaClosing,
        ),
    ];
    bool matches(String value) =>
        query.isEmpty || value.toLowerCase().contains(query);
    final visibleActions = actions
        .where((action) => matches(action.label))
        .toList();
    final visibleCustomers = customers
        .where((customer) => customer.isActive)
        .where((customer) => query.isEmpty
            ? true
            : [
                customer.shopName,
                customer.contactName ?? '',
                customer.phone ?? '',
                customer.market ?? '',
              ].any(matches))
        .take(6)
        .toList();
    final visibleProducts = products
        .where((record) => record.product.isActive)
        .where((record) => query.isEmpty
            ? true
            : [
                record.product.name,
                record.product.sku,
                record.product.barcode ?? '',
                record.product.category ?? '',
              ].any(matches))
        .take(6)
        .toList();
    final visibleInvoices = invoices
        .where((invoice) => query.isEmpty ? true : matches(invoice.number))
        .take(5)
        .toList();

    return Dialog(
      backgroundColor: AppTheme.slate,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t(
                    'Search customers, products, bills or an action…',
                    'گاہک، سامان، بل یا کام تلاش کریں…',
                  ),
                  suffixIcon: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'Ctrl K',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (visibleActions.isNotEmpty) ...[
                    _sectionLabel(t('Quick actions', 'فوری کام')),
                    for (final action in visibleActions)
                      ListTile(
                        leading: Icon(action.icon, color: AppTheme.emerald),
                        title: Text(action.label),
                        subtitle: Text(action.hint),
                        onTap: action.onTap,
                      ),
                  ],
                  if (visibleCustomers.isNotEmpty) ...[
                    _sectionLabel(t('Customers', 'گاہک')),
                    for (final customer in visibleCustomers)
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(customer.shopName),
                        subtitle: Text(
                          [
                            if (customer.phone?.trim().isNotEmpty ?? false)
                              customer.phone!.trim(),
                            if (customer.market?.trim().isNotEmpty ?? false)
                              customer.market!.trim(),
                          ].join(' · '),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: t('Call', 'کال'),
                              onPressed: () => _call(customer),
                              icon: const Icon(Icons.call_outlined, size: 20),
                            ),
                            IconButton(
                              tooltip: t('WhatsApp', 'واٹس ایپ'),
                              onPressed: () => _whatsapp(customer),
                              icon: const Icon(
                                Icons.chat_outlined,
                                size: 20,
                              ),
                            ),
                            TextButton(
                              onPressed: widget.onOpenCustomers,
                              child: Text(t('Khata', 'کھاتہ')),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (visibleProducts.isNotEmpty) ...[
                    _sectionLabel(t('Products', 'سامان')),
                    for (final record in visibleProducts)
                      ListTile(
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(record.product.name),
                        subtitle: Text(
                          '${record.product.sku} · '
                          '${t('Rs.', 'روپے')} '
                          '${(record.product.sellingPricePaisa / 100).toStringAsFixed(2)}',
                        ),
                        trailing: TextButton.icon(
                          onPressed: () =>
                              widget.onAddProductToCart(record.product.id),
                          icon: const Icon(Icons.add_shopping_cart, size: 18),
                          label: Text(t('Add to Cart', 'ٹوکری میں شامل')),
                        ),
                      ),
                  ],
                  if (visibleInvoices.isNotEmpty) ...[
                    _sectionLabel(t('Invoices', 'انوائس')),
                    for (final invoice in visibleInvoices)
                      ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(invoice.number),
                        subtitle: Text(
                          '${t('Rs.', 'روپے')} '
                          '${(invoice.totalPaisa / 100).toStringAsFixed(2)}',
                        ),
                        trailing: TextButton.icon(
                          onPressed: () => widget.onOpenInvoice(invoice),
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                          label: Text(t('Stamped PDF', 'مہر والی پی ڈی ایف')),
                        ),
                      ),
                  ],
                  if (visibleActions.isEmpty &&
                      visibleCustomers.isEmpty &&
                      visibleProducts.isEmpty &&
                      visibleInvoices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        t('Nothing matched.', 'کچھ نہیں ملا۔'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w700,
        color: Color(0xFF94A3B8),
      ),
    ),
  );
}
