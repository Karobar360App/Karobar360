import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/database/local_database.dart';
import '../../shared/widgets/empty_state.dart';
import '../products/product_repository.dart';
import '../sales/sales_page.dart';
import '../account_codes.dart';
import 'customer_repository.dart';

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({required this.isUrdu, super.key});
  final bool isUrdu;

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  final _search = TextEditingController();
  bool _inactive = false;
  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: Text(t('Add shop', 'دکان شامل کریں')),
      ),
      body: customers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text(AppStrings.of(context).errorMessage(error))),
        data: (all) {
          final query = _search.text.trim().toLowerCase();
          final accountCodes = accountCodesById(
            all.map((row) => row.id),
            prefix: 'C',
          );
          final visible = all.where((customer) {
            if (customer.isActive == _inactive) return false;
            return query.isEmpty ||
                customer.shopName.toLowerCase().contains(query) ||
                accountCodes[customer.id]!.toLowerCase().contains(query) ||
                (customer.contactName?.toLowerCase().contains(query) ??
                    false) ||
                (customer.phone?.toLowerCase().contains(query) ?? false) ||
                (customer.market?.toLowerCase().contains(query) ?? false) ||
                (customer.address?.toLowerCase().contains(query) ?? false);
          }).toList();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1020),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 84),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('Shops / Customers', 'دکانیں / گاہک'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: t(
                          'Search account ID, name, phone or city',
                          'اکاؤنٹ کوڈ، نام، فون یا شہر تلاش کریں',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(t('Active', 'فعال')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(t('Inactive', 'غیر فعال')),
                        ),
                      ],
                      selected: {_inactive},
                      onSelectionChanged: (selection) =>
                          setState(() => _inactive = selection.first),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: visible.isEmpty
                          ? EmptyState(
                              icon: Icons.storefront_outlined,
                              title: t('No shops found', 'کوئی دکان نہیں ملی'),
                              message: t(
                                'Add a real shop to start its profile and price list.',
                                'دکان کا پروفائل اور قیمتوں کی فہرست بنانے کے لیے اصل دکان شامل کریں۔',
                              ),
                            )
                          : ListView.separated(
                              itemCount: visible.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final customer = visible[index];
                                return Card(
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      child: Icon(Icons.storefront_outlined),
                                    ),
                                    title: Text(
                                      '${accountCodes[customer.id]} · ${customer.shopName}',
                                    ),
                                    subtitle: Text(
                                      [
                                        if ((customer.contactName ?? '')
                                            .isNotEmpty)
                                          customer.contactName!,
                                        if ((customer.phone ?? '').isNotEmpty)
                                          customer.phone!,
                                        if ((customer.market ?? '').isNotEmpty)
                                          customer.market!,
                                        if (customer.creditLimitPaisa != null)
                                          '${widget.isUrdu ? 'ادھار کی حد' : 'Credit limit'}: ${widget.isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(customer.creditLimitPaisa!, scaleDigits: 2)}',
                                      ].join(' · '),
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => CustomerProfilePage(
                                          customer: customer,
                                          accountCode:
                                              accountCodes[customer.id]!,
                                          isUrdu: widget.isUrdu,
                                          onEdit: () async {
                                            if (await _edit(
                                                  context,
                                                  customer,
                                                ) &&
                                                context.mounted) {
                                              Navigator.of(context).pop();
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<bool> _edit(BuildContext context, [Customer? customer]) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CustomerForm(customer: customer, isUrdu: widget.isUrdu),
    );
    if (saved == true && mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(t('Shop saved', 'دکان محفوظ ہوگئی'))),
      );
    }
    return saved == true;
  }
}

class CustomerProfilePage extends StatelessWidget {
  const CustomerProfilePage({
    required this.customer,
    required this.accountCode,
    required this.isUrdu,
    required this.onEdit,
    super.key,
  });
  final Customer customer;
  final String accountCode;
  final bool isUrdu;
  final Future<void> Function() onEdit;

  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t('Shop profile / Ledger', 'دکان پروفائل / کھاتہ')),
      actions: [
        IconButton(
          tooltip: t('Edit', 'ترمیم'),
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          '$accountCode · ${customer.shopName}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        _CustomerDetail(
          label: t('Owner / contact', 'مالک / رابطہ'),
          value: customer.contactName,
        ),
        _CustomerDetail(label: t('Phone', 'فون'), value: customer.phone),
        _CustomerDetail(label: t('Address', 'پتہ'), value: customer.address),
        _CustomerDetail(label: t('Market', 'مارکیٹ'), value: customer.market),
        _CustomerDetail(
          label: t('Credit limit', 'ادھار کی حد'),
          value: customer.creditLimitPaisa == null
              ? t('Not set', 'مقرر نہیں')
              : '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(customer.creditLimitPaisa!, scaleDigits: 2)}',
        ),
        _CustomerDetail(label: t('Notes', 'نوٹس'), value: customer.notes),
        _CustomerDetail(
          label: t('Status', 'حیثیت'),
          value: t(
            customer.isActive ? 'Active' : 'Inactive',
            customer.isActive ? 'فعال' : 'غیر فعال',
          ),
        ),
        const SizedBox(height: 16),
        Text(
          t('Customer prices', 'گاہک کی قیمتیں'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        CustomerPricingPanel(customer: customer, isUrdu: isUrdu),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: CustomerSalesHistory(
              customerId: customer.id,
              customerName: customer.shopName,
              customerPhone: customer.phone,
              isUrdu: isUrdu,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CustomerDetail extends StatelessWidget {
  const _CustomerDetail({required this.label, required this.value});
  final String label;
  final String? value;
  @override
  Widget build(BuildContext context) {
    if (value == null || value!.trim().isEmpty) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: Theme.of(context).textTheme.labelLarge),
      subtitle: Text(value!),
    );
  }
}

class CustomerPricingPanel extends ConsumerWidget {
  const CustomerPricingPanel({
    required this.customer,
    required this.isUrdu,
    super.key,
  });
  final Customer customer;
  final bool isUrdu;
  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productRates = ref.watch(
      customerProductPriceVersionsProvider(customer.id),
    );
    final categoryRates = ref.watch(
      customerCategoryPriceVersionsProvider(customer.id),
    );
    final products = ref.watch(productsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => products.whenData(
                (records) => showDialog<void>(
                  context: context,
                  builder: (_) => _ProductRateForm(
                    customer: customer,
                    products: records.where((r) => r.product.isActive).toList(),
                    isUrdu: isUrdu,
                  ),
                ),
              ),
              icon: const Icon(Icons.sell_outlined),
              label: Text(
                t('Set product/unit rate', 'سامان / پیمائش کی قیمت مقرر کریں'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    _CategoryRateForm(customer: customer, isUrdu: isUrdu),
              ),
              icon: const Icon(Icons.category_outlined),
              label: Text(t('Set category rate', 'قسم کی قیمت مقرر کریں')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        productRates.when(
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(AppStrings.of(context).errorMessage(error)),
          data: (versions) {
            final latest = <String, CustomerProductPrice>{};
            for (final row in versions) {
              latest.putIfAbsent('${row.productId}|${row.unitKey}', () => row);
            }
            if (latest.isEmpty) {
              return Text(
                t(
                  'No customer-specific product rates. Product defaults apply.',
                  'گاہک کی مخصوص قیمتیں موجود نہیں؛ سامان کی طے شدہ قیمت لاگو ہوگی۔',
                ),
              );
            }
            final productList =
                products.asData?.value ?? const <ProductRecord>[];
            return Column(
              children: [
                for (final entry in latest.entries)
                  Builder(
                    builder: (context) {
                      final product = productList
                          .where((r) => r.product.id == entry.value.productId)
                          .firstOrNull;
                      final row = entry.value;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${product?.product.name ?? t('Product', 'سامان')} · ${row.unitKey}',
                        ),
                        subtitle: Text(
                          row.pricePaisa == null
                              ? t(
                                  'Override removed · default fallback',
                                  'مخصوص قیمت ختم · طے شدہ قیمت لاگو',
                                )
                              : '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(row.pricePaisa!, scaleDigits: 2)}',
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
        categoryRates.when(
          loading: () => const SizedBox.shrink(),
          error: (error, _) => Text(AppStrings.of(context).errorMessage(error)),
          data: (versions) {
            final latest = <String, CustomerCategoryPrice>{};
            for (final row in versions) {
              latest.putIfAbsent(row.categoryKey, () => row);
            }
            if (latest.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),
                Text(
                  t('Category rates', 'قسم کی قیمتیں'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final row in latest.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.categoryKey),
                    subtitle: Text(
                      row.pricePaisa == null
                          ? t('Override removed', 'مخصوص قیمت ختم')
                          : '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(row.pricePaisa!, scaleDigits: 2)}',
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ProductRateForm extends ConsumerStatefulWidget {
  const _ProductRateForm({
    required this.customer,
    required this.products,
    required this.isUrdu,
  });
  final Customer customer;
  final List<ProductRecord> products;
  final bool isUrdu;
  @override
  ConsumerState<_ProductRateForm> createState() => _ProductRateFormState();
}

class _ProductRateFormState extends ConsumerState<_ProductRateForm> {
  final _formKey = GlobalKey<FormState>();
  final _price = TextEditingController();
  String? _productId;
  String? _unitName;
  bool _saving = false;
  String t(String en, String ur) => widget.isUrdu ? ur : en;
  ProductRecord? get _product =>
      widget.products.where((r) => r.product.id == _productId).firstOrNull;
  List<String> get _units => _product == null
      ? []
      : [_product!.product.baseUnit, ..._product!.units.map((u) => u.name)];

  @override
  void initState() {
    super.initState();
    if (widget.products.isNotEmpty) {
      _productId = widget.products.first.product.id;
      _unitName = widget.products.first.product.baseUnit;
    }
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Customer product/unit rate', 'گاہک کی سامان / پیمائش قیمت')),
    content: SizedBox(
      width: 460,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.products.isEmpty)
              Text(
                t(
                  'No active products to price.',
                  'قیمت مقرر کرنے کے لیے فعال سامان موجود نہیں۔',
                ),
              )
            else ...[
              DropdownButtonFormField<String>(
                initialValue: _productId,
                decoration: InputDecoration(labelText: t('Product', 'سامان')),
                items: [
                  for (final record in widget.products)
                    DropdownMenuItem(
                      value: record.product.id,
                      child: Text(record.product.name),
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _productId = value;
                    _unitName = _product?.product.baseUnit;
                  });
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _units.contains(_unitName) ? _unitName : null,
                decoration: InputDecoration(
                  labelText: t('Selling unit', 'فروخت کی پیمائش'),
                ),
                items: [
                  for (final unit in _units)
                    DropdownMenuItem(value: unit, child: Text(unit)),
                ],
                onChanged: (value) => setState(() => _unitName = value),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: t(
                    'Price (Rs.) · blank removes override',
                    'قیمت (روپے) · خالی کرنے سے مخصوص قیمت ختم',
                  ),
                ),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        parseScaled(value, scaleDigits: 2) != null
                    ? null
                    : t(
                        'Enter a valid non-negative price',
                        'درست قیمت درج کریں',
                      ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: Text(t('Cancel', 'منسوخ')),
      ),
      if (widget.products.isNotEmpty)
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(t('Save rate', 'قیمت محفوظ کریں')),
        ),
    ],
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() ||
        _productId == null ||
        _unitName == null) {
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(customerRepositoryProvider)
          .setProductRate(
            customerId: widget.customer.id,
            productId: _productId!,
            unitName: _unitName!,
            pricePaisa: _price.text.trim().isEmpty
                ? null
                : parseScaled(_price.text, scaleDigits: 2),
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}

class _CategoryRateForm extends ConsumerStatefulWidget {
  const _CategoryRateForm({required this.customer, required this.isUrdu});
  final Customer customer;
  final bool isUrdu;
  @override
  ConsumerState<_CategoryRateForm> createState() => _CategoryRateFormState();
}

class _CategoryRateFormState extends ConsumerState<_CategoryRateForm> {
  final _formKey = GlobalKey<FormState>();
  final _category = TextEditingController();
  final _price = TextEditingController();
  bool _saving = false;
  String t(String en, String ur) => widget.isUrdu ? ur : en;
  @override
  void dispose() {
    _category.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Customer category rate', 'گاہک کی قسم کی قیمت')),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _category,
              decoration: InputDecoration(labelText: t('Category', 'قسم')),
              validator: (value) => value == null || value.trim().isEmpty
                  ? t('Required', 'ضروری ہے')
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t(
                  'Base-unit price (Rs.) · blank removes override',
                  'بنیادی پیمائش کی قیمت · خالی کرنے سے ختم',
                ),
              ),
              validator: (value) =>
                  value == null ||
                      value.trim().isEmpty ||
                      parseScaled(value, scaleDigits: 2) != null
                  ? null
                  : t('Enter a valid price', 'درست قیمت درج کریں'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: Text(t('Cancel', 'منسوخ')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(t('Save rate', 'قیمت محفوظ کریں')),
      ),
    ],
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(customerRepositoryProvider)
          .setCategoryRate(
            customerId: widget.customer.id,
            category: _category.text,
            pricePaisa: _price.text.trim().isEmpty
                ? null
                : parseScaled(_price.text, scaleDigits: 2),
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}

class _CustomerForm extends ConsumerStatefulWidget {
  const _CustomerForm({required this.customer, required this.isUrdu});
  final Customer? customer;
  final bool isUrdu;
  @override
  ConsumerState<_CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends ConsumerState<_CustomerForm> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  late bool _active;
  bool _saving = false;
  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _fields = {
      'shop': TextEditingController(text: customer?.shopName ?? ''),
      'contact': TextEditingController(text: customer?.contactName ?? ''),
      'phone': TextEditingController(text: customer?.phone ?? ''),
      'address': TextEditingController(text: customer?.address ?? ''),
      'market': TextEditingController(text: customer?.market ?? ''),
      'credit': TextEditingController(
        text: customer?.creditLimitPaisa == null
            ? ''
            : formatScaled(customer!.creditLimitPaisa!, scaleDigits: 2),
      ),
      'notes': TextEditingController(text: customer?.notes ?? ''),
    };
    _active = customer?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      t(
        widget.customer == null ? 'Add shop' : 'Edit shop',
        widget.customer == null ? 'دکان شامل کریں' : 'دکان میں ترمیم',
      ),
    ),
    content: SizedBox(
      width: 520,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field('shop', t('Shop name *', 'دکان کا نام *'), required: true),
              _field('contact', t('Owner / contact name', 'مالک / رابطہ نام')),
              _field(
                'phone',
                t('Phone number', 'فون نمبر'),
                keyboard: TextInputType.phone,
              ),
              _field('address', t('Address', 'پتہ'), maxLines: 2),
              _field('market', t('Market', 'مارکیٹ')),
              _field(
                'credit',
                t(
                  'Credit limit (Rs., optional)',
                  'ادھار کی حد (روپے، اختیاری)',
                ),
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                validator: _creditValidator,
              ),
              _field('notes', t('Notes', 'نوٹس'), maxLines: 3),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('Shop is active', 'دکان فعال ہے')),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: Text(t('Cancel', 'منسوخ')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(t('Save shop', 'دکان محفوظ کریں')),
      ),
    ],
  );

  String? _creditValidator(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return parseScaled(value, scaleDigits: 2) == null
        ? t(
            'Enter a valid non-negative amount',
            'درست صفر یا مثبت رقم درج کریں',
          )
        : null;
  }

  Widget _field(
    String key,
    String label, {
    bool required = false,
    TextInputType? keyboard,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: _fields[key],
      keyboardType: keyboard,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label),
      validator:
          validator ??
          (required
              ? (value) => value == null || value.trim().isEmpty
                    ? t('Required', 'ضروری ہے')
                    : null
              : null),
    ),
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final credit = _fields['credit']!.text.trim();
      await ref
          .read(customerRepositoryProvider)
          .save(
            CustomerDraft(
              shopName: _fields['shop']!.text,
              contactName: _fields['contact']!.text,
              phone: _fields['phone']!.text,
              address: _fields['address']!.text,
              market: _fields['market']!.text,
              creditLimitPaisa: credit.isEmpty
                  ? null
                  : parseScaled(credit, scaleDigits: 2),
              notes: _fields['notes']!.text,
              isActive: _active,
            ),
            id: widget.customer?.id,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).errorMessage(error))),
        );
      }
    }
  }
}
