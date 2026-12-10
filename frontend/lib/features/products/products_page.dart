import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/custom_business_config.dart';
import '../../core/localization/app_strings.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/smart_product_icon.dart';
import '../settings/business_profile_repository.dart';
import 'product_repository.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({required this.isUrdu, super.key});

  final bool isUrdu;

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchController = TextEditingController();
  bool _showInactive = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final query = _searchController.text.trim().toLowerCase();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editProduct(context),
        icon: const Icon(Icons.add),
        label: Text(t('Add product', 'نئی چیز شامل کریں')),
      ),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: EmptyState(
            icon: Icons.storage_outlined,
            title: t('Products could not be loaded', 'سامان لوڈ نہیں ہو سکا'),
            message: AppStrings.of(context).errorMessage(error),
          ),
        ),
        data: (allProducts) {
          final visible = allProducts.where((record) {
            final product = record.product;
            if (!_showInactive && !product.isActive) return false;
            if (_showInactive && product.isActive) return false;
            return query.isEmpty ||
                product.name.toLowerCase().contains(query) ||
                product.sku.toLowerCase().contains(query) ||
                (product.barcode?.toLowerCase().contains(query) ?? false);
          }).toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('Products / Stock', 'سامان / اسٹاک'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      t(
                        'Manage product details, prices, units and opening stock.',
                        'سامان کی تفصیل، قیمت، پیمائش اور ابتدائی اسٹاک درج کریں۔',
                      ),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: t(
                          'Search name, code or barcode',
                          'نام، کوڈ یا بارکوڈ تلاش کریں',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(t('Active', 'فعال')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(t('Inactive', 'غیرفعال')),
                        ),
                      ],
                      selected: {_showInactive},
                      onSelectionChanged: (selection) =>
                          setState(() => _showInactive = selection.first),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: visible.isEmpty
                          ? EmptyState(
                              icon: Icons.inventory_2_outlined,
                              title: query.isNotEmpty
                                  ? t(
                                      'No matching products',
                                      'کوئی ملتا جلتا سامان نہیں',
                                    )
                                  : t(
                                      'No products yet',
                                      'ابھی کوئی سامان درج نہیں',
                                    ),
                              message: t(
                                'Add a product to start building your real product list.',
                                'اپنی اصل فہرست بنانے کے لیے سامان شامل کریں۔',
                              ),
                            )
                          : ListView.separated(
                              itemCount: visible.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) => _ProductCard(
                                record: visible[index],
                                isUrdu: widget.isUrdu,
                                onEdit: () =>
                                    _editProduct(context, visible[index]),
                              ),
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

  Future<void> _editProduct(
    BuildContext context, [
    ProductRecord? record,
  ]) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ProductFormDialog(record: record, isUrdu: widget.isUrdu),
    );
    if (saved == true && mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(t('Product saved', 'سامان محفوظ ہو گیا'))),
      );
    }
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.record,
    required this.isUrdu,
    required this.onEdit,
  });

  final ProductRecord record;
  final bool isUrdu;
  final VoidCallback onEdit;

  String t(String en, String ur) => isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    final product = record.product;
    final priceWarning =
        product.minimumSellingPricePaisa != null &&
        product.sellingPricePaisa < product.minimumSellingPricePaisa!;
    final lowStock =
        !product.isService &&
        product.openingStockMicros <= product.minimumStockMicros;

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        leading: SmartProductIcon(
          name: product.name,
          category: product.category,
          iconName: product.iconName,
        ),
        title: Text(
          product.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t('Code', 'کوڈ')}: ${product.sku}  ·  ${t('Base unit', 'بنیادی پیمائش')}: ${product.baseUnit}',
              ),
              const SizedBox(height: 3),
              Text(
                '${t('Purchase', 'خرید')}: ${_money(product.purchasePricePaisa)}  ·  ${t('Sale', 'فروخت')}: ${_money(product.sellingPricePaisa)}',
              ),
              if (product.isService)
                Text(
                  t('Service / no stock required', 'سروس / اسٹاک درکار نہیں'),
                )
              else
                Text(
                  '${t('Opening stock', 'ابتدائی اسٹاک')}: ${formatScaled(product.openingStockMicros, scaleDigits: 6)} ${product.baseUnit}',
                ),
              if (product.customTag != null)
                Text('${t('Tag', 'ٹیگ')}: ${product.customTag}'),
              if (record.units.isNotEmpty)
                Text(
                  '${t('Also sold by', 'مزید پیمائش')}: ${record.units.map((unit) => '${unit.name} = ${formatScaled(unit.baseUnitsMicros, scaleDigits: 6)} ${product.baseUnit}').join(', ')}',
                ),
              if (priceWarning || lowStock) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    if (priceWarning)
                      _WarningChip(
                        text: t('Below minimum price', 'کم از کم قیمت سے کم'),
                      ),
                    if (lowStock)
                      _WarningChip(
                        text: t(
                          'At/below minimum stock',
                          'کم از کم اسٹاک پر یا کم',
                        ),
                      ),
                  ],
                ),
              ],
              if (!product.isActive)
                Text(
                  t('Inactive', 'غیرفعال'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        trailing: IconButton(
          tooltip: t('Edit product', 'سامان میں ترمیم'),
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
        isThreeLine: true,
      ),
    );
  }

  String _money(int paisa) =>
      '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(paisa, scaleDigits: 2)}';
}

class _WarningChip extends StatelessWidget {
  const _WarningChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: const Icon(Icons.warning_amber_rounded, size: 18),
    label: Text(text),
    visualDensity: VisualDensity.compact,
  );
}

class _UnitEntry {
  _UnitEntry({String name = '', String factor = '1'})
    : name = TextEditingController(text: name),
      factor = TextEditingController(text: factor);
  final TextEditingController name;
  final TextEditingController factor;
  void dispose() {
    name.dispose();
    factor.dispose();
  }
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({required this.record, required this.isUrdu});
  final ProductRecord? record;
  final bool isUrdu;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  late final List<_UnitEntry> _units;
  late bool _isActive;
  late bool _isService;
  late String? _customTag;
  late Map<String, String> _customFieldValues;
  String? _iconName;
  bool _saving = false;

  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void initState() {
    super.initState();
    final p = widget.record?.product;
    _fields = {
      'name': TextEditingController(text: p?.name ?? ''),
      'sku': TextEditingController(text: p?.sku ?? ''),
      'barcode': TextEditingController(text: p?.barcode ?? ''),
      'category': TextEditingController(text: p?.category ?? ''),
      'brand': TextEditingController(text: p?.brand ?? ''),
      'description': TextEditingController(text: p?.description ?? ''),
      'purchase': TextEditingController(
        text: p == null
            ? ''
            : formatScaled(p.purchasePricePaisa, scaleDigits: 2),
      ),
      'selling': TextEditingController(
        text: p == null
            ? ''
            : formatScaled(p.sellingPricePaisa, scaleDigits: 2),
      ),
      'minimumPrice': TextEditingController(
        text: p?.minimumSellingPricePaisa == null
            ? ''
            : formatScaled(p!.minimumSellingPricePaisa!, scaleDigits: 2),
      ),
      'baseUnit': TextEditingController(text: p?.baseUnit ?? ''),
      'openingStock': TextEditingController(
        text: p == null
            ? '0'
            : formatScaled(p.openingStockMicros, scaleDigits: 6),
      ),
      'minimumStock': TextEditingController(
        text: p == null
            ? '0'
            : formatScaled(p.minimumStockMicros, scaleDigits: 6),
      ),
    };
    _units =
        widget.record?.units
            .map(
              (unit) => _UnitEntry(
                name: unit.name,
                factor: formatScaled(unit.baseUnitsMicros, scaleDigits: 6),
              ),
            )
            .toList() ??
        [];
    _isActive = p?.isActive ?? true;
    _isService =
        p?.isService ??
        CustomBusinessConfig.fromPreferences(
          ref.read(activeBusinessProfileProvider).value?.preferencesJson ??
              '{}',
        ).serviceNoStock;
    _customTag = p?.customTag;
    try {
      final values = jsonDecode(p?.customFieldsJson ?? '{}');
      _customFieldValues = values is Map<String, dynamic>
          ? {
              for (final entry in values.entries)
                if (entry.value is String) entry.key: entry.value as String,
            }
          : <String, String>{};
    } on FormatException {
      _customFieldValues = {};
    }
    _iconName = p?.iconName;
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    for (final unit in _units) {
      unit.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeBusinessProfileProvider).value;
    final businessConfig = CustomBusinessConfig.fromPreferences(
      profile?.preferencesJson ?? '{}',
    );
    return AlertDialog(
      title: Text(
        widget.record == null
            ? t('Add product', 'نئی چیز شامل کریں')
            : t('Edit product', 'سامان میں ترمیم'),
      ),
      content: SizedBox(
        width: 620,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SmartProductIcon(
                      name: _fields['name']!.text,
                      category: _fields['category']!.text,
                      iconName: _iconName,
                      size: 44,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('Product icon', 'سامان کی علامت'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final iconName = await SmartProductIcon.showPicker(
                          context,
                          productName: _fields['name']!.text,
                          category: _fields['category']!.text,
                          selectedIcon: _iconName,
                          isUrdu: widget.isUrdu,
                        );
                        if (iconName != null) {
                          setState(
                            () =>
                                _iconName = iconName.isEmpty ? null : iconName,
                          );
                        }
                      },
                      icon: const Icon(Icons.search),
                      label: Text(t('Choose icon', 'علامت منتخب کریں')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _field('name', t('Product name *', 'سامان کا نام *')),
                _field('sku', t('Product code / SKU *', 'سامان کوڈ *')),
                _field('barcode', t('Barcode (optional)', 'بارکوڈ (اختیاری)')),
                _field('category', t('Category *', 'قسم')),
                _field('brand', t('Brand (optional)', 'برانڈ (اختیاری)')),
                if (businessConfig.brands.isNotEmpty)
                  _configSuggestions(
                    businessConfig.brands,
                    'brand',
                    t('Your brands', 'آپ کے برانڈز'),
                  ),
                if (businessConfig.tags.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    key: ValueKey('product-tag-${widget.record?.product.id}'),
                    initialValue: _customTag,
                    decoration: InputDecoration(
                      labelText: t('Item tag / mode', 'آئٹم ٹیگ / موڈ'),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(t('No tag', 'کوئی ٹیگ نہیں')),
                      ),
                      for (final tag in businessConfig.tags)
                        DropdownMenuItem(value: tag, child: Text(tag)),
                      if (_customTag != null &&
                          !businessConfig.tags.contains(_customTag))
                        DropdownMenuItem(
                          value: _customTag,
                          child: Text(_customTag!),
                        ),
                    ],
                    onChanged: (value) => setState(() => _customTag = value),
                  ),
                if (businessConfig.hasExtraFields)
                  for (final label in businessConfig.extraFieldLabels)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TextFormField(
                        key: ValueKey('product-extra-$label'),
                        initialValue: _customFieldValues[label] ?? '',
                        maxLength: 500,
                        decoration: InputDecoration(labelText: label),
                        onChanged: (value) => _customFieldValues[label] = value,
                      ),
                    ),
                _field('description', t('Description', 'تفصیل'), maxLines: 2),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('Service / no stock required', 'سروس / اسٹاک درکار نہیں'),
                  ),
                  subtitle: Text(
                    t(
                      'Service sales do not reduce inventory.',
                      'سروس کی فروخت سے اسٹاک کم نہیں ہوگا۔',
                    ),
                  ),
                  value: _isService,
                  onChanged: (value) => setState(() {
                    _isService = value;
                    if (value && widget.record == null) {
                      _fields['openingStock']!.text = '0';
                      _fields['minimumStock']!.text = '0';
                    }
                  }),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        'purchase',
                        t('Purchase price (Rs.) *', 'خرید قیمت (روپے) *'),
                        number: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        'selling',
                        t('Selling price (Rs.) *', 'فروخت قیمت (روپے) *'),
                        number: true,
                      ),
                    ),
                  ],
                ),
                _field(
                  'minimumPrice',
                  t(
                    'Minimum selling price warning (Rs.)',
                    'کم از کم فروخت قیمت (روپے)',
                  ),
                  number: true,
                ),
                _field(
                  'baseUnit',
                  t(
                    'Base unit * (e.g. piece, kg, bag)',
                    'بنیادی پیمائش * (مثلاً عدد، کلو، بوری)',
                  ),
                ),
                _configSuggestions(
                  businessConfig.units,
                  'baseUnit',
                  t('Suggested units', 'تجویز کردہ پیمائش'),
                ),
                if (!_isService)
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          'openingStock',
                          t(
                            'Opening stock (fixed after creation)',
                            'ابتدائی اسٹاک',
                          ),
                          number: true,
                          readOnly: widget.record != null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _field(
                          'minimumStock',
                          t('Minimum stock level', 'کم از کم اسٹاک'),
                          number: true,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t('Additional selling units', 'مزید فروخت کی پیمائش'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (var i = 0; i < _units.length; i++) _unitFields(i),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _units.add(_UnitEntry())),
                    icon: const Icon(Icons.add),
                    label: Text(
                      t('Add a unit conversion', 'پیمائش کا تناسب شامل کریں'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Product is active', 'سامان فعال ہے')),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(t('Cancel', 'واپس')),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? t('Saving…', 'محفوظ ہو رہا ہے…')
                : t('Save product', 'محفوظ کریں'),
          ),
        ),
      ],
    );
  }

  Widget _field(
    String key,
    String label, {
    bool number = false,
    bool readOnly = false,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: _fields[key],
        maxLines: maxLines,
        readOnly: readOnly,
        onChanged: key == 'name' || key == 'category'
            ? (_) => setState(() {})
            : null,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          if (key == 'name' ||
              key == 'sku' ||
              key == 'category' ||
              key == 'baseUnit' ||
              key == 'purchase' ||
              key == 'selling') {
            if (value == null || value.trim().isEmpty) {
              return t('Required', 'ضروری ہے');
            }
          }
          if (number && value != null && value.trim().isNotEmpty) {
            final scale =
                key == 'purchase' || key == 'selling' || key == 'minimumPrice'
                ? 2
                : 6;
            if (parseScaled(value, scaleDigits: scale) == null) {
              return t(
                'Enter a valid non-negative number',
                'درست مثبت یا صفر عدد درج کریں',
              );
            }
          }
          return null;
        },
      ),
    );
  }

  Widget _unitFields(int index) {
    final entry = _units[index];
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextFormField(
              controller: entry.name,
              decoration: InputDecoration(
                labelText: t('Unit name', 'پیمائش کا نام'),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? t('Required', 'ضروری ہے')
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextFormField(
              controller: entry.factor,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t('Base units per unit', 'بنیادی پیمائش کی مقدار'),
              ),
              validator: (value) {
                final parsed = value == null
                    ? null
                    : parseScaled(value, scaleDigits: 6);
                return parsed == null || parsed <= 0
                    ? t('Must be greater than zero', 'صفر سے زیادہ ہونا چاہیے')
                    : null;
              },
            ),
          ),
        ),
        IconButton(
          tooltip: t('Remove unit', 'پیمائش ہٹائیں'),
          onPressed: () => setState(() {
            _units.removeAt(index).dispose();
          }),
          icon: const Icon(Icons.remove_circle_outline),
        ),
      ],
    );
  }

  Widget _configSuggestions(List<String> options, String field, String label) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final option in options)
                  ActionChip(
                    label: Text(option),
                    onPressed: () {
                      _fields[field]!.text = option;
                      setState(() {});
                    },
                  ),
              ],
            ),
          ],
        ),
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      int value(String key, {int scale = 6, int fallback = 0}) =>
          parseScaled(_fields[key]!.text, scaleDigits: scale) ?? fallback;
      final minimumPriceText = _fields['minimumPrice']!.text.trim();
      final draft = ProductDraft(
        name: _fields['name']!.text,
        sku: _fields['sku']!.text,
        barcode: _fields['barcode']!.text,
        category: _fields['category']!.text,
        brand: _fields['brand']!.text,
        description: _fields['description']!.text,
        iconName: _iconName,
        purchasePricePaisa: value('purchase', scale: 2),
        sellingPricePaisa: value('selling', scale: 2),
        minimumSellingPricePaisa: minimumPriceText.isEmpty
            ? null
            : value('minimumPrice', scale: 2),
        baseUnit: _fields['baseUnit']!.text,
        openingStockMicros: value('openingStock'),
        minimumStockMicros: value('minimumStock'),
        isActive: _isActive,
        units: _units
            .map(
              (unit) => ProductUnitValue(
                name: unit.name.text,
                baseUnitsMicros: valueUnit(unit.factor.text),
              ),
            )
            .toList(),
        isService: _isService,
        customTag: _customTag,
        customFields: _customFieldValues,
      );
      await ref
          .read(productRepositoryProvider)
          .save(draft, id: widget.record?.product.id);
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ProductValidationException && !widget.isUrdu
                  ? error.message
                  : t(
                      'Could not save. Check that the product code and barcode are unique.',
                      'سامان محفوظ نہیں ہو سکا۔ کوڈ اور بارکوڈ کی درستگی دیکھیں۔',
                    ),
            ),
          ),
        );
      }
    }
  }

  int valueUnit(String value) => parseScaled(value, scaleDigits: 6)!;
}
