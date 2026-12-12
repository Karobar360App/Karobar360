import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business_type.dart';
import '../../core/search/phonetic.dart';
import '../../core/business/custom_business_config.dart';
import '../../core/database/local_database.dart';
import '../../core/localization/app_strings.dart';
import '../../core/config/currency.dart';
import '../../core/security/access_mode.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/smart_product_icon.dart';
import '../purchases/purchase_repository.dart';
import '../settings/business_profile_repository.dart';
import 'low_stock_order.dart';
import 'product_repository.dart';
import 'stock_insights.dart';

enum _StockFilter { all, low, out }

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({
    required this.isUrdu,
    this.lowStockOnly = false,
    super.key,
  });

  final bool isUrdu;

  /// Opens straight on the Low Stock reorder list (dashboard alert tap).
  final bool lowStockOnly;

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchController = TextEditingController();
  bool _showInactive = false;
  late _StockFilter _stockFilter;

  @override
  void initState() {
    super.initState();
    _stockFilter = widget.lowStockOnly ? _StockFilter.low : _StockFilter.all;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final inventory = ref.watch(inventorySummaryProvider);

    return Scaffold(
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
          final healthById = <String, InventoryBalance>{
            for (final row in inventory.asData?.value ?? const [])
              row.product.id: row,
          };
          int remainingOf(ProductRecord record) =>
              healthById[record.product.id]?.quantityMicros ??
              record.product.openingStockMicros;
          bool matchesQuery(ProductRecord record, String query) {
            if (query.isEmpty) return true;
            final product = record.product;
            return phoneticMatchesAny([
              product.name,
              product.sku,
              product.barcode ?? '',
              product.brand ?? '',
              product.category ?? '',
              product.description ?? '',
              product.customTag ?? '',
            ], query);
          }

          bool matchesStockFilter(ProductRecord record) {
            final product = record.product;
            if (product.isService) return _stockFilter == _StockFilter.all;
            final remaining = remainingOf(record);
            return switch (_stockFilter) {
              _StockFilter.all => true,
              _StockFilter.low =>
                remaining > 0 && remaining <= product.minimumStockMicros,
              _StockFilter.out => remaining <= 0,
            };
          }

          final baseVisible = allProducts.where((record) {
            final product = record.product;
            if (!_showInactive && !product.isActive) return false;
            if (_showInactive && product.isActive) return false;
            return true;
          }).toList();
          final lowCount = baseVisible
              .where(
                (record) =>
                    !record.product.isService &&
                    remainingOf(record) > 0 &&
                    remainingOf(record) <= record.product.minimumStockMicros,
              )
              .length;
          final outCount = baseVisible
              .where(
                (record) =>
                    !record.product.isService && remainingOf(record) <= 0,
              )
              .length;

          // Kiryana and Pharmacy shops get a stronger expiry highlight.
          final businessType = businessTypeFromPreferences(
            ref.watch(activeBusinessProfileProvider).value?.preferencesJson ??
                '{}',
          );
          final expiryEmphasis =
              businessType.key == 'kiryana' || businessType.key == 'pharmacy';
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: t('Stock & Items', 'سامان اور اسٹاک'),
                      subtitle: t(
                        'Manage product details, prices, units and stock.',
                        'سامان کی تفصیل، قیمت، پیمائش اور اسٹاک درج کریں۔',
                      ),
                      action: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => showLowStockOrderDialog(
                              context,
                              ref,
                              isUrdu: widget.isUrdu,
                            ),
                            icon: const Icon(
                              Icons.shopping_cart_checkout,
                              size: 18,
                            ),
                            label: Text(
                              t('Order Low Stock', 'کم اسٹاک کا آرڈر'),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: () => _editProduct(context),
                            icon: const Icon(Icons.add),
                            label: Text(t('+ Add Product', '+ نیا سامان')),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _insightsCard(),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: t(
                          'Search name, code, brand or category',
                          'نام، کوڈ، برانڈ یا قسم تلاش کریں',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            '${widget.isUrdu ? 'سب' : 'All'} (${baseVisible.length})',
                          ),
                          selected: _stockFilter == _StockFilter.all,
                          onSelected: (_) =>
                              setState(() => _stockFilter = _StockFilter.all),
                        ),
                        ChoiceChip(
                          label: Text(
                            '${widget.isUrdu ? 'ختم ہونے والا' : 'Low Stock'} ($lowCount)',
                          ),
                          selected: _stockFilter == _StockFilter.low,
                          onSelected: (_) =>
                              setState(() => _stockFilter = _StockFilter.low),
                        ),
                        ChoiceChip(
                          label: Text(
                            '${widget.isUrdu ? 'ختم' : 'Out of Stock'} ($outCount)',
                          ),
                          selected: _stockFilter == _StockFilter.out,
                          onSelected: (_) =>
                              setState(() => _stockFilter = _StockFilter.out),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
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
                    // Only the list area rebuilds on each keystroke: the
                    // header, search field, filters and page header keep
                    // their state, so typing never rebuilds the full page.
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _searchController,
                        builder: (context, value, _) {
                          final query = value.text.trim().toLowerCase();
                          final visible = baseVisible
                              .where(
                                (record) =>
                                    matchesQuery(record, query) &&
                                    matchesStockFilter(record),
                              )
                              .toList();
                          if (visible.isEmpty) {
                            return EmptyState(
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
                            );
                          }
                          return ListView.builder(
                            itemCount: visible.length,
                            itemBuilder: (context, index) {
                              final record = visible[index];
                              final product = record.product;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: _ProductCard(
                                  record: record,
                                  isUrdu: widget.isUrdu,
                                  showCost: !ref.watch(cashierModeProvider),
                                  expiryEmphasis: expiryEmphasis,
                                  health: healthById[product.id],
                                  onEdit: () => _editProduct(context, record),
                                  onRestock:
                                      product.isService || !product.isActive
                                      ? null
                                      : () => showQuickRestock(
                                          context,
                                          ref,
                                          product,
                                          remainingOf(record),
                                          widget.isUrdu,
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
              ),
            ),
          );
        },
      ),
    );
  }

  /// Offline smart insights computed from local SQLite history.
  Widget _insightsCard() {
    final insights =
        ref.watch(stockInsightsProvider).value ?? StockInsightsData.empty;
    final runOut = insights.runOut;
    final dead = insights.deadStock;
    final expiring = insights.expiring;
    final profit = insights.profit;
    final cashier = ref.watch(cashierModeProvider);
    final profitColor = profit.todayPaisa >= 0
        ? AppTheme.emerald
        : AppTheme.crimson;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(
                    Icons.speed_outlined,
                    size: 18,
                    color: AppTheme.amber,
                  ),
                  label: Text(
                    t(
                      'Run-out in 5 days: ${runOut.length}',
                      'پانچ دن میں ختم: ${runOut.length}',
                    ),
                  ),
                ),
                Chip(
                  avatar: const Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: AppTheme.crimson,
                  ),
                  label: Text(
                    t(
                      'Dead stock 45 days: ${dead.length}',
                      'بے حرکت اسٹاک 45 دن: ${dead.length}',
                    ),
                  ),
                ),
                Chip(
                  avatar: const Icon(
                    Icons.event_busy_outlined,
                    size: 18,
                    color: AppTheme.crimson,
                  ),
                  label: Text(
                    t(
                      'Expiring in 30 days: ${expiring.length}',
                      'تیس دن میں ختم: ${expiring.length}',
                    ),
                    style: const TextStyle(color: AppTheme.crimson),
                  ),
                ),
                if (!cashier)
                  Chip(
                    avatar: Icon(
                      Icons.trending_up,
                      size: 18,
                      color: profitColor,
                    ),
                    label: Text(
                      '${t('Net profit today', 'آج کا منافع')}: '
                      '${t('Rs.', 'روپے')} '
                      '${formatScaled(profit.todayPaisa, scaleDigits: 2)}',
                      style: TextStyle(color: profitColor),
                    ),
                  ),
              ],
            ),
            if (runOut.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                t('Restock these first', 'پہلے یہ مال لائیں'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final alert in runOut.take(4))
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(
                        '${alert.product.name} · '
                        '${alert.daysLeft.toStringAsFixed(1)} d',
                      ),
                      onPressed: () => showQuickRestock(
                        context,
                        ref,
                        alert.product,
                        alert.stockMicros,
                        widget.isUrdu,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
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
    this.health,
    this.onRestock,
    this.showCost = true,
    this.expiryEmphasis = false,
  });

  final ProductRecord record;
  final bool isUrdu;
  final VoidCallback onEdit;

  /// Owner Mode shows cost prices; Cashier Counter Mode hides them.
  final bool showCost;

  /// Kiryana / Pharmacy show the days left on the expiry badge.
  final bool expiryEmphasis;
  final InventoryBalance? health;
  final VoidCallback? onRestock;

  String t(String en, String ur) => isUrdu ? ur : en;

  static int? _expiryDays(DateTime? expiry) {
    if (expiry == null) return null;
    final now = DateTime.now();
    return DateTime(
      expiry.year,
      expiry.month,
      expiry.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  String _qty(int micros) => formatScaled(micros, scaleDigits: 6);
  String _money(int paisa) =>
      '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(paisa, scaleDigits: 2)}';

  @override
  Widget build(BuildContext context) {
    final product = record.product;
    final priceWarning =
        product.minimumSellingPricePaisa != null &&
        product.sellingPricePaisa < product.minimumSellingPricePaisa!;
    final remainingMicros =
        health?.quantityMicros ?? product.openingStockMicros;
    final soldTodayMicros = health?.soldTodayMicros ?? 0;
    final inflowMicros = health?.inflowMicros ?? product.openingStockMicros;
    final isOut = !product.isService && remainingMicros <= 0;
    final isLow =
        !product.isService &&
        !isOut &&
        remainingMicros <= product.minimumStockMicros;
    final minimum = product.minimumStockMicros;
    final healthyFraction = inflowMicros > 0
        ? remainingMicros / inflowMicros
        : 1.0;
    final isAmber =
        !isLow &&
        !isOut &&
        ((minimum > 0 && remainingMicros <= minimum * 2) ||
            healthyFraction < 0.35);
    final gaugeColor = isOut || isLow
        ? const Color(0xffc62828)
        : isAmber
        ? const Color(0xffef6c00)
        : const Color(0xff16845b);
    final gaugeFraction = isOut
        ? 0.0
        : isLow
        ? (minimum > 0
              ? (remainingMicros / (minimum * 2)).clamp(0.08, 0.5)
              : 0.08)
        : isAmber
        ? healthyFraction.clamp(0.2, 0.6)
        : healthyFraction.clamp(0.35, 1.0);
    final brandCategory = [
      if (product.brand != null && product.brand!.isNotEmpty) product.brand!,
      if (product.category != null && product.category!.isNotEmpty)
        product.category!,
    ].join(' · ');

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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmartProductIcon(
                  name: product.name,
                  category: product.category,
                  iconName: product.iconName,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              product.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          if (_expiryDays(product.expiryDate) != null &&
                              _expiryDays(product.expiryDate)! <= 30)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.crimson.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AppTheme.crimson.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                expiryEmphasis &&
                                        (_expiryDays(product.expiryDate) ?? 0) >
                                            0
                                    ? '${t('Expiring Soon', 'جلد ختم')} · '
                                          '${_expiryDays(product.expiryDate)}d'
                                    : t('Expiring Soon', 'جلد ختم'),
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.crimson,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (brandCategory.isNotEmpty) brandCategory,
                          product.baseUnit,
                          '${t('Code', 'کوڈ')}: ${product.sku}',
                        ].join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        showCost
                            ? '${t('Purchase', 'خرید')}: ${_money(product.purchasePricePaisa)}  ·  ${t('Sale', 'فروخت')}: ${_money(product.sellingPricePaisa)}'
                            : '${t('Sale', 'فروخت')}: ${_money(product.sellingPricePaisa)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (showCost && product.wholesalePricePaisa != null)
                        Text(
                          '${t('Wholesale', 'ہول سیل')}: '
                          '${_money(product.wholesalePricePaisa!)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.amber,
                          ),
                        ),
                      if (product.packSizeMicros > 0)
                        Text(
                          '${t('Full pack', 'پورا پیک')}: '
                          '${_qty(product.packSizeMicros)} ${product.baseUnit}',
                          style: const TextStyle(fontSize: 11),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: t('Edit product', 'سامان میں ترمیم'),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
            if (product.isService) ...[
              const SizedBox(height: 16),
              Text(
                t('Service / no stock required', 'سروس / اسٹاک درکار نہیں'),
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ] else ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _StockBreakdownCell(
                        label: t('Opening / Added', 'آغاز / شامل'),
                        value: '${_qty(inflowMicros)} ${product.baseUnit}',
                        isUrdu: isUrdu,
                      ),
                    ),
                    Expanded(
                      child: _StockBreakdownCell(
                        label: t('Sold Today', 'آج کی فروخت'),
                        value: '${_qty(soldTodayMicros)} ${product.baseUnit}',
                        isUrdu: isUrdu,
                      ),
                    ),
                    Expanded(
                      child: _StockBreakdownCell(
                        label: t('Remaining Stock', 'باقی اسٹاک'),
                        value: '${_qty(remainingMicros)} ${product.baseUnit}',
                        color: gaugeColor,
                        emphasized: true,
                        isUrdu: isUrdu,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _StockGauge(fraction: gaugeFraction, color: gaugeColor),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${t('Low-stock alert', 'کم اسٹاک کی حد')}: ${_qty(product.minimumStockMicros)} ${product.baseUnit}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (isOut)
                    _PulsingLowStockBadge(text: t('OUT OF STOCK', 'ختم اسٹاک'))
                  else if (isLow)
                    _PulsingLowStockBadge(text: t('LOW STOCK', 'ختم ہونے والا'))
                  else if (isAmber)
                    Chip(
                      avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                      label: Text(t('Reorder soon', 'جلدی آرڈر کریں')),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (product.customTag != null) ...[
              const SizedBox(height: 16),
              Text(
                '${t('Tag', 'ٹیگ')}: ${product.customTag}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (record.units.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                '${t('Also sold by', 'مزید پیمائش')}: ${record.units.map((unit) => '${unit.name} = ${formatScaled(unit.baseUnitsMicros, scaleDigits: 6)} ${product.baseUnit}').join(', ')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (priceWarning) ...[
              const SizedBox(height: 16),
              _WarningChip(
                text: t('Below minimum price', 'کم از کم قیمت سے کم'),
              ),
            ],
            if (!product.isActive) ...[
              const SizedBox(height: 16),
              Text(
                t('Inactive', 'غیرفعال'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (onRestock != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRestock,
                icon: const Icon(Icons.add),
                label: Text(t('+ Restock', '+ نیا مال شامل کریں')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StockBreakdownCell extends StatelessWidget {
  const _StockBreakdownCell({
    required this.label,
    required this.value,
    required this.isUrdu,
    this.color,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool isUrdu;
  final Color? color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: emphasized ? 17 : 14,
          fontWeight: emphasized ? FontWeight.w800 : FontWeight.w700,
          color: color ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ],
  );
}

class _StockGauge extends StatelessWidget {
  const _StockGauge({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const segments = 5;
    final filled = (fraction * segments).round().clamp(0, segments);
    return Row(
      children: [
        for (var i = 0; i < segments; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 10,
              decoration: BoxDecoration(
                color: i < filled ? color : color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PulsingLowStockBadge extends StatefulWidget {
  const _PulsingLowStockBadge({required this.text});
  final String text;

  @override
  State<_PulsingLowStockBadge> createState() => _PulsingLowStockBadgeState();
}

class _PulsingLowStockBadgeState extends State<_PulsingLowStockBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.65, end: 1).animate(_controller),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xffc62828),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 15,
              color: Colors.white,
            ),
            const SizedBox(width: 4),
            Text(
              widget.text,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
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

/// One-field quick restock: type only the newly arrived quantity and save.
/// Stock increases immediately through the audited stock-adjustment path
/// (stock movement + journal + audit), so sales deductions stay consistent.
Future<void> showQuickRestock(
  BuildContext context,
  WidgetRef ref,
  Product product,
  int currentMicros,
  bool isUrdu,
) async {
  String t(String en, String ur) => isUrdu ? ur : en;
  final qty = TextEditingController();
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(t('+ Restock', '+ نیا مال شامل کریں')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            product.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Text(
            '${t('Remaining Stock', 'باقی اسٹاک')}: ${formatScaled(currentMicros, scaleDigits: 6)} ${product.baseUnit}',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: qty,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: t(
                'New quantity arrived (${product.baseUnit})',
                'نیا مال مقدار (${product.baseUnit})',
              ),
              hintText: '+2000',
              prefixIcon: const Icon(Icons.add),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t(
              'Only type the new quantity. Item details stay the same.',
              'صرف نئی مقدار درج کریں۔ آئٹم کی تفصیل وہی رہے گی۔',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(t('Cancel', 'منسوخ')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(t('Save Restock', 'محفوظ کریں')),
        ),
      ],
    ),
  );
  final cleaned = qty.text.replaceAll(',', '').replaceAll('+', '').trim();
  qty.dispose();
  if (saved != true) return;
  final micros = parseScaled(cleaned, scaleDigits: 6);
  if (micros == null || micros <= 0) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('Enter a valid quantity', 'درست مقدار درج کریں')),
        ),
      );
    }
    return;
  }
  try {
    await ref
        .read(purchaseRepositoryProvider)
        .adjustStock(
          productId: product.id,
          quantityDeltaMicros: micros,
          reason: t('Quick restock', 'فوری نیا مال شامل'),
          unitCostPaisa: product.purchasePricePaisa,
          idempotencyKey:
              'quick-restock-${DateTime.now().microsecondsSinceEpoch}',
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${product.name}: +${formatScaled(micros, scaleDigits: 6)} ${product.baseUnit} · '
            '${t('Remaining Stock', 'باقی اسٹاک')}: ${formatScaled(currentMicros + micros, scaleDigits: 6)} ${product.baseUnit}',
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

/// Opens the Add Product dialog from outside this file (dashboard shortcut).
Future<bool> showAddProductDialog(
  BuildContext context, {
  required bool isUrdu,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _ProductFormDialog(record: null, isUrdu: isUrdu),
  );
  return saved == true;
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({required this.record, required this.isUrdu});
  final ProductRecord? record;
  final bool isUrdu;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  bool _showMore = false;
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
      'serial': TextEditingController(text: p?.serialOrImei ?? ''),
      'expiry': TextEditingController(
        text: p?.expiryDate == null
            ? ''
            : '${p!.expiryDate!.year.toString().padLeft(4, '0')}-'
                  '${p.expiryDate!.month.toString().padLeft(2, '0')}-'
                  '${p.expiryDate!.day.toString().padLeft(2, '0')}',
      ),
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
      'wholesale': TextEditingController(
        text: p?.wholesalePricePaisa == null
            ? ''
            : formatScaled(p!.wholesalePricePaisa!, scaleDigits: 2),
      ),
      'packSize': TextEditingController(
        text: (p?.packSizeMicros ?? 0) == 0
            ? ''
            : formatScaled(p!.packSizeMicros, scaleDigits: 6),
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
                _field('name', t('Item Name *', 'آئٹم کا نام *')),
                if (widget.record == null && !_showMore) ...[
                  _field(
                    'selling',
                    t(
                      'Sale Price (${currencySymbol(profile?.currencyCode)}) *',
                      'فروخت قیمت *',
                    ),
                    number: true,
                  ),
                  if (!_isService)
                    _field(
                      'openingStock',
                      t('Opening Stock', 'ابتدائی اسٹاک'),
                      number: true,
                    ),
                ],
                if (widget.record != null || _showMore) ...[
                  _field('sku', t('Product code / SKU *', 'سامان کوڈ *')),
                  _field(
                    'barcode',
                    t('Barcode (optional)', 'بارکوڈ (اختیاری)'),
                  ),
                  _field(
                    'serial',
                    t(
                      'Serial / IMEI (optional)',
                      'سیریل / آئی ایم ای آئی (اختیاری)',
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: TextFormField(
                      controller: _fields['expiry'],
                      readOnly: true,
                      onTap: _pickExpiry,
                      decoration: InputDecoration(
                        labelText: t(
                          'Expiry date (optional)',
                          'ختم ہونے کی تاریخ (اختیاری)',
                        ),
                        suffixIcon: IconButton(
                          tooltip: t('Clear date', 'تاریخ ہٹائیں'),
                          icon: const Icon(Icons.event_busy_outlined, size: 18),
                          onPressed: () =>
                              setState(() => _fields['expiry']!.clear()),
                        ),
                      ),
                    ),
                  ),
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
                          onChanged: (value) =>
                              _customFieldValues[label] = value,
                        ),
                      ),
                  _field('description', t('Description', 'تفصیل'), maxLines: 2),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t(
                        'Service / no stock required',
                        'سروس / اسٹاک درکار نہیں',
                      ),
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
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showMore = !_showMore),
                    icon: Icon(
                      _showMore ? Icons.expand_less : Icons.expand_more,
                    ),
                    label: Text(
                      t('More Options (Optional)', 'مزید اختیارات (اختیاری)'),
                    ),
                  ),
                ),
                if (_showMore || widget.record != null) ...[
                  Row(
                    children: [
                      if (!ref.watch(cashierModeProvider))
                        Expanded(
                          child: _field(
                            'purchase',
                            t(
                              'Purchase Cost (${currencySymbol(profile?.currencyCode)}) *',
                              'خرید قیمت *',
                            ),
                            number: true,
                          ),
                        ),
                      if (!ref.watch(cashierModeProvider))
                        const SizedBox(width: 10),
                      Expanded(
                        child: _field(
                          'selling',
                          t('Selling Price *', 'فروخت قیمت *'),
                          number: true,
                        ),
                      ),
                    ],
                  ),
                  _field(
                    'minimumPrice',
                    t(
                      'Minimum Selling Price Warning',
                      'کم از کم فروخت قیمت (روپے)',
                    ),
                    number: true,
                  ),
                  // Holsale / carton pricing for wholesale buyers.
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          'wholesale',
                          t(
                            'Wholesale Price (optional)',
                            'ہول سیل ریٹ (روپے، اختیاری)',
                          ),
                          number: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _field(
                          'packSize',
                          t(
                            'Full pack size (units per box)',
                            'پورے پیک کی مقدار (باکس میں)',
                          ),
                          number: true,
                        ),
                      ),
                    ],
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
                            t('Low-Stock Alert', 'کم اسٹاک کی حد'),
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
                ],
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
        autofocus: key == 'name',
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _save(),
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
                key == 'purchase' ||
                    key == 'selling' ||
                    key == 'minimumPrice' ||
                    key == 'wholesale'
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
            padding: const EdgeInsets.only(bottom: 16),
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
            padding: const EdgeInsets.only(bottom: 16),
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
        padding: const EdgeInsets.only(bottom: 16),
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

  Future<void> _pickExpiry() async {
    final current = DateTime.tryParse(_fields['expiry']!.text.trim());
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now().add(const Duration(days: 90)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      _fields['expiry']!.text =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  void _applySimpleDefaults() {
    if (widget.record != null) return;
    if (_fields['sku']!.text.trim().isEmpty) {
      final base = _fields['name']!.text.toUpperCase().replaceAll(
        RegExp(r'[^A-Z0-9]'),
        '',
      );
      _fields['sku']!.text = (base.isEmpty ? 'ITEM' : base).substring(
        0,
        base.length >= 3 ? (base.length > 12 ? 12 : base.length) : 3,
      );
    }
    if (_fields['category']!.text.trim().isEmpty) {
      _fields['category']!.text = 'General';
    }
    if (_fields['baseUnit']!.text.trim().isEmpty) {
      _fields['baseUnit']!.text = 'pcs';
    }
    if (_fields['purchase']!.text.trim().isEmpty) {
      _fields['purchase']!.text = _fields['selling']!.text.trim().isEmpty
          ? '0'
          : _fields['selling']!.text;
    }
    if (_fields['minimumStock']!.text.trim().isEmpty) {
      _fields['minimumStock']!.text = '0';
    }
  }

  Future<void> _save() async {
    _applySimpleDefaults();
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
        wholesalePricePaisa: _fields['wholesale']!.text.trim().isEmpty
            ? null
            : value('wholesale', scale: 2),
        packSizeMicros: value('packSize'),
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
        expiryDate: DateTime.tryParse(_fields['expiry']!.text.trim()),
        serialOrImei: _fields['serial']!.text,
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
