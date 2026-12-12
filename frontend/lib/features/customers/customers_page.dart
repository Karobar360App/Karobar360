import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_strings.dart';
import '../../core/database/local_database.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/udhaar_contact_actions.dart';
import '../products/product_repository.dart';
import '../sales/sales_page.dart';
import '../settings/business_profile_repository.dart';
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
  _CustomerStatusFilter _statusFilter = _CustomerStatusFilter.all;
  static const _pageStep = 50;
  int _limit = _pageStep;
  String t(String en, String ur) => widget.isUrdu ? ur : en;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersPageProvider(_limit));
    final balances =
        ref.watch(customerBalancesProvider).value ?? const <String, int>{};
    return Scaffold(
      body: customers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text(AppStrings.of(context).errorMessage(error))),
        data: (all) {
          final accountCodes = accountCodesById(
            all.map((row) => row.id),
            prefix: 'C',
          );
          final totalDue = balances.values
              .where((balance) => balance > 0)
              .fold<int>(0, (sum, balance) => sum + balance);
          final totalAdvance = balances.values
              .where((balance) => balance < 0)
              .fold<int>(0, (sum, balance) => sum + balance.abs());
          final dueCount = all
              .where((customer) => (balances[customer.id] ?? 0) > 0)
              .length;
          final clearCount = all
              .where((customer) => (balances[customer.id] ?? 0) <= 0)
              .length;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1020),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: t('Credit Ledger', 'ادھار کھاتہ'),
                      subtitle: t(
                        'Every customer, account code and credit due balance.',
                        'ہر گاہک، اس کا اکاؤنٹ کوڈ اور باقی ادھار۔',
                      ),
                      action: FilledButton.icon(
                        onPressed: () => _edit(context),
                        icon: const Icon(Icons.add),
                        label: Text(t('+ Add Customer', '+ نیا گاہک')),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _UdhaarSummaryBanner(
                      totalDuePaisa: totalDue,
                      totalAdvancePaisa: totalAdvance,
                      dueCount: dueCount,
                      isUrdu: widget.isUrdu,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(
                            t('All (${all.length})', 'سب (${all.length})'),
                          ),
                          selected: _statusFilter == _CustomerStatusFilter.all,
                          onSelected: (_) => setState(
                            () => _statusFilter = _CustomerStatusFilter.all,
                          ),
                        ),
                        ChoiceChip(
                          label: Text(
                            t(
                              'Credit Due ($dueCount)',
                              'ادھار باقی ($dueCount)',
                            ),
                          ),
                          selected: _statusFilter == _CustomerStatusFilter.due,
                          onSelected: (_) => setState(
                            () => _statusFilter = _CustomerStatusFilter.due,
                          ),
                        ),
                        ChoiceChip(
                          label: Text(
                            t('Clear ($clearCount)', 'صاف ($clearCount)'),
                          ),
                          selected:
                              _statusFilter == _CustomerStatusFilter.clear,
                          onSelected: (_) => setState(
                            () => _statusFilter = _CustomerStatusFilter.clear,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _search,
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
                    // Only the list area rebuilds while the user types, so the
                    // header, search box and sidebar keep their state.
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _search,
                        builder: (context, value, _) {
                          final query = value.text.trim().toLowerCase();
                          final visible = all.where((customer) {
                            if (customer.isActive == _inactive) return false;
                            final balance = balances[customer.id] ?? 0;
                            if (_statusFilter == _CustomerStatusFilter.due &&
                                balance <= 0) {
                              return false;
                            }
                            if (_statusFilter == _CustomerStatusFilter.clear &&
                                balance > 0) {
                              return false;
                            }
                            return query.isEmpty ||
                                customer.shopName.toLowerCase().contains(
                                  query,
                                ) ||
                                accountCodes[customer.id]!
                                    .toLowerCase()
                                    .contains(query) ||
                                (customer.contactName?.toLowerCase().contains(
                                      query,
                                    ) ??
                                    false) ||
                                (customer.phone?.toLowerCase().contains(
                                      query,
                                    ) ??
                                    false) ||
                                (customer.market?.toLowerCase().contains(
                                      query,
                                    ) ??
                                    false) ||
                                (customer.address?.toLowerCase().contains(
                                      query,
                                    ) ??
                                    false);
                          }).toList();
                          if (visible.isEmpty) {
                            return EmptyState(
                              icon: Icons.storefront_outlined,
                              title: t('No shops found', 'کوئی دکان نہیں ملی'),
                              message: t(
                                'Add a real shop to start its profile and price list.',
                                'دکان کا پروفائل اور قیمتوں کی فہرست بنانے کے لیے اصل دکان شامل کریں۔',
                              ),
                            );
                          }
                          final showMore = all.length >= _limit;
                          return ListView.separated(
                            itemCount: visible.length + (showMore ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              if (index >= visible.length) {
                                return Center(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        setState(() => _limit += _pageStep),
                                    icon: const Icon(Icons.expand_more),
                                    label: Text(
                                      t(
                                        'Load 50 more customers',
                                        'مزید 50 گاہک دکھائیں',
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final customer = visible[index];
                              final balance = balances[customer.id] ?? 0;
                              final hasPhone =
                                  customer.phone?.trim().isNotEmpty ?? false;
                              return Card(
                                child: ListTile(
                                  leading: const CircleAvatar(
                                    child: Icon(Icons.storefront_outlined),
                                  ),
                                  title: Text(
                                    '${accountCodes[customer.id]} · ${customer.shopName}',
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if ([
                                        customer.contactName ?? '',
                                        customer.phone ?? '',
                                        customer.market ?? '',
                                      ].any((value) => value.isNotEmpty))
                                        Text(
                                          [
                                            if ((customer.contactName ?? '')
                                                .isNotEmpty)
                                              customer.contactName!,
                                            if ((customer.phone ?? '')
                                                .isNotEmpty)
                                              customer.phone!,
                                            if ((customer.market ?? '')
                                                .isNotEmpty)
                                              customer.market!,
                                          ].join(' · '),
                                        ),
                                      const SizedBox(height: 4),
                                      _CustomerStatusPill(
                                        balancePaisa: balance,
                                        isUrdu: widget.isUrdu,
                                      ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      PopupMenuButton<String>(
                                        tooltip: t(
                                          'Call, SMS or WhatsApp',
                                          'کال، ایس ایم ایس یا واٹس ایپ',
                                        ),
                                        enabled: hasPhone,
                                        icon: const Icon(
                                          Icons.chat_bubble_outline,
                                        ),
                                        onSelected: (action) => _contact(
                                          context,
                                          customer,
                                          balance,
                                          action,
                                        ),
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            value: 'call',
                                            child: ListTile(
                                              leading: const Icon(
                                                Icons.call_outlined,
                                              ),
                                              title: Text(t('Call', 'کال')),
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'sms',
                                            child: ListTile(
                                              leading: const Icon(
                                                Icons.sms_outlined,
                                              ),
                                              title: Text(
                                                t(
                                                  'SMS reminder',
                                                  'ایس ایم ایس یاددہانی',
                                                ),
                                              ),
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'whatsapp',
                                            child: ListTile(
                                              leading: const Icon(
                                                Icons.chat_outlined,
                                              ),
                                              title: Text(
                                                t(
                                                  'WhatsApp reminder',
                                                  'واٹس ایپ یاددہانی',
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const Icon(Icons.chevron_right),
                                    ],
                                  ),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CustomerProfilePage(
                                        customer: customer,
                                        accountCode: accountCodes[customer.id]!,
                                        isUrdu: widget.isUrdu,
                                        onEdit: () async {
                                          if (await _edit(context, customer) &&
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

  /// 1-tap Call, SMS or WhatsApp udhaar reminder for one customer.
  Future<void> _contact(
    BuildContext context,
    Customer customer,
    int balance,
    String action,
  ) async {
    final phone = customer.phone?.trim() ?? '';
    if (phone.isEmpty) return;
    final isUrdu = widget.isUrdu;
    final businessName =
        ref.read(activeBusinessProfileProvider).value?.name.trim() ?? '';
    final amount =
        '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(balance.abs(), scaleDigits: 2)}';
    final shop = businessName.isEmpty
        ? (isUrdu ? 'ہماری دکان' : 'our shop')
        : businessName;
    final message = isUrdu
        ? 'السلام علیکم ${customer.shopName} صاحب، $shop کے کھاتے میں آپ کے $amount باقی ہیں۔ براہِ کرم ادائیگی کی سہولت فرمائیں۔ شکریہ۔'
        : 'Hello ${customer.shopName}, a balance of $amount is outstanding on your khata at $shop. Please arrange the payment at your convenience. Thank you.';
    final Uri uri;
    if (action == 'call') {
      uri = Uri(scheme: 'tel', path: phone);
    } else if (action == 'sms') {
      uri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': message});
    } else {
      var number = phone.replaceAll(RegExp(r'\D'), '');
      if (number.startsWith('00')) number = number.substring(2);
      if (number.startsWith('0')) number = '92${number.substring(1)}';
      if (number.length == 10 && number.startsWith('3')) number = '92$number';
      uri = Uri.https('wa.me', '/$number', {'text': message});
    }
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu
                  ? 'رابطہ ایپ نہیں کھل سکی۔'
                  : 'Could not open the contact app.',
            ),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu
                  ? 'رابطہ ایپ نہیں کھل سکی۔'
                  : 'Could not open the contact app.',
            ),
          ),
        );
      }
    }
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

enum _CustomerStatusFilter { all, due, clear }

/// Red (Lena Hai) or green (Clear) balance pill for one customer.
class _CustomerStatusPill extends StatelessWidget {
  const _CustomerStatusPill({required this.balancePaisa, required this.isUrdu});

  final int balancePaisa;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final due = balancePaisa > 0;
    final color = due ? AppTheme.crimson : AppTheme.emerald;
    final amount =
        '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(balancePaisa.abs(), scaleDigits: 2)}';
    final label = due
        ? '${isUrdu ? 'لینا ہے' : 'Credit Due'} · $amount'
        : balancePaisa < 0
        ? '${isUrdu ? 'صاف' : 'Clear'} · ${isUrdu ? 'پیشگی' : 'Advance'} $amount'
        : (isUrdu ? 'صاف' : 'Clear');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            due ? Icons.arrow_upward : Icons.check_circle_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Top banner: total udhaar the market owes the shop.
class _UdhaarSummaryBanner extends StatelessWidget {
  const _UdhaarSummaryBanner({
    required this.totalDuePaisa,
    required this.totalAdvancePaisa,
    required this.dueCount,
    required this.isUrdu,
  });

  final int totalDuePaisa;
  final int totalAdvancePaisa;
  final int dueCount;
  final bool isUrdu;

  @override
  Widget build(BuildContext context) {
    final hasDue = totalDuePaisa > 0;
    final color = hasDue ? AppTheme.crimson : AppTheme.emerald;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.20),
            color.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              hasDue
                  ? Icons.account_balance_wallet_outlined
                  : Icons.verified_outlined,
              color: color,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isUrdu ? 'کل مارکیٹ ادھار' : 'Total Market Udhaar',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(totalDuePaisa, scaleDigits: 2)}',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  hasDue
                      ? (isUrdu
                            ? '$dueCount گاہکوں سے وصول کرنا ہے'
                            : 'Receivable from $dueCount customers')
                      : (isUrdu
                            ? 'سب کھاتے صاف ہیں'
                            : 'All khata accounts are clear'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (totalAdvancePaisa > 0)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  isUrdu ? 'پیشگی' : 'Advance',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                Text(
                  '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(totalAdvancePaisa, scaleDigits: 2)}',
                  style: const TextStyle(
                    color: AppTheme.emerald,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class CustomerProfilePage extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final balance =
        ref.watch(customerBalancesProvider).value?[customer.id] ?? 0;
    return Scaffold(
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
          _CustomerDetail(
            label: t('Open udhaar', 'باقی ادھار'),
            value:
                '${isUrdu ? 'روپے' : 'Rs.'} ${formatScaled(balance, scaleDigits: 2)}',
          ),
          const SizedBox(height: 12),
          if (balance > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: UdhaarContactActions(
                name: customer.shopName,
                phone: customer.phone,
                balancePaisa: balance,
                dueDate: null,
                businessName:
                    ref.watch(activeBusinessProfileProvider).value?.name ?? '',
                isUrdu: isUrdu,
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () => printCustomerKhataStatement(
                context,
                ref,
                customerId: customer.id,
                customerName: customer.shopName,
                customerPhone: customer.phone,
                accountCode: accountCode,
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
                accountCode: accountCode,
                isUrdu: isUrdu,
              ),
            ),
          ),
        ],
      ),
    );
  }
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
  bool _showMore = false;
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
              _field(
                'shop',
                t('Customer Name *', 'گاہک کا نام *'),
                required: true,
                autofocus: true,
                submitOnEnter: true,
              ),
              _field(
                'phone',
                t('Phone Number', 'فون نمبر'),
                keyboard: TextInputType.phone,
                submitOnEnter: true,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() => _showMore = !_showMore),
                  icon: Icon(_showMore ? Icons.expand_less : Icons.expand_more),
                  label: Text(
                    t('More Details (Optional)', 'مزید تفصیل (اختیاری)'),
                  ),
                ),
              ),
              if (_showMore) ...[
                _field(
                  'contact',
                  t('Owner / contact name', 'مالک / رابطہ نام'),
                ),
                _field('address', t('Address', 'پتہ'), maxLines: 2),
                _field('market', t('City', 'شہر')),
              ],
              if (_showMore) ...[
                _field(
                  'credit',
                  t('Credit Limit (optional)', 'ادھار کی حد (اختیاری)'),
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: _creditValidator,
                ),
                _field('notes', t('Notes', 'نوٹس'), maxLines: 3),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('Customer is active', 'گاہک فعال ہے')),
                  value: _active,
                  onChanged: (value) => setState(() => _active = value),
                ),
              ],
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
    bool autofocus = false,
    bool submitOnEnter = false,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: _fields[key],
      autofocus: autofocus,
      textInputAction: submitOnEnter
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: submitOnEnter ? (_) => _save() : null,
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
